# Zestage license checkout

The checkout service is split into two reusable parts:

- **Checkout provider adapter** (`src/providers/*`): platform-specific checkout
  URL resolution and webhook/payment verification. Paystack (default, one-time
  NGN payments) lives in `src/providers/paystack.mjs`; Stripe (one-time USD
  payments) lives in `src/providers/stripe.mjs`.
- **Fulfillment core** (`src/fulfillment.mjs`): platform-agnostic paid-order
  fulfillment. It issues a signed perpetual offline license, stores it
  idempotently in D1, and emails the key + `.zlic` through the signed relay.

This keeps payment collection swappable without rewriting license signing,
storage, or delivery.

## License model and prices

Licenses are **perpetual** one-time purchases (WinRAR-style): they never expire,
there are no renewals or subscriptions, and no feature is gated. The app has a
40-day evaluation period followed by a dismissible reminder.

Prices are defined in `src/offers.mjs`:

| Tier | Paystack (NGN) | Stripe (USD) |
| --- | --- | --- |
| `church` — Church / Single Booth | ₦3,900 (`390000` kobo) | $39.00 (`3900`) |
| `multi_campus` — Multi-Campus / Ministry | ₦3,900 base + ₦1,500 per additional campus | not offered |
| `supporter` — Supporter | ₦1,500 (`150000` kobo) | $15.00 (`1500`) |

Multi-Campus accepts `1`–`50` additional campuses in `extraCampuses`. The
amount (`base + extraCampuses × flat rate`) is computed server-side only, sent
to Paystack metadata, re-validated against the verified transaction, and
recorded in the signed license payload (plus the email copy).

## Current modes

### 1. Paystack provider (default)

Set `CHECKOUT_PROVIDER=paystack` (or leave it unset). The worker serves:

- `GET /` and `GET /license` - checkout page listing all three offers
- `GET /buy/church|multi_campus|supporter` - customer details form
  (Multi-Campus includes the additional-campus count field)
- `POST /checkout/church|multi_campus|supporter` - initializes a one-time
  Paystack transaction (no `plan`, `currency: NGN`) and redirects to
  `authorization_url`
- `GET /paystack/callback` - "payment received" page after Paystack checkout
- `POST /paystack/webhook` - verifies `charge.success` and fulfills the order

Paystack setup:

1. Copy your secret key (`sk_test_...` or `sk_live_...`). Test/live mode is
   derived from the key prefix. No Plans or subscriptions are needed.
2. Under Developers > API configuration, generate a webhook signing secret
   (`whsec_...`) and set the webhook URL to
   `https://<worker-host>/paystack/webhook`. Subscribe to `charge.success` and
   `refund.processed`.
3. Set Worker secrets/vars:
   - `CHECKOUT_PROVIDER=paystack` (in `wrangler.jsonc` `vars`, or `.dev.vars`
     locally)
   - `PAYSTACK_SECRET_KEY` (secret)
   - `PAYSTACK_WEBHOOK_SECRET` (secret)
   - `LICENSE_MODE=test|live`, `TEST_RECIPIENT_EMAIL` in test mode

Webhook signatures: the adapter verifies `Paystack-Signature`
(`t=<unix>,v1=<whk_key>:<hmac-sha512>`) using `PAYSTACK_WEBHOOK_SECRET`, with a
300-second timestamp window, and still accepts the legacy
`x-paystack-signature` HMAC header. Every charge is re-verified with
`GET /transaction/verify/:reference` and matched to the offer (status,
reference, domain/livemode, email, currency, amount, product marker, tier,
licensee, and campus count) before any license is issued. Each paid transaction
produces one perpetual license with no expiry.

### 2. Stripe provider (optional fallback)

Set `CHECKOUT_PROVIDER=stripe`. The worker serves:

- `GET /` and `GET /license` - checkout page listing the Stripe offers
- `GET /buy/church|supporter` - redirects to the configured Stripe Payment Link
- `POST /stripe/webhook` - verifies Stripe event and fulfills the paid order

Stripe currently offers the fixed-price `church` and `supporter` tiers only;
Multi-Campus is Paystack-only because Payment Links cannot price a
base-plus-quantity total.

### 3. No online checkout provider (manual/other platform)

Set `CHECKOUT_PROVIDER=none` and configure `FULFILLMENT_SECRET` (32+ chars).
The worker disables `/buy/*` and provider webhooks, but keeps fulfillment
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

Multi-Campus manual fulfillment also requires `"extraCampuses": 2` (integer
`1`–`50`). Use this when funds are collected manually or by a platform that can
call a secure webhook/API after payment confirmation. The fulfillment endpoint
is idempotent by `orderId`.

## Environments & URLs (Test vs Live)

| Environment | Worker name | Checkout URL | Paystack / License mode | D1 database |
| --- | --- | --- | --- | --- |
| **Test (dev)** | `zestage-license-checkout-test` | `https://zestage-license-checkout-test.smilezmo101.workers.dev` | `test` (`sk_test_...` + test Ed25519 key) | `zestage-license-orders-test` |
| **Live (production)** | `zestage-license-checkout` | `https://zestage-license-checkout.smilezmo101.workers.dev` | `live` (`sk_live_...` + production Ed25519 key) | `zestage-license-orders` |

Use the npm scripts in `services/license_checkout` to keep test and live deployments isolated:

```powershell
# Test worker
npm run migrate:test
npm run deploy:test
npm run secrets:test
npm run tail:test

# Live worker
npm run migrate:live
npm run deploy:live
npm run secrets:live
npm run tail:live
```

### App & Docs switching

- **Flutter app (`lib/core/licensing/license_config.dart`)**:
  - **Debug/dev builds (`!kReleaseMode`)** automatically open the **test** checkout URL (`https://zestage-license-checkout-test.smilezmo101.workers.dev`) and verify against the **test** Ed25519 public key. Pass `--dart-define=ZESTAGE_LICENSE_ENV=live` in debug mode if you explicitly want to test the live flow.
  - **Release builds (`kReleaseMode`)** are strictly locked to the **docs license page** (`https://amdartdev.github.io/zestage/license/`) and the **production** Ed25519 public key — test URLs and keys can never leak into a release build.
- **Docs site (`website/content/license.md`)**:
  - Links directly to the live worker's `/buy/church`, `/buy/multi_campus`, and `/buy/supporter` endpoints.
  - Re-run `python website/tool/configure_license_checkout.py` (optionally with `ZESTAGE_LICENSE_CHECKOUT_URL` set) to regenerate the CTA links if the live checkout domain ever changes.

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

## License revocation (refunds)

Zestage stays 100% offline with zero phone-home checks. Revocations are tracked
in D1 and synced into app releases as lowercase hex SHA-256 hashes of
`license_id`:

- **Automatic (Paystack):** Subscribe to `refund.processed` on
  `/paystack/webhook`. When a refund completes, the matching `license_orders`
  row is marked `revoked_at`, `revoked_reason = 'refunded'`, and `revoked_ref`,
  and can never be re-fulfilled or re-emailed.
- **Manual admin endpoint:** `POST /v1/revoke` (authenticated with
  `X-Fulfillment-Secret` / `Authorization: Bearer <FULFILLMENT_SECRET>`):
  ```json
  {
    "orderId": "paystack-reference-or-omit-if-using-licenseId",
    "licenseId": "ZST-...",
    "reason": "refunded",
    "ref": "optional-refund-reference"
  }
  ```
- **Before cutting an app release:** Run `npm run sync:revocations` to refresh
  `lib/core/licensing/revoked_licenses.dart` from production D1.

## Adding another payment platform later

Add a new adapter under `src/providers/` implementing:

- `name`
- `webhookPath`
- `isConfigured(env)` / `assertConfigured(env)`
- `getBuyUrl(tier, env)` (for redirect-based checkout), or
- `collectsCustomerDetails`, `createCheckout({ tier, email, licensee, extraCampuses, env, baseUrl })`
  and `callbackPath` (for hosted-form checkout)
- `parseWebhook(request, env)` returning either an ignored/pending result or a
  normalized paid order: `{ orderId, licensee, email, tier, extraCampuses? }`
- optional `availableTiers()`, `priceLabel(tier, env)` and `checkoutNote`

Then wire it in `src/worker.mjs`. Do not duplicate signing, D1 idempotency, or
email delivery logic.
