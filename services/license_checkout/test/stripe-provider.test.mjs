import test from 'node:test';
import assert from 'node:assert/strict';
import { createProvider, resolvePaidOrder } from '../src/providers/stripe.mjs';

function stripeEnv() {
  return {
    STRIPE_MODE: 'test',
    TEST_RECIPIENT_EMAIL: 'buyer@example.com',
    STRIPE_SECRET_KEY: 'sk_test_mock',
    STRIPE_WEBHOOK_SECRET: 'whsec_test_only',
    STRIPE_CHURCH_PRICE_ID: 'price_church',
    STRIPE_CHURCH_PAYMENT_LINK_ID: 'plink_church',
    STRIPE_SUPPORTER_PRICE_ID: 'price_supporter',
    STRIPE_SUPPORTER_PAYMENT_LINK_ID: 'plink_supporter',
  };
}

function paidSession() {
  return {
    id: 'cs_test_verified',
    mode: 'payment',
    status: 'complete',
    livemode: false,
    payment_status: 'paid',
    payment_link: 'plink_church',
    currency: 'usd',
    amount_subtotal: 3900,
    amount_total: 3900,
    metadata: { product: 'zestage_license_v1', tier: 'church' },
    line_items: {
      has_more: false,
      data: [{ quantity: 1, price: {
        id: 'price_church', type: 'one_time', currency: 'usd', unit_amount: 3900,
      } }],
    },
    total_details: { amount_discount: 0 },
    customer_details: { email: 'buyer@example.com' },
    custom_fields: [{ key: 'licensee', text: { value: 'Grace Church' } }],
  };
}

test('stripe provider normalizes a verified paid checkout session', async () => {
  const env = stripeEnv();
  const session = paidSession();
  const stripe = { checkout: { sessions: { retrieve: async () => session } } };
  const resolved = await resolvePaidOrder({ stripe, env, sessionId: session.id });
  assert.deepEqual(resolved.order, {
    orderId: session.id,
    licensee: 'Grace Church',
    email: 'buyer@example.com',
    tier: 'church',
  });
});

test('stripe provider ignores unpaid and unrelated sessions, rejects mismatches', async () => {
  const env = stripeEnv();
  const session = paidSession();
  const stripe = { checkout: { sessions: { retrieve: async () => session } } };

  session.payment_status = 'unpaid';
  assert.deepEqual(await resolvePaidOrder({ stripe, env, sessionId: session.id }), { ignored: 'pending' });

  session.payment_status = 'paid';
  const metadata = session.metadata;
  session.metadata = {};
  assert.deepEqual(await resolvePaidOrder({ stripe, env, sessionId: session.id }), { ignored: 'ignored' });
  session.metadata = metadata;

  session.amount_total = 100;
  await assert.rejects(resolvePaidOrder({ stripe, env, sessionId: session.id }), /does not match/);
  session.amount_total = 3900;
  session.line_items.data[0].price.id = 'price_supporter';
  await assert.rejects(resolvePaidOrder({ stripe, env, sessionId: session.id }), /does not match/);
});

test('stripe provider reports configuration state', () => {
  const env = stripeEnv();
  const provider = createProvider({ stripe: {}, StripeSdk: {} });
  assert.equal(provider.isConfigured(env), true);
  assert.equal(provider.isConfigured({ ...env, STRIPE_SECRET_KEY: '' }), false);
});
