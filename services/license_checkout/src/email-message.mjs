import { licenseTiers } from './license.mjs';

function licenseExpiry(licenseKey) {
  const match = /^ZESTAGE-LIC1\.([A-Za-z0-9_-]+)\./.exec(licenseKey ?? '');
  if (!match) return null;
  try {
    const unpadded = match[1].replaceAll('-', '+').replaceAll('_', '/');
    const padding = '='.repeat((4 - (unpadded.length % 4)) % 4);
    const bytes = Uint8Array.from(atob(unpadded + padding), (character) =>
      character.charCodeAt(0),
    );
    const payload = JSON.parse(new TextDecoder().decode(bytes));
    if (typeof payload.expiresAt !== 'string') return null;
    const expiry = new Date(payload.expiresAt);
    return Number.isNaN(expiry.getTime()) ? null : expiry.toISOString().slice(0, 10);
  } catch {
    return null;
  }
}

export function licenseEmail(order) {
  const expiresOn = licenseExpiry(order.licenseKey);
  const lines = [
    `Hello ${order.licensee},`,
    '',
    'Thank you for supporting Zestage. Your payment has been confirmed.',
    `License: ${licenseTiers[order.tier]}`,
    `License ID: ${order.licenseId}`,
  ];
  if (expiresOn) {
    lines.push(
      `Active through: ${expiresOn}. Each successful subscription renewal emails an updated license key.`,
    );
  }
  lines.push(
    '',
    'Open Zestage > Settings > License & About. Choose Load .zlic File and select the attached file, or paste the full key below and click Activate License.',
    '',
    order.licenseKey,
    '',
    'You can activate offline. Keep the license file for future reinstallations.',
    'Thank you for helping us continue developing Zestage.',
  );
  return {
    to: order.email,
    subject: 'Your Zestage license',
    text: lines.join('\n'),
    attachment: {
      filename: `${order.licenseId}.zlic`,
      content: `${order.licenseKey}\n`,
    },
  };
}
