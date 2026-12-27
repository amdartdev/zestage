// Compatible with Zestage's offline Ed25519 key format.
const pkcs8SeedPrefix = Uint8Array.of(
  0x30, 0x2e, 0x02, 0x01, 0x00, 0x30, 0x05, 0x06,
  0x03, 0x2b, 0x65, 0x70, 0x04, 0x22, 0x04, 0x20,
);

export const licenseTiers = Object.freeze({
  church: 'Church / Single Booth',
  multi_campus: 'Multi-Campus / Ministry',
  supporter: 'Supporter',
});

export const maxExtraCampuses = 50;

function decodeKey(value) {
  const bytes = Uint8Array.from(atob(value.trim()), (character) =>
    character.charCodeAt(0),
  );
  if (bytes.length !== 32) {
    throw new Error('Ed25519 keys must be 32 bytes.');
  }
  return bytes;
}

function base64Url(bytes) {
  return btoa(String.fromCharCode(...bytes))
    .replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '');
}

export function licensePayload({
  licenseId,
  licensee,
  email,
  tier,
  issuedAt,
  extraCampuses = null,
}) {
  if (
    typeof licenseId !== 'string' || !licenseId.trim() ||
    typeof licensee !== 'string' || !licensee.trim() ||
    typeof email !== 'string' || !email.trim() ||
    !Object.hasOwn(licenseTiers, tier)
  ) {
    throw new Error('License details are incomplete.');
  }
  const payload = {
    v: 1,
    id: licenseId.trim(),
    licensee: licensee.trim(),
    email: email.trim(),
    tier,
    issuedAt: new Date(issuedAt).toISOString(),
  };
  if (tier === 'multi_campus') {
    if (!Number.isSafeInteger(extraCampuses) ||
        extraCampuses < 1 || extraCampuses > maxExtraCampuses) {
      throw new Error('Multi-campus licenses require a valid additional campus count.');
    }
    payload.extraCampuses = extraCampuses;
  } else if (extraCampuses != null) {
    throw new Error('Only multi-campus licenses include additional campuses.');
  }
  return payload;
}

export async function hashLicenseId(licenseId) {
  if (typeof licenseId !== 'string' || !licenseId.trim()) {
    throw new Error('License ID is required.');
  }
  const digest = new Uint8Array(
    await crypto.subtle.digest('SHA-256', new TextEncoder().encode(licenseId.trim())),
  );
  return Array.from(digest, (byte) => byte.toString(16).padStart(2, '0')).join('');
}

export async function signLicense(payload, { seedBase64, publicKeyBase64 }) {
  const seed = decodeKey(seedBase64);
  const privateKeyBytes = new Uint8Array(pkcs8SeedPrefix.length + seed.length);
  privateKeyBytes.set(pkcs8SeedPrefix);
  privateKeyBytes.set(seed, pkcs8SeedPrefix.length);

  const algorithm = { name: 'Ed25519' };
  const privateKey = await crypto.subtle.importKey(
    'pkcs8', privateKeyBytes, algorithm, false, ['sign'],
  );
  const publicKey = await crypto.subtle.importKey(
    'raw', decodeKey(publicKeyBase64), algorithm, false, ['verify'],
  );
  const payloadBytes = new TextEncoder().encode(JSON.stringify(payload));
  const signature = new Uint8Array(
    await crypto.subtle.sign(algorithm, privateKey, payloadBytes),
  );
  if (!(await crypto.subtle.verify(algorithm, publicKey, signature, payloadBytes))) {
    throw new Error('License signing key does not match the app public key.');
  }
  return `ZESTAGE-LIC1.${base64Url(payloadBytes)}.${base64Url(signature)}`;
}
