import { licensePayload, signLicense } from './license.mjs';
import { offers, productMarker } from './offers.mjs';

function configuredOffer(session, env) {
  if (session.metadata?.product !== productMarker) return null;
  const offer = offers[session.metadata?.tier];
  if (!offer || !Object.hasOwn(offers, session.metadata.tier)) {
    throw new Error('Unrecognized license offer.');
  }
  const items = session.line_items;
  const item = items?.data?.[0];
  if (
    session.mode !== 'payment' ||
    session.status !== 'complete' ||
    session.livemode !== (env.STRIPE_MODE === 'live') ||
    session.payment_link !== env[offer.linkVariable] ||
    items?.has_more || items?.data?.length !== 1 ||
    item?.quantity !== 1 ||
    item?.price?.id !== env[offer.priceVariable] ||
    item?.price?.type !== 'one_time' ||
    item?.price?.currency !== offer.currency ||
    item?.price?.unit_amount !== offer.amount ||
    session.currency !== offer.currency ||
    session.amount_subtotal !== offer.amount ||
    !Number.isSafeInteger(session.amount_total) || session.amount_total < offer.amount ||
    session.total_details?.amount_discount > 0
  ) {
    throw new Error('Checkout Session does not match its license offer.');
  }
  return offer;
}

async function licenseIdForSession(sessionId) {
  const digest = new Uint8Array(
    await crypto.subtle.digest('SHA-256', new TextEncoder().encode(sessionId)),
  );
  const hex = Array.from(digest.subarray(0, 12), (byte) =>
    byte.toString(16).padStart(2, '0'),
  ).join('').toUpperCase();
  return `ZST-${hex}`;
}

export async function fulfillSession({ stripe, store, mailer, env, sessionId, now = Date.now }) {
  let order = await store.get(sessionId);
  if (!order) {
    const session = await stripe.checkout.sessions.retrieve(sessionId, {
      expand: ['line_items'],
    });
    if (session.id !== sessionId) throw new Error('Unexpected Checkout Session.');
    if (session.metadata?.product !== productMarker) return 'ignored';
    if (session.payment_status !== 'paid') return 'pending';

    const offer = configuredOffer(session, env);
    const nameField = session.custom_fields?.find((field) => field.key === 'licensee');
    const licensee = nameField?.text?.value?.trim();
    const email = session.customer_details?.email?.trim();
    if (!licensee || licensee.length > 120 || !email || email.length > 254 ||
        !/^[^\s@,;]+@[^\s@,;]+\.[^\s@,;]+$/.test(email)) {
      throw new Error('Paid checkout is missing valid license delivery details.');
    }
    if (env.STRIPE_MODE === 'test' &&
        email.toLowerCase() !== env.TEST_RECIPIENT_EMAIL?.toLowerCase()) {
      throw new Error('Test checkout email is not authorized.');
    }
    const payload = licensePayload({
      licenseId: await licenseIdForSession(sessionId),
      licensee,
      email,
      tier: offer.tier,
      issuedAt: new Date(now()),
    });
    const licenseKey = await signLicense(payload, {
      seedBase64: env.LICENSE_PRIVATE_SEED_BASE64,
      publicKeyBase64: env.LICENSE_PUBLIC_KEY_BASE64,
    });

    await store.insertIfAbsent({
      sessionId,
      licenseId: payload.id,
      licensee: payload.licensee,
      email: payload.email,
      tier: payload.tier,
      issuedAt: payload.issuedAt,
      licenseKey,
    });
    order = await store.get(sessionId);
    if (!order) throw new Error('Could not record the issued license.');
  }

  if (order.emailSentAt != null) return 'already-delivered';
  const lease = crypto.randomUUID();
  const claimedAt = now();
  if (!(await store.claimEmail(sessionId, lease, claimedAt, claimedAt + 120_000))) {
    if ((await store.get(sessionId))?.emailSentAt != null) return 'already-delivered';
    throw new Error('Delivery is in progress. Retry this webhook.');
  }
  try {
    await mailer.send(order);
    await store.markEmailSent(sessionId, lease, now());
    return 'delivered';
  } catch (error) {
    await store.releaseEmail(sessionId, lease);
    throw error;
  }
}
