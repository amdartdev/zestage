import { licenseTiers } from './license.mjs';

export const productMarker = 'zestage_license_v1';

export const offers = Object.freeze({
  church: Object.freeze({
    tier: 'church',
    label: licenseTiers.church,
    currency: 'usd',
    amount: 3900,
    priceVariable: 'STRIPE_CHURCH_PRICE_ID',
    linkVariable: 'STRIPE_CHURCH_PAYMENT_LINK_ID',
  }),
  supporter: Object.freeze({
    tier: 'supporter',
    label: licenseTiers.supporter,
    currency: 'usd',
    amount: 1500,
    priceVariable: 'STRIPE_SUPPORTER_PRICE_ID',
    linkVariable: 'STRIPE_SUPPORTER_PAYMENT_LINK_ID',
  }),
});

export function paymentLinkParameters(offer, priceId) {
  return {
    line_items: [{ price: priceId, quantity: 1 }],
    allow_promotion_codes: false,
    metadata: { product: productMarker, tier: offer.tier },
    custom_fields: [{
      key: 'licensee',
      label: { type: 'custom', custom: 'Name or church on license' },
      type: 'text',
      text: { minimum_length: 1, maximum_length: 120 },
      optional: false,
    }],
    after_completion: {
      type: 'hosted_confirmation',
      hosted_confirmation: {
        custom_message: 'Your Zestage license will be emailed after payment is confirmed. Open Settings → License & About in Zestage to activate it.',
      },
    },
  };
}
