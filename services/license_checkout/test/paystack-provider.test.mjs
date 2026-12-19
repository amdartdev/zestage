import test from 'node:test';
import assert from 'node:assert/strict';
import { createHmac } from 'node:crypto';
import {
  createProvider,
  createCheckout,
  isConfigured,
  priceLabel,
  resetPlanCache,
  resolvePaidOrder,
} from '../src/providers/paystack.mjs';

const plans = {
  PLN_church: {
    plan_code: 'PLN_church',
    amount: 500000,
    currency: 'NGN',
    interval: 'monthly',
    domain: 'test',
  },
  PLN_supporter: {
    plan_code: 'PLN_supporter',
    amount: 150000,
    currency: 'NGN',
    interval: 'monthly',
    domain: 'test',
  },
};

function paystackEnv() {
  return {
    PAYSTACK_SECRET_KEY: 'sk_test_mock',
    PAYSTACK_WEBHOOK_SECRET: 'whsec_test_secret',
    PAYSTACK_PLAN_CHURCH: 'PLN_church',
    PAYSTACK_PLAN_SUPPORTER: 'PLN_supporter',
    PAYSTACK_GRACE_DAYS: '5',
    TEST_RECIPIENT_EMAIL: 'buyer@example.com',
  };
}

function transaction(overrides = {}) {
  return {
    status: 'success',
    reference: 'ref_church_001',
    amount: 500000,
    currency: 'NGN',
    domain: 'test',
    paid_at: '2026-05-01T10:00:00.000Z',
    plan: { plan_code: 'PLN_church' },
    customer: { email: 'buyer@example.com' },
    metadata: { licensee: 'Grace Church' },
    ...overrides,
  };
}

function paystackFetch({ tx = transaction(), planData = plans, calls = [] } = {}) {
  return async (input, init) => {
    const url = String(input);
    calls.push({ url, init });
    if (url.includes('/transaction/verify/')) {
      return Response.json({ status: true, data: tx });
    }
    if (url.includes('/plan/')) {
      const code = decodeURIComponent(url.split('/plan/')[1]);
      const plan = planData[code];
      if (!plan) return Response.json({ status: false }, { status: 404 });
      return Response.json({ status: true, data: plan });
    }
    return Response.json({ status: false }, { status: 404 });
  };
}

function withFetch(handler, fn) {
  const original = globalThis.fetch;
  globalThis.fetch = handler;
  return Promise.resolve(fn()).finally(() => { globalThis.fetch = original; });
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
  assert.equal(isConfigured({ ...env, PAYSTACK_PLAN_CHURCH: 'bad' }), false);
  assert.equal(isConfigured({ ...env, PAYSTACK_WEBHOOK_SECRET: '' }), false);
  assert.equal(isConfigured({ ...env, TEST_RECIPIENT_EMAIL: '' }), false);
  assert.equal(isConfigured({ ...env, PAYSTACK_MODE: 'live' }), false);
  assert.equal(isConfigured({ ...env, PAYSTACK_SECRET_KEY: 'not-a-key' }), false);
});

test('paystack verifies a signed subscription charge against its plan', async () => {
  resetPlanCache();
  const env = paystackEnv();
  const result = await withFetch(
    paystackFetch(),
    () => createProvider().parseWebhook(signedRequest(chargeBody(), env), env),
  );
  assert.equal(result.ok, true);
  assert.deepEqual(result.order, {
    orderId: 'ref_church_001',
    licensee: 'Grace Church',
    email: 'buyer@example.com',
    tier: 'church',
    expiresAt: '2026-06-06T10:00:00.000Z',
  });
});

test('paystack renewal charges extend the license expiry', async () => {
  resetPlanCache();
  const env = paystackEnv();
  const result = await withFetch(
    paystackFetch({
      tx: transaction({ reference: 'ref_renewal_002', paid_at: '2026-06-01T10:00:00.000Z' }),
    }),
    () => createProvider().parseWebhook(
      signedRequest(chargeBody('ref_renewal_002'), env),
      env,
    ),
  );
  assert.equal(result.order.orderId, 'ref_renewal_002');
  assert.equal(result.order.expiresAt, '2026-07-06T10:00:00.000Z');
});

test('paystack rejects bad signatures, stale timestamps and bad payloads', async () => {
  resetPlanCache();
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
  resetPlanCache();
  const env = paystackEnv();
  const provider = createProvider();
  const unrelated = signedRequest(JSON.stringify({ event: 'subscription.create', data: {} }), env);
  assert.deepEqual(await provider.parseWebhook(unrelated, env), { ok: true, ignore: 'ignored' });

  const pending = signedRequest(chargeBody('ref_pending', 'failed'), env);
  assert.deepEqual(await provider.parseWebhook(pending, env), { ok: true, ignore: 'pending' });
});

test('paystack accepts the legacy x-paystack-signature header', async () => {
  resetPlanCache();
  const env = paystackEnv();
  const body = chargeBody();
  const signature = createHmac('sha512', env.PAYSTACK_SECRET_KEY).update(body).digest('hex');
  const request = new Request('https://checkout.example/paystack/webhook', {
    method: 'POST',
    headers: { 'x-paystack-signature': signature },
    body,
  });
  const result = await withFetch(
    paystackFetch(),
    () => createProvider().parseWebhook(request, env),
  );
  assert.equal(result.ok, true);
});

test('paystack rejects charges that do not match the configured plan', async () => {
  resetPlanCache();
  const env = paystackEnv();
  await assert.rejects(
    withFetch(
      paystackFetch({ tx: transaction({ currency: 'USD' }) }),
      () => resolvePaidOrder({ env, reference: 'ref_church_001' }),
    ),
    /does not match/,
  );

  resetPlanCache();
  await assert.rejects(
    withFetch(
      paystackFetch({ tx: transaction({ plan: { plan_code: 'PLN_unknown' } }) }),
      () => resolvePaidOrder({ env, reference: 'ref_church_001' }),
    ),
    /not configured/,
  );

  resetPlanCache();
  await assert.rejects(
    withFetch(
      paystackFetch({ planData: { ...plans, PLN_church: { ...plans.PLN_church, domain: 'live' } } }),
      () => resolvePaidOrder({ env, reference: 'ref_church_001' }),
    ),
    /invalid/,
  );
});

test('paystack requires the test recipient and a valid licensee for test charges', async () => {
  resetPlanCache();
  const env = paystackEnv();
  await assert.rejects(
    withFetch(
      paystackFetch({ tx: transaction({ customer: { email: 'other@example.com' } }) }),
      () => resolvePaidOrder({ env, reference: 'ref_church_001' }),
    ),
    /not authorized/,
  );
});

test('paystack checkout initialization uses the configured plan', async () => {
  resetPlanCache();
  const env = paystackEnv();
  let captured;
  const url = await withFetch(
    async (input, init) => {
      const target = String(input);
      if (target.includes('/plan/')) {
        return Response.json({ status: true, data: plans.PLN_church });
      }
      captured = { input: target, body: JSON.parse(init.body) };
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
  assert.equal(captured.body.plan, 'PLN_church');
  assert.equal(captured.body.email, 'buyer@example.com');
  assert.equal(captured.body.amount, 500000);
  assert.equal(captured.body.currency, 'NGN');
  assert.equal(captured.body.callback_url, 'https://checkout.example/paystack/callback');
  assert.equal(captured.body.metadata.licensee, 'Grace Church');
  assert.equal(captured.body.metadata.tier, 'church');
});

test('paystack price labels come from the plan and are cached', async () => {
  resetPlanCache();
  const env = paystackEnv();
  const calls = [];
  const label = await withFetch(
    paystackFetch({ calls }),
    () => priceLabel('church', env),
  );
  assert.equal(label, 'NGN 5000.00');
  assert.equal(calls.filter((call) => call.url.includes('/plan/')).length, 1);

  const second = await withFetch(
    paystackFetch({ calls }),
    () => priceLabel('church', env),
  );
  assert.equal(second, 'NGN 5000.00');
  assert.equal(calls.filter((call) => call.url.includes('/plan/')).length, 1);
});

test('paystack refuses to initialize checkout without configured plans', async () => {
  await assert.rejects(
    createCheckout({
      tier: 'church',
      email: 'buyer@example.com',
      licensee: 'Grace Church',
      env: { ...paystackEnv(), PAYSTACK_PLAN_CHURCH: '' },
      baseUrl: 'https://checkout.example',
    }),
    /Unknown Paystack license plan/,
  );
});
