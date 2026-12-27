import test from 'node:test';
import assert from 'node:assert/strict';
import { createHmac } from 'node:crypto';
import {
  amountFor,
  createProvider,
  createCheckout,
  isConfigured,
  priceLabel,
  resolvePaidOrder,
} from '../src/providers/paystack.mjs';

function paystackEnv() {
  return {
    PAYSTACK_SECRET_KEY: 'sk_test_mock',
    PAYSTACK_WEBHOOK_SECRET: 'whsec_test_secret',
    TEST_RECIPIENT_EMAIL: 'buyer@example.com',
  };
}

function transaction(overrides = {}) {
  return {
    status: 'success',
    reference: 'ref_church_001',
    amount: 390_000,
    currency: 'NGN',
    domain: 'test',
    paid_at: '2026-05-01T10:00:00.000Z',
    customer: { email: 'buyer@example.com' },
    metadata: {
      product: 'zestage_license_v1',
      tier: 'church',
      licensee: 'Grace Church',
    },
    ...overrides,
  };
}

function withFetch(handler, fn) {
  const original = globalThis.fetch;
  globalThis.fetch = handler;
  return Promise.resolve(fn()).finally(() => { globalThis.fetch = original; });
}

function verifyFetch(tx = transaction()) {
  return async (input) => {
    assert.match(String(input), /\/transaction\/verify\/ref_/);
    return Response.json({ status: true, data: tx });
  };
}

function signedRequest(body, env, timestamp = Math.floor(Date.now() / 1000)) {
  const signature = createHmac('sha512', env.PAYSTACK_WEBHOOK_SECRET)
    .update(`${timestamp}.${body}`).digest('hex');
  return new Request('https://checkout.example/paystack/webhook', {
    method: 'POST',
    headers: { 'Paystack-Signature': `t=${timestamp},v1=whk_test:${signature}` },
    body,
  });
}

function chargeBody(reference = 'ref_church_001', status = 'success') {
  return JSON.stringify({
    event: 'charge.success',
    data: { status, reference },
  });
}

test('paystack configuration is fail-closed', () => {
  const env = paystackEnv();
  assert.equal(isConfigured(env), true);
  assert.equal(isConfigured({ ...env, PAYSTACK_WEBHOOK_SECRET: '' }), false);
  assert.equal(isConfigured({ ...env, PAYSTACK_WEBHOOK_SECRET: 'bad' }), false);
  assert.equal(isConfigured({ ...env, TEST_RECIPIENT_EMAIL: '' }), false);
  assert.equal(isConfigured({ ...env, PAYSTACK_MODE: 'live' }), false);
  assert.equal(isConfigured({ ...env, PAYSTACK_SECRET_KEY: 'not-a-key' }), false);
});

test('paystack price labels cover all three offers', () => {
  assert.equal(priceLabel('church'), 'NGN 3,900.00');
  assert.equal(priceLabel('supporter'), 'NGN 1,500.00');
  assert.equal(
    priceLabel('multi_campus'),
    'NGN 3,900.00 + NGN 1,500.00 per additional campus',
  );
  assert.equal(priceLabel('unknown'), null);
});

test('paystack amounts include the flat rate per additional campus', () => {
  assert.equal(amountFor('church'), 390_000);
  assert.equal(amountFor('supporter'), 150_000);
  assert.equal(amountFor('multi_campus', 1), 540_000);
  assert.equal(amountFor('multi_campus', 2), 690_000);
  assert.equal(amountFor('multi_campus', 50), 7_890_000);
  assert.throws(() => amountFor('multi_campus', 0));
  assert.throws(() => amountFor('multi_campus', 51));
  assert.throws(() => amountFor('multi_campus', 1.5));
  assert.throws(() => amountFor('church', 1));
});

test('paystack verifies a signed one-time charge and issues a perpetual order', async () => {
  const env = paystackEnv();
  const result = await withFetch(
    verifyFetch(),
    () => createProvider().parseWebhook(signedRequest(chargeBody(), env), env),
  );
  assert.equal(result.ok, true);
  assert.deepEqual(result.order, {
    orderId: 'ref_church_001',
    licensee: 'Grace Church',
    email: 'buyer@example.com',
    tier: 'church',
    extraCampuses: null,
  });
});

test('paystack multi-campus charge records the additional campus count', async () => {
  const env = paystackEnv();
  const tx = transaction({
    reference: 'ref_campus_003',
    amount: 690_000,
    metadata: {
      product: 'zestage_license_v1',
      tier: 'multi_campus',
      licensee: 'Hope Fellowship',
      extraCampuses: 2,
    },
  });
  const result = await withFetch(
    verifyFetch(tx),
    () => createProvider().parseWebhook(
      signedRequest(chargeBody('ref_campus_003'), env),
      env,
    ),
  );
  assert.equal(result.ok, true);
  assert.equal(result.order.tier, 'multi_campus');
  assert.equal(result.order.extraCampuses, 2);
  assert.equal(result.order.licensee, 'Hope Fellowship');
});

test('paystack rejects bad signatures, stale timestamps and bad payloads', async () => {
  const env = paystackEnv();
  const provider = createProvider();
  const body = chargeBody();
  const now = Math.floor(Date.now() / 1000);

  const forged = new Request('https://checkout.example/paystack/webhook', {
    method: 'POST',
    headers: { 'Paystack-Signature': `t=${now},v1=whk_test:${'0'.repeat(128)}` },
    body,
  });
  assert.equal((await provider.parseWebhook(forged, env)).status, 401);

  const stale = signedRequest(body, env, now - 3600);
  assert.equal((await provider.parseWebhook(stale, env)).status, 401);

  const unsigned = new Request('https://checkout.example/paystack/webhook', {
    method: 'POST', body,
  });
  assert.equal((await provider.parseWebhook(unsigned, env)).status, 401);

  const malformed = signedRequest('not json', env);
  assert.equal((await provider.parseWebhook(malformed, env)).status, 400);
});

test('paystack ignores unrelated events and pending charges', async () => {
  const env = paystackEnv();
  const provider = createProvider();
  const unrelated = signedRequest(JSON.stringify({ event: 'transfer.success', data: {} }), env);
  assert.deepEqual(await provider.parseWebhook(unrelated, env), { ok: true, ignore: 'ignored' });

  const pending = signedRequest(chargeBody('ref_pending', 'failed'), env);
  assert.deepEqual(await provider.parseWebhook(pending, env), { ok: true, ignore: 'pending' });
});

test('paystack accepts the legacy x-paystack-signature header', async () => {
  const env = paystackEnv();
  const body = chargeBody();
  const signature = createHmac('sha512', env.PAYSTACK_SECRET_KEY).update(body).digest('hex');
  const request = new Request('https://checkout.example/paystack/webhook', {
    method: 'POST',
    headers: { 'x-paystack-signature': signature },
    body,
  });
  const result = await withFetch(
    verifyFetch(),
    () => createProvider().parseWebhook(request, env),
  );
  assert.equal(result.ok, true);
});

test('paystack rejects charges that do not match the offer or metadata', async () => {
  const env = paystackEnv();
  await assert.rejects(
    withFetch(
      verifyFetch(transaction({ amount: 1 })),
      () => resolvePaidOrder({ env, reference: 'ref_church_001' }),
    ),
    /does not match/,
  );

  await assert.rejects(
    withFetch(
      verifyFetch(transaction({ currency: 'USD' })),
      () => resolvePaidOrder({ env, reference: 'ref_church_001' }),
    ),
    /does not match/,
  );

  await assert.rejects(
    withFetch(
      verifyFetch(transaction({
        metadata: { product: 'zestage_license_v1', tier: 'unknown', licensee: 'Grace Church' },
      })),
      () => resolvePaidOrder({ env, reference: 'ref_church_001' }),
    ),
    /does not match/,
  );

  await assert.rejects(
    withFetch(
      verifyFetch(transaction({
        reference: 'ref_campus_003',
        amount: 540_000,
        metadata: {
          product: 'zestage_license_v1',
          tier: 'multi_campus',
          licensee: 'Hope Fellowship',
          extraCampuses: 2,
        },
      })),
      () => resolvePaidOrder({ env, reference: 'ref_campus_003' }),
    ),
    /does not match/,
  );

  await assert.rejects(
    withFetch(
      verifyFetch(transaction({
        metadata: { product: 'zestage_license_v1', tier: 'church', licensee: '' },
      })),
      () => resolvePaidOrder({ env, reference: 'ref_church_001' }),
    ),
    /licensee/,
  );
});

test('paystack ignores charges without the Zestage product marker', async () => {
  const env = paystackEnv();
  const result = await withFetch(
    verifyFetch(transaction({ metadata: { tier: 'church' } })),
    () => resolvePaidOrder({ env, reference: 'ref_church_001' }),
  );
  assert.deepEqual(result, { ignored: 'ignored' });
});

test('paystack requires the test recipient in test mode', async () => {
  const env = paystackEnv();
  await assert.rejects(
    withFetch(
      verifyFetch(transaction({ customer: { email: 'other@example.com' } })),
      () => resolvePaidOrder({ env, reference: 'ref_church_001' }),
    ),
    /not authorized/,
  );
});

test('paystack checkout initialization charges the fixed NGN offer price', async () => {
  const env = paystackEnv();
  let captured;
  const url = await withFetch(
    async (input, init) => {
      captured = { input: String(input), body: JSON.parse(init.body) };
      return Response.json({
        status: true,
        data: { authorization_url: 'https://checkout.paystack.com/test_code' },
      });
    },
    () => createCheckout({
      tier: 'church',
      email: 'buyer@example.com',
      licensee: 'Grace Church',
      env,
      baseUrl: 'https://checkout.example',
    }),
  );
  assert.equal(url, 'https://checkout.paystack.com/test_code');
  assert.match(captured.input, /\/transaction\/initialize$/);
  assert.equal(captured.body.email, 'buyer@example.com');
  assert.equal(captured.body.amount, 390_000);
  assert.equal(captured.body.currency, 'NGN');
  assert.equal(captured.body.plan, undefined);
  assert.equal(captured.body.callback_url, 'https://checkout.example/paystack/callback');
  assert.equal(captured.body.metadata.product, 'zestage_license_v1');
  assert.equal(captured.body.metadata.tier, 'church');
  assert.equal(captured.body.metadata.licensee, 'Grace Church');
  assert.equal(captured.body.metadata.extraCampuses, undefined);
});

test('paystack checkout initialization adds the flat rate per extra campus', async () => {
  const env = paystackEnv();
  let captured;
  await withFetch(
    async (input, init) => {
      captured = { input: String(input), body: JSON.parse(init.body) };
      return Response.json({
        status: true,
        data: { authorization_url: 'https://checkout.paystack.com/campus_code' },
      });
    },
    () => createCheckout({
      tier: 'multi_campus',
      email: 'buyer@example.com',
      licensee: 'Hope Fellowship',
      extraCampuses: 2,
      env,
      baseUrl: 'https://checkout.example',
    }),
  );
  assert.equal(captured.body.amount, 690_000);
  assert.equal(captured.body.currency, 'NGN');
  assert.equal(captured.body.metadata.tier, 'multi_campus');
  assert.equal(captured.body.metadata.extraCampuses, 2);
});

test('paystack refuses to initialize checkout with invalid campus counts', async () => {
  await assert.rejects(
    createCheckout({
      tier: 'multi_campus',
      email: 'buyer@example.com',
      licensee: 'Hope Fellowship',
      extraCampuses: 0,
      env: paystackEnv(),
      baseUrl: 'https://checkout.example',
    }),
    /Additional campus count is invalid/,
  );
  await assert.rejects(
    createCheckout({
      tier: 'unknown',
      email: 'buyer@example.com',
      licensee: 'Hope Fellowship',
      env: paystackEnv(),
      baseUrl: 'https://checkout.example',
    }),
    /Unknown Paystack license offer/,
  );
});

test('paystack parses refund.processed webhooks into revocation actions', async () => {
  const provider = createProvider();
  const env = paystackEnv();
  const refundPayload = JSON.stringify({
    event: 'refund.processed',
    data: {
      id: 99123,
      domain: 'test',
      status: 'processed',
      reference: 'ref_refund_001',
      transaction_reference: 'tx_paid_001',
    },
  });
  const parsed = await provider.parseWebhook(signedRequest(refundPayload, env), env);
  assert.deepEqual(parsed, {
    ok: true,
    action: 'revoke',
    eventId: 'ref_refund_001',
    revocation: {
      orderId: 'tx_paid_001',
      reason: 'refunded',
      ref: 'ref_refund_001',
    },
  });

  const liveDomainPayload = JSON.stringify({
    event: 'refund.processed',
    data: {
      domain: 'live',
      status: 'processed',
      transaction_reference: 'tx_paid_001',
    },
  });
  assert.deepEqual(
    await provider.parseWebhook(signedRequest(liveDomainPayload, env), env),
    { ok: true, ignore: 'ignored' },
  );

  const pendingPayload = JSON.stringify({
    event: 'refund.processed',
    data: {
      domain: 'test',
      status: 'pending',
      transaction_reference: 'tx_paid_001',
    },
  });
  assert.deepEqual(
    await provider.parseWebhook(signedRequest(pendingPayload, env), env),
    { ok: true, ignore: 'pending' },
  );

  const missingRefPayload = JSON.stringify({
    event: 'refund.processed',
    data: { domain: 'test', status: 'processed' },
  });
  const missingRef = await provider.parseWebhook(signedRequest(missingRefPayload, env), env);
  assert.equal(missingRef.ok, false);
  assert.equal(missingRef.status, 400);
});
