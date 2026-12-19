import test from 'node:test';
import assert from 'node:assert/strict';
import { generateKeyPairSync } from 'node:crypto';
import { DatabaseSync } from 'node:sqlite';
import { readFileSync } from 'node:fs';
import Stripe from 'stripe';
import { createHandler } from '../src/worker.mjs';
import { createMailer } from '../src/mailer.mjs';
import { productionPublicKeyBase64 } from '../src/verification-key.mjs';

function testDb() {
  const db = new DatabaseSync(':memory:');
  db.exec(readFileSync(new URL('../migrations/0001_license_orders.sql', import.meta.url), 'utf8'));
  return {
    raw: db,
    DB: {
      prepare(sql) {
        const statement = db.prepare(sql);
        return {
          first: async () => statement.get() ?? null,
          bind(...args) {
            return {
              first: async () => statement.get(...args) ?? null,
              run: async () => ({ meta: { changes: Number(statement.run(...args).changes) } }),
            };
          },
        };
      },
    },
  };
}

function baseEnv(db) {
  const { privateKey, publicKey } = generateKeyPairSync('ed25519');
  return {
    STRIPE_MODE: 'test',
    TEST_RECIPIENT_EMAIL: 'buyer@example.com',
    STRIPE_SECRET_KEY: 'sk_test_mock',
    STRIPE_WEBHOOK_SECRET: 'whsec_test_only',
    STRIPE_CHURCH_PRICE_ID: 'price_church',
    STRIPE_SUPPORTER_PRICE_ID: 'price_supporter',
    STRIPE_CHURCH_PAYMENT_LINK_ID: 'plink_church',
    STRIPE_SUPPORTER_PAYMENT_LINK_ID: 'plink_supporter',
    LICENSE_PRIVATE_SEED_BASE64: privateKey.export({ format: 'der', type: 'pkcs8' }).subarray(-32).toString('base64'),
    LICENSE_PUBLIC_KEY_BASE64: publicKey.export({ format: 'der', type: 'spki' }).subarray(-32).toString('base64'),
    DB: db,
  };
}

test('checkout routes and Stripe signature verification are fail-closed', async (t) => {
  const { raw, DB } = testDb();
  t.after(() => raw.close());
  const env = baseEnv(DB);
  const price = { id: 'price_supporter', unit_amount: 1500, type: 'one_time', currency: 'usd' };
  const customFields = [{ key: 'licensee', type: 'text', optional: false, text: { value: 'Test Supporter' } }];
  const metadata = { product: 'zestage_license_v1', tier: 'supporter' };
  let deliveries = 0;
  const sdk = new Stripe(env.STRIPE_SECRET_KEY);
  const stripe = {
    webhooks: sdk.webhooks,
    paymentLinks: { retrieve: async () => ({
      active: true, livemode: false, metadata, url: 'https://buy.stripe.com/test_example',
      line_items: { data: [{ quantity: 1, price }], has_more: false },
      custom_fields: customFields,
    }) },
    checkout: { sessions: { retrieve: async (id) => ({
      id, mode: 'payment', status: 'complete', payment_status: 'paid', livemode: false,
      payment_link: 'plink_supporter', currency: 'usd', amount_subtotal: 1500, amount_total: 1500,
      metadata, custom_fields: customFields, customer_details: { email: 'buyer@example.com' },
      line_items: { data: [{ quantity: 1, price }], has_more: false },
    }) } },
  };
  const handle = createHandler({
    makeStripe: () => stripe,
    makeMailer: () => ({ send: async () => { deliveries++; } }),
  });
  const base = 'https://checkout.example';
  const page = await handle(new Request(base), env);
  assert.equal(page.status, 200);
  assert.match(await page.text(), /Test checkout/);
  assert.equal((await handle(new Request(base + '/buy/multi_campus'), env)).status, 404);
  const redirect = await handle(new Request(base + '/buy/supporter'), env);
  assert.equal(redirect.status, 303);
  assert.equal(redirect.headers.get('location'), 'https://buy.stripe.com/test_example');
  assert.equal((await handle(new Request(base), { ...env, STRIPE_SUPPORTER_PRICE_ID: '' })).status, 503);
  assert.equal((await handle(new Request(base), { ...env, TEST_RECIPIENT_EMAIL: '' })).status, 503);
  assert.equal((await handle(new Request(base), {
    ...env, LICENSE_PUBLIC_KEY_BASE64: productionPublicKeyBase64,
  })).status, 503);

  const body = JSON.stringify({
    id: 'evt_test',
    type: 'checkout.session.completed',
    livemode: false,
    data: { object: { id: 'cs_test_456' } },
  });
  const endpoint = base + '/stripe/webhook';
  const webhook = (signature) => new Request(endpoint, {
    method: 'POST', headers: { 'Stripe-Signature': signature }, body,
  });
  assert.equal((await handle(webhook('bad-signature'), env)).status, 400);
  assert.equal(deliveries, 0);
  const signature = sdk.webhooks.generateTestHeaderString({
    payload: body, secret: env.STRIPE_WEBHOOK_SECRET,
  });
  assert.equal((await handle(webhook(signature), env)).status, 200);
  assert.equal((await handle(webhook(signature), env)).status, 200);
  assert.equal(deliveries, 1);
});

test('manual fulfillment endpoint issues a license without a checkout provider', async (t) => {
  const { raw, DB } = testDb();
  t.after(() => raw.close());
  const env = {
    ...baseEnv(DB),
    CHECKOUT_PROVIDER: 'none',
    FULFILLMENT_SECRET: 'manual-secret-at-least-32-characters-long',
  };
  delete env.STRIPE_SECRET_KEY;
  delete env.STRIPE_WEBHOOK_SECRET;
  let deliveries = 0;
  const handle = createHandler({
    makeMailer: () => ({ send: async () => { deliveries++; } }),
  });
  const response = await handle(new Request('https://checkout.example/v1/fulfill', {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'X-Fulfillment-Secret': env.FULFILLMENT_SECRET,
    },
    body: JSON.stringify({
      orderId: 'manual-order-001',
      licensee: 'Grace Church',
      email: 'buyer@example.com',
      tier: 'church',
    }),
  }), env);
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), { ok: true, outcome: 'delivered' });
  assert.equal(deliveries, 1);
});

test('manual fulfillment rejects bad secrets and invalid payloads', async (t) => {
  const { raw, DB } = testDb();
  t.after(() => raw.close());
  const env = {
    ...baseEnv(DB),
    CHECKOUT_PROVIDER: 'none',
    FULFILLMENT_SECRET: 'manual-secret-at-least-32-characters-long',
  };
  const handle = createHandler({ makeMailer: () => ({ send: async () => {} }) });
  const badSecret = await handle(new Request('https://checkout.example/v1/fulfill', {
    method: 'POST', headers: { 'X-Fulfillment-Secret': 'wrong' }, body: '{}',
  }), env);
  assert.equal(badSecret.status, 401);

  const badBody = await handle(new Request('https://checkout.example/v1/fulfill', {
    method: 'POST',
    headers: { 'X-Fulfillment-Secret': env.FULFILLMENT_SECRET, 'Content-Type': 'application/json' },
    body: JSON.stringify({ orderId: 'x', licensee: '', email: 'nope', tier: 'church' }),
  }), env);
  assert.equal(badBody.status, 400);
});

test('hosted checkout providers use the customer details flow and callback page', async (t) => {
  const { raw, DB } = testDb();
  t.after(() => raw.close());
  const env = { ...baseEnv(DB), CHECKOUT_PROVIDER: 'paystack' };
  let created = null;
  const provider = {
    name: 'paystack',
    webhookPath: '/paystack/webhook',
    callbackPath: '/paystack/callback',
    collectsCustomerDetails: true,
    checkoutNote: 'Recurring subscription note.',
    isConfigured: () => true,
    assertConfigured: () => {},
    testMode: () => true,
    priceLabel: async (tier) => (tier === 'church' ? 'NGN 5000.00' : 'NGN 1500.00'),
    createCheckout: async (options) => {
      created = options;
      return 'https://checkout.paystack.com/test_code';
    },
    parseWebhook: async () => ({ ok: true, ignore: 'ignored' }),
  };
  const handle = createHandler({
    makeProvider: () => provider,
    makeMailer: () => ({ send: async () => {} }),
  });

  const form = await handle(new Request('https://checkout.example/buy/church'), env);
  assert.equal(form.status, 200);
  const html = await form.text();
  assert.match(html, /NGN 5000\.00/);
  assert.match(html, /Recurring subscription note/);

  const supporter = await handle(new Request('https://checkout.example/buy/supporter'), env);
  assert.equal(supporter.status, 200);
  assert.match(await supporter.text(), /NGN 1500\.00/);

  const submitted = await handle(new Request('https://checkout.example/checkout/church', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: 'licensee=Grace+Church&email=buyer%40example.com',
  }), env);
  assert.equal(submitted.status, 303);
  assert.equal(submitted.headers.get('location'), 'https://checkout.paystack.com/test_code');
  assert.equal(created.tier, 'church');
  assert.equal(created.email, 'buyer@example.com');
  assert.equal(created.licensee, 'Grace Church');
  assert.equal(created.baseUrl, 'https://checkout.example');

  const callback = await handle(
    new Request('https://checkout.example/paystack/callback?reference=abc'), env,
  );
  assert.equal(callback.status, 200);
  assert.match(await callback.text(), /Payment received/);

  const invalid = await handle(new Request('https://checkout.example/checkout/church', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: 'licensee=&email=nope',
  }), env);
  assert.equal(invalid.status, 400);
});

test('email relay signs the delivery and requires an affirmative response', async () => {
  const secret = 'test-only-secret-at-least-32-characters-long';
  const env = {
    MAIL_RELAY_URL: 'https://script.google.com/macros/s/test_id/exec',
    MAIL_RELAY_SECRET: secret,
  };
  const order = {
    licenseId: 'ZST-123',
    email: 'buyer@example.com',
    licensee: 'Example',
    tier: 'supporter',
    licenseKey: 'ZESTAGE-LIC1.payload.signature',
  };
  const mailer = createMailer(env, async (url, options) => {
    assert.equal(url, env.MAIL_RELAY_URL);
    const envelope = JSON.parse(options.body);
    const text = Buffer.from(envelope.payload, 'base64url').toString('utf8');
    const message = JSON.parse(text);
    assert.equal(message.to, order.email);
    assert.equal(message.attachment.content, order.licenseKey + '\n');
    const hmacKey = await crypto.subtle.importKey(
      'raw', new TextEncoder().encode(secret), { name: 'HMAC', hash: 'SHA-256' },
      false, ['verify'],
    );
    assert.equal(await crypto.subtle.verify(
      'HMAC', hmacKey, Buffer.from(envelope.signature, 'hex'),
      new TextEncoder().encode(`${envelope.timestamp}.${envelope.payload}`),
    ), true);
    return Response.json({ ok: true });
  });
  await mailer.send(order);
  const failing = createMailer(env, async () => Response.json({ ok: false }));
  await assert.rejects(failing.send(order), /did not accept delivery/);
});
