# Zestage license checkout

The checkout uses Stripe-hosted Payment Links and a Cloudflare Worker on the
Free plan. D1 records each successful purchase and the issued key. A signed
request to a Google Apps Script web app sends the key from your existing
Gmail account, including a `.zlic` attachment.

The two one-time USD offers are Church / Single Booth ($39) and Supporter
($15). The desktop app continues to verify licenses offline.

## 1. Create the free accounts

- Create or sign in to a [Stripe account](https://dashboard.stripe.com/).
  Activate payment processing in the account's supported country when ready
  for live sales. Stripe charges its payment processing fee per transaction.
  Use the account belonging to the business that sells Zestage licenses.
  If Zestage operates independently, create a dedicated Stripe account under
  your existing login. Stripe supports reusing legal business information
  across accounts for the same legal entity. See the [account guidance](https://support.stripe.com/questions/create-and-manage-multiple-stripe-accounts).
- Create a [Cloudflare account](https://dash.cloudflare.com/) and keep Workers
  on the **Free** plan. See the [Workers limits](https://developers.cloudflare.com/workers/platform/limits/)
  and [D1 Free allowances](https://developers.cloudflare.com/d1/platform/pricing/).
- Use an existing Gmail account for [Google Apps Script](https://script.google.com/).
  Consumer accounts can send to up to 100 recipients daily through MailApp.
  See [Google's quotas](https://developers.google.com/apps-script/guides/services/quotas).

## 2. Set up the email relay

1. Create a standalone Apps Script project. Copy in [Code.gs](apps-script/Code.gs).
2. In project settings, enable the manifest file and use
   [appsscript.json](apps-script/appsscript.json).
3. Generate a random secret of at least 32 characters and add it as the
   `MAIL_RELAY_SECRET` **Script Property**. Use the identical value as a Worker
   secret in the next step. Store it in your secret manager.
4. Deploy as a **Web app**, executing as your Google account, with access set
   to **Anyone**. Grant the MailApp permission when prompted. Copy its
   `https://script.google.com/macros/s/.../exec` deployment URL.

The relay checks a timestamped HMAC before sending anything. It also records
recent delivery IDs to avoid sending the same license twice on retry. It never
requires a license signing seed.

## 3. Provision Stripe test checkout

From this directory, install the SDK and Wrangler:

```powershell
npm ci
npm test
npx wrangler login
```

Set your Stripe **test** secret key in the current shell using a secure input
prompt, then run the provisioner:

```powershell
$stripeSecret = Read-Host 'Stripe test secret key' -AsSecureString
$env:STRIPE_SECRET_KEY = [System.Net.NetworkCredential]::new('', $stripeSecret).Password
node tools/provision-stripe.mjs
```

The provisioner creates or reuses the two one-time prices and Payment Links.
Keep the printed `price_...` and `plink_...` identifiers for the test
configuration. It does not print the API key.

In Stripe Workbench, create a snapshot event destination for the test Worker
URL ending in `/stripe/webhook`. Subscribe to
`checkout.session.completed` and `checkout.session.async_payment_succeeded`.
Keep the destination's `whsec_...` signing secret for step 4. You can register
the endpoint after the first test Worker deployment if the URL is not known yet.

## 4. Deploy and test the Free Worker

Create a test database, then replace the default test binding's placeholder
`database_id` in `wrangler.jsonc` with the generated UUID. Keep the
production database separate.

```powershell
npx wrangler d1 create zestage-license-orders-test
npx wrangler d1 migrations apply zestage-license-orders-test --remote
```

Configure the following through `npx wrangler secret put NAME` or the
Cloudflare dashboard. Non-secret identifiers may also be configured as Worker
variables.

| Name | Value |
| --- | --- |
| STRIPE_MODE | test (default) |
| STRIPE_SECRET_KEY | Test secret key |
| STRIPE_WEBHOOK_SECRET | Test event destination signing secret |
| STRIPE_CHURCH_PRICE_ID, STRIPE_CHURCH_PAYMENT_LINK_ID | Test Church IDs |
| STRIPE_SUPPORTER_PRICE_ID, STRIPE_SUPPORTER_PAYMENT_LINK_ID | Test Supporter IDs |
| LICENSE_PRIVATE_SEED_BASE64 | Separate test Ed25519 seed |
| LICENSE_PUBLIC_KEY_BASE64 | Matching test Ed25519 public key |
| TEST_RECIPIENT_EMAIL | Your own test recipient address |
| MAIL_RELAY_URL | Apps Script deployment URL |
| MAIL_RELAY_SECRET | Relay secret from Script Properties |

Generate a **separate** test Ed25519 keypair with
`node tools/generate-test-key.mjs`. This saves a local ignored file and prints
only the public key. Use its seed for the test Worker. Test purchases cannot
issue a key accepted by a production Zestage build, and test email delivery
is restricted to the configured test recipient.

```powershell
npx wrangler deploy
```

Complete the two test purchases on the Worker's `workers.dev` URL using a
[Stripe test card](https://docs.stripe.com/testing). Check the email and
`.zlic` attachment, then replay the webhook from Stripe Workbench and verify
that a second email is not sent. Check that the corresponding D1 row has
`email_sent_at` populated.

## 5. Go live when the updated app is published

Publish a Zestage build containing the production public key in
`lib/core/licensing/license_verifier.dart` before advertising checkout.
The production Worker validates that its signing seed matches the identical
public key in `src/verification-key.mjs`.

Provision live Stripe prices and Payment Links by running
`node tools/provision-stripe.mjs --live --confirm-live` with the live Stripe
secret in the environment. Create a separate production webhook destination
and D1 database, then configure the production binding's UUID.

```powershell
npx wrangler d1 create zestage-license-orders
npx wrangler d1 migrations apply zestage-license-orders --env production --remote
```

Configure the corresponding live Stripe secrets and offer identifiers with
`npx wrangler secret put NAME --env production`. Configure the production
public key and email relay. The production seed generated for the maintainer
is encrypted using Windows DPAPI under
`%LOCALAPPDATA%\Zestage\licensing\production-ed25519-seed.dpapi`.
On the same Windows user account, it can be uploaded without printing it:

```powershell
$encryptedSeed = Get-Content -Raw -LiteralPath "$env:LOCALAPPDATA\Zestage\licensing\production-ed25519-seed.dpapi"
$secureSeed = ConvertTo-SecureString $encryptedSeed
[System.Net.NetworkCredential]::new('', $secureSeed).Password | npx wrangler secret put LICENSE_PRIVATE_SEED_BASE64 --env production
Remove-Variable encryptedSeed, secureSeed
```

Preserve an encrypted backup of the production seed in a secure secret vault.
The encrypted Windows file can only be decrypted under the original Windows
user account. Losing access to the signing seed prevents issuing more keys
for that public key.

```powershell
npx wrangler deploy --env production
```

When ready to collect real payments, set the GitHub repository **Actions
variable** `ZESTAGE_LICENSE_CHECKOUT_URL` to the production Worker HTTPS
origin, with no path. Run the docs deployment workflow to enable the two
purchase links on the public license page. Keep the test URL separate.

## Fulfillment and retries

Stripe's authenticated webhook is the only entry point that issues a license.
The Worker retrieves the Checkout Session from Stripe and checks the paid
status, configured Payment Link, currency, amount, quantity, and Price ID
before signing a key. The database makes issuance idempotent by Checkout
Session, and any failed email attempt leaves the existing license available
for retry. Stripe automatically retries failed webhook deliveries for up to
three days. If delivery remains unsuccessful, fix the relay configuration and
re-send the event from Stripe Workbench. Avoid logging customer license keys
and other delivery details.
