import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import { generateKeyPairSync } from 'node:crypto';
import { D1OrderStore } from '../src/d1-store.mjs';
import { fulfillSession } from '../src/orders.mjs';
import { licenseEmail } from '../src/email-message.mjs';

const schema = readFileSync(new URL('../migrations/0001_license_orders.sql', import.meta.url), 'utf8');

function fixture() {
  const database = new DatabaseSync(':memory:');
  database.exec(schema);
  const db = {
    prepare(sql) {
      const statement = database.prepare(sql);
      return {
        bind(...args) {
          return {
            first: async () => statement.get(...args) ?? null,
            run: async () => ({ meta: { changes: Number(statement.run(...args).changes) } }),
          };
        },
      };
    },
  };
  const { privateKey, publicKey } = generateKeyPairSync('ed25519');
  const env = {
    STRIPE_MODE: 'test',
    TEST_RECIPIENT_EMAIL: 'buyer@example.com',
    STRIPE_CHURCH_PRICE_ID: 'price_church',
    STRIPE_CHURCH_PAYMENT_LINK_ID: 'plink_church',
    STRIPE_SUPPORTER_PRICE_ID: 'price_supporter',
    STRIPE_SUPPORTER_PAYMENT_LINK_ID: 'plink_supporter',
    LICENSE_PRIVATE_SEED_BASE64: privateKey.export({ format: 'der', type: 'pkcs8' })
      .subarray(-32).toString('base64'),
    LICENSE_PUBLIC_KEY_BASE64: publicKey.export({ format: 'der', type: 'spki' })
      .subarray(-32).toString('base64'),
  };
  const session = {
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
  const sent = [];
  const store = new D1OrderStore(db);
  const input = {
    stripe: { checkout: { sessions: { retrieve: async () => session } } },
    store,
    env,
    sessionId: session.id,
    mailer: { send: async (order) => sent.push(licenseEmail(order)) },
    now: () => 1_797_552_000_000,
  };
  return { database, session, sent, input, store };
}

test('verified paid checkout issues and emails one durable license', async (t) => {
  const { database, session, store, sent, input } = fixture();
  t.after(() => database.close());
  assert.equal(await fulfillSession(input), 'delivered');
  const order = await store.get(session.id);
  assert.ok(order.emailSentAt);
  assert.equal(order.licensee, 'Grace Church');
  assert.equal(order.tier, 'church');
  assert.equal(sent[0].to, 'buyer@example.com');
  assert.equal(sent[0].attachment.content, order.licenseKey + '\n');
  assert.match(sent[0].attachment.filename, /^ZST-.*\.zlic$/);
  assert.equal(await fulfillSession(input), 'already-delivered');
  assert.equal(sent.length, 1);
});

test('unpaid and unrelated sessions issue no license; mismatches fail closed', async (t) => {
  const { database, session, store, sent, input } = fixture();
  t.after(() => database.close());
  session.payment_status = 'unpaid';
  assert.equal(await fulfillSession(input), 'pending');
  session.payment_status = 'paid';
  const metadata = session.metadata;
  session.metadata = {};
  assert.equal(await fulfillSession(input), 'ignored');
  session.metadata = metadata;
  session.amount_total = 100;
  await assert.rejects(fulfillSession(input), /does not match/);
  session.amount_total = 3900;
  session.line_items.data[0].price.id = 'price_supporter';
  await assert.rejects(fulfillSession(input), /does not match/);
  assert.equal(await store.get(session.id), null);
  assert.deepEqual(sent, []);
});

test('retry after email failure uses the previously issued license', async (t) => {
  const { database, session, store, sent, input } = fixture();
  t.after(() => database.close());
  await assert.rejects(fulfillSession({
    ...input, mailer: { send: async () => { throw new Error('temporary failure'); } },
  }), /temporary failure/);
  const before = await store.get(session.id);
  assert.ok(before.licenseKey);
  assert.equal(before.emailSentAt, null);
  assert.equal(await fulfillSession(input), 'delivered');
  assert.equal((await store.get(session.id)).licenseKey, before.licenseKey);
  assert.equal(sent.length, 1);
});

test('concurrent fulfillment cannot generate or send two licenses', async (t) => {
  const { database, session, store, input } = fixture();
  t.after(() => database.close());
  let deliveries = 0;
  const idempotentInput = {
    ...input,
    mailer: { send: async () => {
      deliveries++;
      await new Promise((resolve) => setTimeout(resolve, 20));
    } },
  };
  const results = await Promise.allSettled([
    fulfillSession(idempotentInput), fulfillSession(idempotentInput),
  ]);
  assert.ok(results.some((result) => result.status === 'fulfilled' && result.value === 'delivered'));
  assert.equal(deliveries, 1);
  assert.equal(database.prepare('SELECT COUNT(*) AS total FROM license_orders').get().total, 1);
  assert.ok((await store.get(session.id)).emailSentAt);
});
