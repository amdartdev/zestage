import { hashLicenseId, licensePayload, licenseTiers, maxExtraCampuses, signLicense } from './license.mjs';
import { productionPublicKeyBase64 } from './verification-key.mjs';

async function licenseIdForOrder(orderId) {
  const digest = new Uint8Array(
    await crypto.subtle.digest('SHA-256', new TextEncoder().encode(orderId)),
  );
  const hex = Array.from(digest.subarray(0, 12), (byte) =>
    byte.toString(16).padStart(2, '0'),
  ).join('').toUpperCase();
  return `ZST-${hex}`;
}

function assertSigningConfigured(env) {
  if (!env.LICENSE_PRIVATE_SEED_BASE64 || !env.LICENSE_PUBLIC_KEY_BASE64) {
    throw new Error('License signing is not configured.');
  }
}

export function assertFulfillmentConfigured(env) {
  assertSigningConfigured(env);
  if (!env.DB) throw new Error('License order storage is not configured.');
  const mode = env.LICENSE_MODE ?? env.STRIPE_MODE ?? env.PAYSTACK_MODE;
  if (!(mode === 'test' || mode === 'live')) {
    throw new Error('License mode is not configured.');
  }
  if ((mode === 'live') !== (env.LICENSE_PUBLIC_KEY_BASE64 === productionPublicKeyBase64)) {
    throw new Error('License signing key does not match the configured mode.');
  }
}

function validEmail(email) {
  return typeof email === 'string' && email.length <= 254 &&
    /^[^\s@,;]+@[^\s@,;]+\.[^\s@,;]+$/.test(email);
}

export async function fulfillPaidOrder({
  store,
  mailer,
  env,
  order,
  now = Date.now,
}) {
  assertFulfillmentConfigured(env);
  if (!order || typeof order.orderId !== 'string' || !order.orderId.trim()) {
    throw new Error('Paid order is missing an order ID.');
  }
  if (!validEmail(order.email)) throw new Error('Paid order has an invalid email.');
  if (!Object.hasOwn(licenseTiers, order.tier)) {
    throw new Error('Paid order has an unknown license tier.');
  }
  if (order.tier === 'multi_campus') {
    if (!Number.isSafeInteger(order.extraCampuses) ||
        order.extraCampuses < 1 || order.extraCampuses > maxExtraCampuses) {
      throw new Error('Multi-campus order is missing a valid additional campus count.');
    }
  } else if (order.extraCampuses != null) {
    throw new Error('Only multi-campus orders include additional campuses.');
  }

  const orderId = order.orderId.trim();
  let record = await store.get(orderId);
  if (!record) {
    let licensee = typeof order.licensee === 'string' ? order.licensee.trim() : '';
    if (!licensee && typeof store.findLicensee === 'function') {
      licensee = (await store.findLicensee(order.email.trim(), order.tier)) ?? '';
    }
    if (!licensee || licensee.length > 120) {
      throw new Error('Paid order is missing a valid licensee.');
    }

    const payload = licensePayload({
      licenseId: await licenseIdForOrder(orderId),
      licensee,
      email: order.email.trim(),
      tier: order.tier,
      issuedAt: new Date(now()),
      extraCampuses: order.extraCampuses ?? null,
    });
    const licenseKey = await signLicense(payload, {
      seedBase64: env.LICENSE_PRIVATE_SEED_BASE64,
      publicKeyBase64: env.LICENSE_PUBLIC_KEY_BASE64,
    });

    await store.insertIfAbsent({
      sessionId: orderId,
      licenseId: payload.id,
      licensee: payload.licensee,
      email: payload.email,
      tier: payload.tier,
      issuedAt: payload.issuedAt,
      licenseKey,
    });
    record = await store.get(orderId);
    if (!record) throw new Error('Could not record the issued license.');
  }

  if (record.revokedAt != null) return 'revoked';
  if (record.emailSentAt != null) return 'already-delivered';
  const lease = crypto.randomUUID();
  const claimedAt = now();
  if (!(await store.claimEmail(orderId, lease, claimedAt, claimedAt + 120_000))) {
    if ((await store.get(orderId))?.emailSentAt != null) return 'already-delivered';
    throw new Error('Delivery is in progress. Retry this webhook.');
  }
  try {
    await mailer.send(record);
    await store.markEmailSent(orderId, lease, now());
    return 'delivered';
  } catch (error) {
    await store.releaseEmail(orderId, lease);
    throw error;
  }
}

export async function revokeOrder({
  store,
  orderId,
  licenseId,
  reason = 'revoked',
  ref = null,
  now = Date.now,
}) {
  const cleanOrderId = typeof orderId === 'string' ? orderId.trim() : '';
  const cleanLicenseId = typeof licenseId === 'string' ? licenseId.trim() : '';
  if (!cleanOrderId && !cleanLicenseId) {
    throw new Error('Either orderId or licenseId is required to revoke a license.');
  }
  const cleanReason = typeof reason === 'string' && reason.trim()
    ? reason.trim().slice(0, 120)
    : 'revoked';
  const cleanRef = typeof ref === 'string' && ref.trim()
    ? ref.trim().slice(0, 120)
    : null;

  const details = { revokedAt: now(), reason: cleanReason, ref: cleanRef };
  const result = cleanOrderId
    ? await store.revokeBySessionId(cleanOrderId, details)
    : await store.revokeByLicenseId(cleanLicenseId, details);

  if (!result || result.outcome === 'not-found' || !result.record) {
    return { outcome: 'not-found', licenseId: null, licenseIdHash: null };
  }
  return {
    outcome: result.outcome,
    licenseId: result.record.licenseId,
    licenseIdHash: await hashLicenseId(result.record.licenseId),
  };
}
