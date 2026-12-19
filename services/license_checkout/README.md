# Zestage license checkout

The checkout service is split into two reusable parts:

- **Checkout provider adapter** (`src/providers/*`): platform-specific checkout
  URL resolution and webhook/payment verification. Stripe lives in
  `src/providers/stripe.mjs`; Paystack subscriptions live in
  `src/providers/paystack.mjs`.
- **Fulfillment core** (`src/fulfillment.mjs`): platform-agnostic paid-order
  fulfillment. It issues a signed offline license, stores it idempotently in
  D1, and emails the key + `.zlic` through the signed relay.

This keeps payment collection swappable without rewriting license signing,
storage, or delivery.

## Current modes

### 1. Stripe provider

Set `CHECKOUT_PROVIDER=stripe` (default). The worker serves:

- `GET /` and `GET /license` - simple checkout page
- `GET /buy/church|supporter` - redirects to the configured Stripe Payment Link
- `POST /stripe/webhook` - verifies Stripe event and fulfills the paid order

### 2. Paystack subscriptions

Set `CHECKOUT_PROVIDER=paystack`. The worker serves:

- `GET /` and `GET /license` - checkout page (prices are read from the Paystack
  Plans)
- `GET /buy/church|supporter` - customer details form
- `POST /checkout/church|supporter` - initializes a Paystack subscription
  transaction and redirects to `authorization_url`
- `GET /paystack/callback` - "payment received" page after Paystack checkout
- `POST /paystack/webhook` - verifies `charge.success` and fulfills the order

Each successful charge (the first one and every renewal) produces a license
whose `expiresAt` is `paid_at + plan interval + PAYSTACK_GRACE_DAYS`
(default 5). When a subscription renews, the customer receives a fresh license
key by email; activating it replaces the previous key. Cancelling a
subscription simply stops future renewals, so the current license expires on
its `expiresAt` date and the evaluation reminder returns.

Paystack setup:

1. Create two Plans in the Paystack dashboard (or via `POST /plan`), one per
   tier, with the interval you want to bill on. Copy each `plan_code`
   (`PLN_...`).
2. Copy your secret key (`sk_test_...` or `sk_live_...`). Test/live mode is
   derived from the key prefix.
3. Under Developers > API configuration, generate a webhook signing secret
   (`whsec_...`) and set the webhook URL to
   `https://<worker-host>/paystack/webhook`. Subscribe to `charge.success`
   (renewal charges also emit `charge.success`).
4. Set Worker secrets/vars:
   - `CHECKOUT_PROVIDER=paystack` (in `wrangler.jsonc` `vars`, or `.dev.vars`
     locally)
   - `PAYSTACK_SECRET_KEY` (secret)
   - `PAYSTACK_WEBHOOK_SECRET` (secret)
   - `PAYSTACK_PLAN_CHURCH`, `PAYSTACK_PLAN_SUPPORTER` (vars)
   - `PAYSTACK_GRACE_DAYS` (optional var, default `5`)
   - `LICENSE_MODE=test|live`, `TEST_RECIPIENT_EMAIL` in test mode

Webhook signatures: the adapter verifies `Paystack-Signature`
(`t=<unix>,v1=<whk_key>:<hmac-sha512>`) using `PAYSTACK_WEBHOOK_SECRET`, with a
300-second timestamp window, and still accepts the legacy
`x-paystack-signature` HMAC header. Charges are re-verified with
`GET /transaction/verify/:reference` and matched to the configured plan before
any license is issued.

### 3. No online checkout provider (manual/other platform)

Set `CHECKOUT_PROVIDER=none` and configure `FULFILLMENT_SECRET` (32+ chars).
The worker disables `/buy/*` and Stripe webhooks, but keeps fulfillment
available at:

- `POST /v1/fulfill`

Authenticated request body:

```json
{
  "orderId": "platform-order-id",
  "licensee": "Grace Church",
  "email": "buyer@example.com",
  "tier": "church"
}
```

Use this when funds are collected manually or by a platform that can call a
secure webhook/API after payment confirmation. The fulfillment endpoint is
idempotent by `orderId`.

## Shared fulfillment setup

1. Install and test:

```powershell
npm ci
npm test
npx wrangler login
```

2. Configure D1 (separate test/prod DBs), then apply migrations:

```powershell
npx wrangler d1 create zestage-license-orders-test
npx wrangler d1 migrations apply zestage-license-orders-test --remote
```

3. Configure the Gmail Apps Script relay (`apps-script/Code.gs`) and set
   `MAIL_RELAY_URL` + `MAIL_RELAY_SECRET` (same secret in Script Properties and
   Worker secret).

4. Configure signing keys and license mode:
   - `LICENSE_MODE=test` or `live` (falls back to `STRIPE_MODE` when using Stripe)
   - `LICENSE_PRIVATE_SEED_BASE64` (secret)
   - `LICENSE_PUBLIC_KEY_BASE64` (must match the app verification key for the
     target mode/build)

Always set `LICENSE_MODE` explicitly when using Paystack or manual
fulfillment, since those modes do not have a `STRIPE_MODE` fallback.

## Stripe-specific setup (only when CHECKOUT_PROVIDER=stripe)

Provision Stripe test prices/links:

```powershell
$stripeSecret = Read-Host 'Stripe test secret key' -AsSecureString
$env:STRIPE_SECRET_KEY = [System.Net.NetworkCredential]::new('', $stripeSecret).Password
node tools/provision-stripe.mjs
```

Configure Stripe secrets/vars (`STRIPE_*`, `TEST_RECIPIENT_EMAIL` in test mode)
and deploy. In Stripe Workbench, point the webhook destination to
`/stripe/webhook` for `checkout.session.completed` and
`checkout.session.async_payment_succeeded`.

Before live sales, provision live Stripe resources with
`node tools/provision-stripe.mjs --live --confirm-live`, use the production
seed/public key pair, deploy with `--env production`, and only then set the
docs `ZESTAGE_LICENSE_CHECKOUT_URL` Actions variable.

## Adding another payment platform later

Add a new adapter under `src/providers/` implementing:

- `name`
- `webhookPath`
- `isConfigured(env)` / `assertConfigured(env)`
- `getBuyUrl(tier, env)` (for redirect-based checkout), or
- `collectsCustomerDetails`, `createCheckout({ tier, email, licensee, env, baseUrl })`
  and `callbackPath` (for hosted-form checkout)
- `parseWebhook(request, env)` returning either an ignored/pending result or a
  normalized paid order: `{ orderId, licensee, email, tier, expiresAt? }`
- optional `priceLabel(tier, env)` and `checkoutNote`

Then wire it in `src/worker.mjs`. Do not duplicate signing, D1 idempotency, or
email delivery logic.
