import test from 'node:test';
import assert from 'node:assert/strict';
import { createHmac } from 'node:crypto';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
import { createMailer } from '../src/mailer.mjs';

test('Gmail relay verifies the signed message, checks quota and deduplicates delivery', async () => {
  const secret = 'a-test-secret-at-least-32-characters-long';
  const values = new Map([['MAIL_RELAY_SECRET', secret]]);
  const sent = [];
  let quota = 1;
  let locked = false;
  const context = vm.createContext({
    ContentService: {
      MimeType: { JSON: 'json' },
      createTextOutput: (body) => ({
        setMimeType: () => ({ body }),
      }),
    },
    PropertiesService: {
      getScriptProperties: () => ({
        getProperty: (name) => values.get(name),
        setProperty: (name, value) => values.set(name, value),
        deleteProperty: (name) => values.delete(name),
        getProperties: () => Object.fromEntries(values),
      }),
    },
    LockService: {
      getScriptLock: () => ({
        tryLock: () => !locked && (locked = true),
        hasLock: () => locked,
        releaseLock: () => { locked = false; },
      }),
    },
    Utilities: {
      computeHmacSha256Signature: (data, key) =>
        Array.from(createHmac('sha256', key).update(data).digest()),
      base64DecodeWebSafe: (data) => [...Buffer.from(data, 'base64url')],
      newBlob: (data, type, filename) => ({
        type, filename, data,
        getDataAsString: () => Buffer.from(data).toString('utf8'),
      }),
    },
    MailApp: {
      getRemainingDailyQuota: () => quota,
      sendEmail: (message) => {
        quota--;
        sent.push(message);
      },
    },
  });
  vm.runInContext(readFileSync(new URL('../apps-script/Code.gs', import.meta.url), 'utf8'), context);
  let captured;
  const mailer = createMailer({
    MAIL_RELAY_URL: 'https://script.google.com/macros/s/test_id/exec',
    MAIL_RELAY_SECRET: secret,
  }, async (_, options) => {
    captured = JSON.parse(options.body);
    const response = context.doPost({ postData: { contents: options.body } });
    return Response.json(JSON.parse(response.body));
  });
  const order = {
    licenseId: 'ZST-0123456789ABCDEF01234567',
    email: 'buyer@example.com',
    licensee: 'Grace Church',
    tier: 'church',
    licenseKey: 'ZESTAGE-LIC1.payload.signature',
  };
  await mailer.send(order);
  await mailer.send(order);
  assert.equal(sent.length, 1);
  assert.equal(sent[0].to, order.email);
  assert.equal(sent[0].attachments[0].data, order.licenseKey + '\n');
  await assert.rejects(mailer.send({ ...order, licenseId: 'ZST-0123456789ABCDEF01234568' }));
  assert.equal(sent.length, 1);
  const forged = { ...captured, signature: '0'.repeat(64) };
  const response = context.doPost({ postData: { contents: JSON.stringify(forged) } });
  assert.equal(JSON.parse(response.body).ok, false);
});
