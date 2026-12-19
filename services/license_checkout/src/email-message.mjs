import { licenseTiers } from './license.mjs';

export function licenseEmail(order) {
  return {
    to: order.email,
    subject: 'Your Zestage license',
    text: [
      `Hello ${order.licensee},`,
      '',
      'Thank you for supporting Zestage. Your payment has been confirmed.',
      `License: ${licenseTiers[order.tier]}`,
      `License ID: ${order.licenseId}`,
      '',
      'Open Zestage → Settings → License & About. Choose Load .zlic File and select the attached file, or paste the full key below and click Activate License.',
      '',
      order.licenseKey,
      '',
      'You can activate offline. Keep the license file for future reinstallations.',
      'Thank you for helping us continue developing Zestage.',
    ].join('\n'),
    attachment: {
      filename: `${order.licenseId}.zlic`,
      content: `${order.licenseKey}\n`,
    },
  };
}
