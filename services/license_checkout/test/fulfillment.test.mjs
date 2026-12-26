import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import { generateKeyPairSync } from 'node:crypto';
import { D1OrderStore } from '../src/d1-store.mjs';
import { fulfillPaidOrder, revokeOrder } from '../src/fulfillment.mjs';
import { hashLicenseId } from '../src/license.mjs';
import { licenseEmail } from '../src/email-message.mjs';

function fixture() {
  const database = new DatabaseSync(':memory:');
  for (const file of [
    '0001_license_orders.sql',
    '0002_multi_campus_license.sql',
    '0003_license_revocations.sql',
  ]) {
    database.exec(readFileSync(new URL(`../migrations/${file}`, import.meta.url), 'utf8'));
  }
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
    LICENSE_MODE: 'test',
    LICENSE_PRIVATE_SEED_BASE64: privateKey.export({ format: 'der', type: 'pkcs8' })
      .subarray(-32).toString('base64'),
    LICENSE_PUBLIC_KEY_BASE64: publicKey.export({ format: 'der', type: 'spki' })
      .subarray(-32).toString('base64'),
    DB: db,
  };
  const order = {
    orderId: 'cs_test_verified',
    licensee: 'Grace Church',
    email: 'buyer@example.com',
    tier: 'church',
    extraCampuses: null,
  };
  const sent = [];
  const store = new D1OrderStore(db);
  const input = {
    store,
    env,
    order,
    mailer: { send: async (record) => sent.push(licenseEmail(record)) },
    now: () => 1_797_552_000_000,
  };
  return { database, order, sent, input, store };
}

test('verified paid order issues and emails one durable license', async (t) => {
  const { database, order, store, sent, input } = fixture();
  t.after(() => database.close());
  assert.equal(await fulfillPaidOrder(input), 'delivered');
  const record = await store.get(order.orderId);
  assert.ok(record.emailSentAt);
  assert.equal(record.licensee, 'Grace Church');
  assert.equal(record.tier, 'church');
  assert.equal(sent[0].to, 'buyer@example.com');
  assert.equal(sent[0].attachment.content, record.licenseKey + '\n');
  assert.match(sent[0].attachment.filename, /^ZST-.*\.zlic$/);
  assert.doesNotMatch(sent[0].text, /Active through/);
  assert.equal(await fulfillPaidOrder(input), 'already-delivered');
  assert.equal(sent.length, 1);
});

test('multi-campus orders embed the campus count in the license and email', async (t) => {
  const { database, order, sent, input } = fixture();
  t.after(() => database.close());
  assert.equal(await fulfillPaidOrder({
    ...input,
    order: { ...order, orderId: 'ref_campus_003', tier: 'multi_campus', extraCampuses: 2 },
  }), 'delivered');
  assert.match(sent[0].text, /Campuses covered: 3 \(1 base \+ 2 additional\)\./);
  assert.match(sent[0].text, /License: Multi-Campus \/ Ministry/);
  assert.match(sent[0].text, /This is a one-time purchase\. Your license is perpetual/);
  assert.doesNotMatch(sent[0].text, /Active through|expiresAt/);
  const key = sent[0].attachment.content.trim();
  const encoded = key.split('.')[1].replaceAll('-', '+').replaceAll('_', '/');
  const payload = JSON.parse(Buffer.from(encoded, 'base64').toString('utf8'));
  assert.equal(payload.tier, 'multi_campus');
  assert.equal(payload.extraCampuses, 2);
  assert.equal(payload.expiresAt, undefined);
});

test('multi-campus orders require a valid additional campus count', async (t) => {
  const { database, order, store, sent, input } = fixture();
  t.after(() => database.close());
  for (const extraCampuses of [null, 0, 51, 1.5]) {
    await assert.rejects(fulfillPaidOrder({
      ...input,
      order: { ...order, tier: 'multi_campus', extraCampuses },
    }), /campus count|additional campuses/);
  }
  await assert.rejects(fulfillPaidOrder({
    ...input,
    order: { ...order, extraCampuses: 1 },
  }), /Only multi-campus/);
  assert.equal(await store.get(order.orderId), null);
  assert.deepEqual(sent, []);
});

test('invalid order details fail closed before issuing a license', async (t) => {
  const { database, store, sent, input } = fixture();
  t.after(() => database.close());
  await assert.rejects(fulfillPaidOrder({
    ...input,
    order: { ...input.order, tier: 'unknown' },
  }));
  assert.equal(await store.get(input.order.orderId), null);
  assert.deepEqual(sent, []);
});

test('retry after email failure uses the previously issued license', async (t) => {
  const { database, order, store, sent, input } = fixture();
  t.after(() => database.close());
  await assert.rejects(fulfillPaidOrder({
    ...input, mailer: { send: async () => { throw new Error('temporary failure'); } },
  }), /temporary failure/);
  const before = await store.get(order.orderId);
  assert.ok(before.licenseKey);
  assert.equal(before.emailSentAt, null);
  assert.equal(await fulfillPaidOrder(input), 'delivered');
  assert.equal((await store.get(order.orderId)).licenseKey, before.licenseKey);
  assert.equal(sent.length, 1);
});

test('concurrent fulfillment cannot generate or send two licenses', async (t) => {
  const { database, order, store, input } = fixture();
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
    fulfillPaidOrder(idempotentInput), fulfillPaidOrder(idempotentInput),
  ]);
  assert.ok(results.some((result) => result.status === 'fulfilled' && result.value === 'delivered'));
  assert.equal(deliveries, 1);
  assert.equal(database.prepare('SELECT COUNT(*) AS total FROM license_orders').get().total, 1);
  assert.ok((await store.get(order.orderId)).emailSentAt);
});

test('revoking an order marks it revoked, is idempotent, and blocks re-fulfillment', async (t) => {
  const { database, order, store, sent, input } = fixture();
  t.after(() => database.close());

  assert.equal((await revokeOrder({ store, orderId: order.orderId })).outcome, 'not-found');

  assert.equal(await fulfillPaidOrder(input), 'delivered');
  const issued = await store.get(order.orderId);
  assert.equal(issued.revokedAt, null);

  const first = await revokeOrder({
    store,
    orderId: order.orderId,
    reason: 'refunded',
    ref: 'ref_123',
    now: () => 1_797_600_000_000,
  });
  assert.equal(first.outcome, 'revoked');
  assert.equal(first.licenseId, issued.licenseId);
  assert.equal(first.licenseIdHash, await hashLicenseId(issued.licenseId));

  const stored = await store.get(order.orderId);
  assert.equal(stored.revokedAt, 1_797_600_000_000);
  assert.equal(stored.revokedReason, 'refunded');
  assert.equal(stored.revokedRef, 'ref_123');

  const second = await revokeOrder({ store, licenseId: issued.licenseId });
  assert.equal(second.outcome, 'already-revoked');
  assert.equal(second.licenseId, issued.licenseId);

  assert.equal(await fulfillPaidOrder(input), 'revoked');
  assert.equal(sent.length, 1);
});
