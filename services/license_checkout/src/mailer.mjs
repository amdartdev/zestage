import { licenseEmail } from './email-message.mjs';

function toBase64Url(bytes) {
  return btoa(String.fromCharCode(...bytes))
    .replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '');
}

async function signedRelayRequest(message, secret, timestamp) {
  const encoder = new TextEncoder();
  const payload = toBase64Url(encoder.encode(JSON.stringify(message)));
  const key = await crypto.subtle.importKey(
    'raw', encoder.encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign'],
  );
  const bytes = new Uint8Array(await crypto.subtle.sign(
    'HMAC', key, encoder.encode(`${timestamp}.${payload}`),
  ));
  const signature = Array.from(bytes, (byte) => byte.toString(16).padStart(2, '0')).join('');
  return { timestamp, payload, signature };
}

export function createMailer(env, fetcher = fetch) {
  if (!/^https:\/\/script\.google\.com\/macros\/s\/[A-Za-z0-9_-]+\/exec$/.test(env.MAIL_RELAY_URL ?? '') ||
      typeof env.MAIL_RELAY_SECRET !== 'string' || env.MAIL_RELAY_SECRET.length < 32) {
    throw new Error('License email relay is not configured.');
  }
  return {
    async send(order) {
      const message = { id: order.licenseId, ...licenseEmail(order) };
      const body = await signedRelayRequest(
        message, env.MAIL_RELAY_SECRET, Math.floor(Date.now() / 1000),
      );
      const response = await fetcher(env.MAIL_RELAY_URL, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(body),
        signal: AbortSignal.timeout(30_000),
      });
      if (!response.ok || (await response.json()).ok !== true) {
        throw new Error('License email relay did not accept delivery.');
      }
    },
  };
}
