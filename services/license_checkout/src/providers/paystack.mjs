import { offers, productMarker } from '../offers.mjs';

const apiBase = 'https://api.paystack.co';
const signatureToleranceSeconds = 300;
const planCacheTtlMs = 300_000;
const planIntervals = new Set([
  'hourly',
  'daily',
  'weekly',
  'monthly',
  'quarterly',
  'biannually',
  'annually',
]);
const webhookEvents = new Set(['charge.success']);
const planCache = new Map();

export const webhookPath = '/paystack/webhook';
export const callbackPath = '/paystack/callback';

/** Test helper: forget cached plan lookups. */
export function resetPlanCache() {
  planCache.clear();
}

function secretKey(env) {
  return env.PAYSTACK_SECRET_KEY ?? '';
}

function modeFor(env) {
  const key = secretKey(env);
  if (key.startsWith('sk_live_') || key.startsWith('rk_live_')) return 'live';
  if (key.startsWith('sk_test_') || key.startsWith('rk_test_')) return 'test';
  return null;
}

function planVariable(tier) {
  return `PAYSTACK_PLAN_${tier.toUpperCase()}`;
}

export function offerConfig(tier, env) {
  const offer = offers[tier];
  if (!offer) return null;
  const plan = env[planVariable(tier)];
  if (typeof plan !== 'string' || !/^PLN_[A-Za-z0-9]+$/.test(plan)) return null;
  return { ...offer, plan };
}

export function isConfigured(env) {
  const mode = modeFor(env);
  if (!(mode === 'test' || mode === 'live')) return false;
  if (env.PAYSTACK_MODE && env.PAYSTACK_MODE !== mode) return false;
  if (!/^whsec_[A-Za-z0-9_-]+$/.test(env.PAYSTACK_WEBHOOK_SECRET ?? '')) return false;
  if (mode === 'test' && !env.TEST_RECIPIENT_EMAIL?.includes('@')) return false;
  return Object.keys(offers).every((tier) => offerConfig(tier, env) !== null);
}

export function assertConfigured(env) {
  if (!isConfigured(env)) throw new Error('Paystack checkout is not configured.');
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

async function fetchPlan(env, planCode) {
  const cacheKey = `${modeFor(env)}:${planCode}`;
  const cached = planCache.get(cacheKey);
  if (cached && cached.expiresAt > Date.now()) return cached.plan;

  const response = await fetch(`${apiBase}/plan/${encodeURIComponent(planCode)}`, {
    headers: { Authorization: `Bearer ${secretKey(env)}` },
    signal: AbortSignal.timeout(15_000),
  });
  if (!response.ok) throw new Error('Paystack plan lookup failed.');
  const body = await response.json();
  const plan = body?.data;
  if (body?.status !== true || !plan || plan.plan_code !== planCode ||
      !Number.isSafeInteger(plan.amount) || plan.amount <= 0 ||
      typeof plan.currency !== 'string' || !/^[A-Z]{3}$/.test(plan.currency) ||
      !planIntervals.has(plan.interval) ||
      (plan.domain && plan.domain !== modeFor(env))) {
    throw new Error('Paystack plan is invalid.');
  }
  planCache.set(cacheKey, { plan, expiresAt: Date.now() + planCacheTtlMs });
  return plan;
}

export async function priceLabel(tier, env) {
  const config = offerConfig(tier, env);
  if (!config) return null;
  const plan = await fetchPlan(env, config.plan);
  return `${plan.currency} ${(plan.amount / 100).toFixed(2)}`;
}

function addMonths(date, months) {
  const result = new Date(date.getTime());
  const day = result.getUTCDate();
  result.setUTCDate(1);
  result.setUTCMonth(result.getUTCMonth() + months);
  const daysInMonth = new Date(Date.UTC(
    result.getUTCFullYear(), result.getUTCMonth() + 1, 0,
  )).getUTCDate();
  result.setUTCDate(Math.min(day, daysInMonth));
  return result;
}

function addInterval(date, interval) {
  const result = new Date(date.getTime());
  switch (interval) {
    case 'hourly': result.setUTCHours(result.getUTCHours() + 1); return result;
    case 'daily': result.setUTCDate(result.getUTCDate() + 1); return result;
    case 'weekly': result.setUTCDate(result.getUTCDate() + 7); return result;
    case 'monthly': return addMonths(result, 1);
    case 'quarterly': return addMonths(result, 3);
    case 'biannually': return addMonths(result, 6);
    case 'annually': result.setUTCFullYear(result.getUTCFullYear() + 1); return result;
    default: throw new Error('Unsupported Paystack plan interval.');
  }
}

function graceDaysFor(env) {
  const raw = env.PAYSTACK_GRACE_DAYS;
  const days = raw === undefined || raw === '' ? 5 : Number(raw);
  if (!Number.isSafeInteger(days) || days < 0 || days > 60) {
    throw new Error('Paystack grace period is not configured.');
  }
  return days;
}

function expiryFor(paidAt, interval, graceDays) {
  const expiry = addInterval(new Date(paidAt), interval);
  expiry.setUTCDate(expiry.getUTCDate() + graceDays);
  return expiry.toISOString();
}

function tierForPlan(planCode, env) {
  for (const tier of Object.keys(offers)) {
    const config = offerConfig(tier, env);
    if (config?.plan === planCode) return config;
  }
  return null;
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

  const planCode = typeof transaction.plan === 'string'
    ? transaction.plan
    : transaction.plan?.plan_code;
  if (typeof planCode !== 'string' || !planCode) return { ignored: 'ignored' };

  const config = tierForPlan(planCode, env);
  if (!config) throw new Error('Paystack plan is not configured for this license.');

  const plan = await fetchPlan(env, planCode);
  if (plan.plan_code !== config.plan || transaction.currency !== plan.currency) {
    throw new Error('Paystack transaction does not match its license plan.');
  }

  const email = transaction.customer?.email?.trim();
  if (!email || email.length > 254 ||
      !/^[^\s@,;]+@[^\s@,;]+\.[^\s@,;]+$/.test(email)) {
    throw new Error('Paystack transaction is missing a valid email.');
  }
  if (mode === 'test' && email.toLowerCase() !== env.TEST_RECIPIENT_EMAIL?.toLowerCase()) {
    throw new Error('Test checkout email is not authorized.');
  }

  const paidAt = transaction.paid_at ?? transaction.paidAt;
  if (typeof paidAt !== 'string' || Number.isNaN(new Date(paidAt).getTime())) {
    throw new Error('Paystack transaction has no payment date.');
  }

  const metadata = metadataObject(transaction.metadata);
  const licensee = typeof metadata.licensee === 'string' ? metadata.licensee.trim() : '';

  return {
    order: {
      orderId: transaction.reference,
      licensee: licensee || null,
      email,
      tier: config.tier,
      expiresAt: expiryFor(paidAt, plan.interval, graceDaysFor(env)),
    },
  };
}

export async function createCheckout({ tier, email, licensee, env, baseUrl }) {
  const config = offerConfig(tier, env);
  if (!config) throw new Error('Unknown Paystack license plan.');
  const plan = await fetchPlan(env, config.plan);
  const response = await fetch(`${apiBase}/transaction/initialize`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${secretKey(env)}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      email,
      amount: plan.amount,
      currency: plan.currency,
      plan: config.plan,
      callback_url: `${baseUrl}${callbackPath}`,
      metadata: {
        product: productMarker,
        tier: config.tier,
        licensee,
      },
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
    checkoutNote: 'This is a recurring subscription. You can cancel at any time from the Paystack receipt emailed to you.',
    isConfigured: (env) => isConfigured(env),
    assertConfigured: (env) => assertConfigured(env),
    testMode: (env) => modeFor(env) === 'test',
    priceLabel: (tier, env) => priceLabel(tier, env),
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
      if (event.data?.status !== 'success') return { ok: true, ignore: 'pending' };

      const reference = event.data?.reference;
      const resolved = await resolvePaidOrder({ env, reference });
      if (resolved.ignored) return { ok: true, ignore: resolved.ignored };
      return { ok: true, eventId: reference, order: resolved.order };
    },
  };
}
