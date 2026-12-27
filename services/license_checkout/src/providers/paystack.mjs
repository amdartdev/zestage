import { offers, formatMoney, productMarker } from '../offers.mjs';
import { maxExtraCampuses } from '../license.mjs';

const apiBase = 'https://api.paystack.co';
const signatureToleranceSeconds = 300;
const webhookEvents = new Set(['charge.success', 'refund.processed']);

export const webhookPath = '/paystack/webhook';
export const callbackPath = '/paystack/callback';

function secretKey(env) {
  return env.PAYSTACK_SECRET_KEY ?? '';
}

function modeFor(env) {
  const key = secretKey(env);
  if (key.startsWith('sk_live_') || key.startsWith('rk_live_')) return 'live';
  if (key.startsWith('sk_test_') || key.startsWith('rk_test_')) return 'test';
  return null;
}

export function offerConfig(tier) {
  const offer = offers[tier];
  const price = offer?.prices?.paystack;
  if (!offer || !price) return null;
  return { ...offer, currency: price.currency, amount: price.amount };
}

export function isConfigured(env) {
  const mode = modeFor(env);
  if (!(mode === 'test' || mode === 'live')) return false;
  if (env.PAYSTACK_MODE && env.PAYSTACK_MODE !== mode) return false;
  if (!/^whsec_[A-Za-z0-9_-]+$/.test(env.PAYSTACK_WEBHOOK_SECRET ?? '')) return false;
  if (mode === 'test' && !env.TEST_RECIPIENT_EMAIL?.includes('@')) return false;
  return Object.keys(offers).every((tier) => offerConfig(tier) !== null);
}

export function assertConfigured(env) {
  if (!isConfigured(env)) throw new Error('Paystack checkout is not configured.');
}

export function availableTiers() {
  return Object.keys(offers).filter((tier) => offers[tier].prices?.paystack);
}

export function amountFor(tier, extraCampuses = 0) {
  const config = offerConfig(tier);
  if (!config) throw new Error('Unknown Paystack license offer.');
  if (config.extraCampus) {
    if (!Number.isSafeInteger(extraCampuses) ||
        extraCampuses < 1 || extraCampuses > maxExtraCampuses) {
      throw new Error('Additional campus count is invalid.');
    }
    return config.amount + extraCampuses * config.extraCampus.amount;
  }
  if (extraCampuses !== 0 && extraCampuses != null) {
    throw new Error('Additional campus count is not supported for this license.');
  }
  return config.amount;
}

export function priceLabel(tier) {
  const config = offerConfig(tier);
  if (!config) return null;
  const base = formatMoney(config.currency, config.amount);
  if (!config.extraCampus) return base;
  return `${base} + ${formatMoney(config.extraCampus.currency, config.extraCampus.amount)} per additional campus`;
}

export function pricePieces(tier) {
  const config = offerConfig(tier);
  if (!config) return null;
  const base = formatMoney(config.currency, config.amount);
  if (!config.extraCampus) return { base, note: null };
  return {
    base,
    note: `+ ${formatMoney(config.extraCampus.currency, config.extraCampus.amount)} per additional campus`,
  };
}

function sameToken(left, right) {
  if (typeof left !== 'string' || typeof right !== 'string' || left.length !== right.length) {
    return false;
  }
  let mismatch = 0;
  for (let i = 0; i < left.length; i++) mismatch |= left.charCodeAt(i) ^ right.charCodeAt(i);
  return mismatch === 0;
}

async function hmacSha512Hex(secret, message) {
  const encoder = new TextEncoder();
  const key = await crypto.subtle.importKey(
    'raw', encoder.encode(secret), { name: 'HMAC', hash: 'SHA-512' }, false, ['sign'],
  );
  const bytes = new Uint8Array(await crypto.subtle.sign('HMAC', key, encoder.encode(message)));
  return Array.from(bytes, (byte) => byte.toString(16).padStart(2, '0')).join('');
}

function parseSignatureHeader(header) {
  if (typeof header !== 'string') return null;
  let timestamp = null;
  const signatures = [];
  for (const part of header.split(',')) {
    const index = part.indexOf('=');
    if (index === -1) continue;
    const name = part.slice(0, index).trim();
    const value = part.slice(index + 1).trim();
    if (name === 't') {
      if (timestamp !== null || !/^[0-9]+$/.test(value)) return null;
      timestamp = Number(value);
    } else if (name === 'v1') {
      const separator = value.indexOf(':');
      if (separator !== -1) signatures.push(value.slice(separator + 1));
    }
  }
  if (timestamp === null || signatures.length === 0) return null;
  return { timestamp, signatures };
}

async function verifySignature(request, env, rawBody) {
  const modern = request.headers.get('Paystack-Signature');
  if (modern) {
    const secret = env.PAYSTACK_WEBHOOK_SECRET;
    if (!secret) return false;
    const parsed = parseSignatureHeader(modern);
    if (!parsed) return false;
    const now = Math.floor(Date.now() / 1000);
    if (Math.abs(now - parsed.timestamp) > signatureToleranceSeconds) return false;
    const expected = await hmacSha512Hex(secret, `${parsed.timestamp}.${rawBody}`);
    return parsed.signatures.some((signature) =>
      /^[0-9a-f]{128}$/.test(signature) && sameToken(expected, signature));
  }

  const legacy = request.headers.get('x-paystack-signature');
  if (legacy) {
    const expected = await hmacSha512Hex(secretKey(env), rawBody);
    return /^[0-9a-f]{128}$/.test(legacy) && sameToken(expected, legacy);
  }
  return false;
}

function metadataObject(metadata) {
  if (metadata && typeof metadata === 'object') return metadata;
  if (typeof metadata === 'string') {
    try {
      const parsed = JSON.parse(metadata);
      return parsed && typeof parsed === 'object' ? parsed : {};
    } catch {
      return {};
    }
  }
  return {};
}

async function verifyTransaction(env, reference) {
  const response = await fetch(
    `${apiBase}/transaction/verify/${encodeURIComponent(reference)}`,
    {
      headers: { Authorization: `Bearer ${secretKey(env)}` },
      signal: AbortSignal.timeout(15_000),
    },
  );
  if (!response.ok) throw new Error('Paystack transaction verification failed.');
  const body = await response.json();
  if (body?.status !== true || !body.data) {
    throw new Error('Paystack transaction verification was rejected.');
  }
  return body.data;
}

export async function resolvePaidOrder({ env, reference }) {
  if (typeof reference !== 'string' || !reference.trim()) {
    throw new Error('Paystack transaction reference is missing.');
  }
  const transaction = await verifyTransaction(env, reference.trim());
  if (transaction.status !== 'success' ||
      transaction.reference !== reference.trim()) {
    return { ignored: 'pending' };
  }

  const mode = modeFor(env);
  if (transaction.domain && transaction.domain !== mode) {
    return { ignored: 'ignored' };
  }

  const metadata = metadataObject(transaction.metadata);
  if (metadata.product !== productMarker) return { ignored: 'ignored' };

  const tier = metadata.tier;
  const config = offerConfig(tier);
  if (!config) throw new Error('Paystack transaction does not match a license offer.');

  const extraCampuses = config.extraCampus
    ? Number(metadata.extraCampuses)
    : 0;
  let expectedAmount;
  try {
    expectedAmount = amountFor(tier, extraCampuses);
  } catch {
    throw new Error('Paystack transaction does not match its license offer.');
  }
  if (!Number.isSafeInteger(transaction.amount) ||
      transaction.amount !== expectedAmount ||
      transaction.currency !== config.currency) {
    throw new Error('Paystack transaction does not match its license offer.');
  }

  const email = transaction.customer?.email?.trim();
  if (!email || email.length > 254 ||
      !/^[^\s@,;]+@[^\s@,;]+\.[^\s@,;]+$/.test(email)) {
    throw new Error('Paystack transaction is missing a valid email.');
  }
  if (mode === 'test' && email.toLowerCase() !== env.TEST_RECIPIENT_EMAIL?.toLowerCase()) {
    throw new Error('Test checkout email is not authorized.');
  }

  const licensee = typeof metadata.licensee === 'string' ? metadata.licensee.trim() : '';
  if (!licensee || licensee.length > 120) {
    throw new Error('Paystack transaction is missing a valid licensee.');
  }

  return {
    order: {
      orderId: transaction.reference,
      licensee,
      email,
      tier: config.tier,
      extraCampuses: config.extraCampus ? extraCampuses : null,
    },
  };
}

export async function createCheckout({
  tier,
  email,
  licensee,
  extraCampuses = 0,
  env,
  baseUrl,
}) {
  const config = offerConfig(tier);
  if (!config) throw new Error('Unknown Paystack license offer.');
  const amount = amountFor(tier, extraCampuses);
  const metadata = {
    product: productMarker,
    tier: config.tier,
    licensee,
  };
  if (config.extraCampus) metadata.extraCampuses = extraCampuses;

  const response = await fetch(`${apiBase}/transaction/initialize`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${secretKey(env)}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      email,
      amount,
      currency: config.currency,
      callback_url: `${baseUrl}${callbackPath}`,
      metadata,
    }),
    signal: AbortSignal.timeout(15_000),
  });
  if (!response.ok) throw new Error('Paystack checkout initialization failed.');
  const body = await response.json();
  const url = body?.data?.authorization_url;
  if (body?.status !== true || typeof url !== 'string' ||
      new URL(url).protocol !== 'https:') {
    throw new Error('Paystack checkout did not return a secure URL.');
  }
  return url;
}

export function createProvider() {
  return {
    name: 'paystack',
    webhookPath,
    callbackPath,
    collectsCustomerDetails: true,
    // The checkout form posts same-origin, then redirects to Paystack. Browsers
    // enforce form-action on that redirect target too.
    formActionOrigins: ['https://checkout.paystack.com'],
    checkoutNote: 'One-time payment. Your license is perpetual and never expires.',
    isConfigured: (env) => isConfigured(env),
    assertConfigured: (env) => assertConfigured(env),
    testMode: (env) => modeFor(env) === 'test',
    availableTiers: () => availableTiers(),
    priceLabel: (tier) => priceLabel(tier),
    pricePieces: (tier) => pricePieces(tier),
    createCheckout: (options) => createCheckout(options),

    async parseWebhook(request, env) {
      const rawBody = await request.text();
      if (rawBody.length > 1_000_000) {
        return { ok: false, status: 413, message: 'Webhook payload too large.' };
      }
      if (!(await verifySignature(request, env, rawBody))) {
        return { ok: false, status: 401, message: 'Invalid Paystack signature.' };
      }

      let event;
      try {
        event = JSON.parse(rawBody);
      } catch {
        return { ok: false, status: 400, message: 'Invalid webhook payload.' };
      }
      if (!webhookEvents.has(event?.event)) return { ok: true, ignore: 'ignored' };

      if (event.event === 'refund.processed') {
        if (event.data?.status !== 'processed') return { ok: true, ignore: 'pending' };
        const mode = modeFor(env);
        if (event.data?.domain && event.data.domain !== mode) {
          return { ok: true, ignore: 'ignored' };
        }
        const transactionReference =
          (typeof event.data?.transaction_reference === 'string' &&
            event.data.transaction_reference.trim()) ||
          (typeof event.data?.transaction?.reference === 'string' &&
            event.data.transaction.reference.trim()) ||
          '';
        if (!transactionReference) {
          return { ok: false, status: 400, message: 'Refund webhook is missing transaction reference.' };
        }
        const refundRef =
          (typeof event.data?.reference === 'string' && event.data.reference.trim()) ||
          (event.data?.id != null ? String(event.data.id) : '');
        return {
          ok: true,
          action: 'revoke',
          eventId: refundRef || transactionReference,
          revocation: {
            orderId: transactionReference,
            reason: 'refunded',
            ref: refundRef || null,
          },
        };
      }

      if (event.data?.status !== 'success') return { ok: true, ignore: 'pending' };

      const reference = event.data?.reference;
      const resolved = await resolvePaidOrder({ env, reference });
      if (resolved.ignored) return { ok: true, ignore: resolved.ignored };
      return { ok: true, eventId: reference, order: resolved.order };
    },
  };
}
