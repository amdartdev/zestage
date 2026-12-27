import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { hashLicenseId, licensePayload, signLicense } from '../src/license.mjs';
import { productionPublicKeyBase64 } from '../src/verification-key.mjs';
import { renderRevokedLicensesDart } from '../tools/sync-revocations.mjs';

test('signs the canonical payload with an interoperable Ed25519 key', async () => {
  const pair = await crypto.subtle.generateKey('Ed25519', true, ['sign', 'verify']);
  const privateKey = Buffer.from(await crypto.subtle.exportKey('pkcs8', pair.privateKey));
  const publicKey = Buffer.from(await crypto.subtle.exportKey('raw', pair.publicKey));
  const payload = licensePayload({
    licenseId: 'ZST-TEST-123',
    licensee: 'Grace Church',
    email: 'media@example.com',
    tier: 'church',
    issuedAt: '2026-12-18T00:00:00Z',
  });
  const configuration = {
    seedBase64: privateKey.subarray(-32).toString('base64'),
    publicKeyBase64: publicKey.toString('base64'),
  };
  const key = await signLicense(payload, configuration);
  const [prefix, encodedPayload, encodedSignature] = key.split('.');
  assert.equal(prefix, 'ZESTAGE-LIC1');
  assert.deepEqual(JSON.parse(Buffer.from(encodedPayload, 'base64url')), payload);
  assert.equal(
    await crypto.subtle.verify(
      'Ed25519', pair.publicKey, Buffer.from(encodedSignature, 'base64url'),
      Buffer.from(encodedPayload, 'base64url'),
    ),
    true,
  );
  assert.equal(await signLicense(payload, configuration), key);

  const other = await crypto.subtle.generateKey('Ed25519', true, ['sign', 'verify']);
  const otherPublicKey = Buffer.from(await crypto.subtle.exportKey('raw', other.publicKey));
  await assert.rejects(
    signLicense(payload, { ...configuration, publicKeyBase64: otherPublicKey.toString('base64') }),
    /does not match/,
  );
});

test('rejects incomplete and unknown license details', () => {
  const details = {
    licenseId: 'ZST-1',
    licensee: 'Grace Church',
    email: 'media@example.com',
    tier: 'church',
    issuedAt: '2026-12-18T00:00:00Z',
  };
  for (const invalid of [
    { licensee: '' },
    { email: ' ' },
    { tier: 'unknown' },
    { tier: 'multi_campus' },
    { tier: 'church', extraCampuses: 1 },
  ]) {
    assert.throws(() => licensePayload({ ...details, ...invalid }));
  }
  for (const extraCampuses of [0, 51, 1.5]) {
    assert.throws(() => licensePayload({
      ...details, tier: 'multi_campus', extraCampuses,
    }));
  }
  const campus = licensePayload({
    ...details, tier: 'multi_campus', extraCampuses: 2,
  });
  assert.equal(campus.tier, 'multi_campus');
  assert.equal(campus.extraCampuses, 2);
});

test('backend and Flutter share the public verification key and test fixture', async () => {
  const source = readFileSync(
    new URL('../../../lib/core/licensing/license_verifier.dart', import.meta.url),
    'utf8',
  );
  assert.ok(source.includes(`'${productionPublicKeyBase64}'`));
  const fixture = JSON.parse(readFileSync(new URL('./fixtures/interop.json', import.meta.url), 'utf8'));
  // Published RFC 8032 test-vector seed. This is not the production key.
  const seed = Buffer.from('9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60', 'hex').toString('base64');
  assert.equal(await signLicense(fixture.payload, {
    seedBase64: seed, publicKeyBase64: fixture.publicKey,
  }), fixture.key);
  assert.notEqual(fixture.publicKey, productionPublicKeyBase64);
});

test('hashLicenseId produces deterministic lowercase SHA-256 hex and sync renderer sorts hashes', async () => {
  const hash = await hashLicenseId('  ZST-STRIPE-INTEROP  ');
  assert.equal(hash, await hashLicenseId('ZST-STRIPE-INTEROP'));
  assert.match(hash, /^[0-9a-f]{64}$/);
  const dart = renderRevokedLicensesDart(['b'.repeat(64), 'a'.repeat(64), 'b'.repeat(64)]);
  assert.match(dart, /const Set<String> kRevokedLicenseIdHashes = <String>\{/);
  assert.ok(dart.indexOf('a'.repeat(64)) < dart.indexOf('b'.repeat(64)));
});
