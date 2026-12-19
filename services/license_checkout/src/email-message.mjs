import { licenseTiers } from './license.mjs';

function licenseDetails(licenseKey) {
  const match = /^ZESTAGE-LIC1\.([A-Za-z0-9_-]+)\./.exec(licenseKey ?? '');
  if (!match) return {};
  try {
    const unpadded = match[1].replaceAll('-', '+').replaceAll('_', '/');
    const padding = '='.repeat((4 - (unpadded.length % 4)) % 4);
    const bytes = Uint8Array.from(atob(unpadded + padding), (character) =>
      character.charCodeAt(0),
    );
    const payload = JSON.parse(new TextDecoder().decode(bytes));
    return payload && typeof payload === 'object' ? payload : {};
  } catch {
    return {};
  }
}

export function licenseEmail(order) {
  const details = licenseDetails(order.licenseKey);
  const lines = [
    `Hello ${order.licensee},`,
    '',
    'Thank you for supporting Zestage. Your payment has been confirmed.',
    `License: ${licenseTiers[order.tier]}`,
    `License ID: ${order.licenseId}`,
  ];
  if (Number.isSafeInteger(details.extraCampuses) && details.extraCampuses > 0) {
    lines.push(
      `Campuses covered: ${details.extraCampuses + 1} ` +
      `(1 base + ${details.extraCampuses} additional).`,
    );
  }
  lines.push(
    '',
    'Open Zestage > Settings > License & About. Choose Load .zlic File and select the attached file, or paste the full key below and click Activate License.',
    '',
    order.licenseKey,
    '',
    'This is a one-time purchase. Your license is perpetual and never expires.',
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
