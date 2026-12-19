import { licenseTiers } from './license.mjs';

export const productMarker = 'zestage_license_v1';

export function formatMoney(currency, amount) {
  const value = (amount / 100).toLocaleString('en-US', {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  });
  return `${currency.toUpperCase()} ${value}`;
}

export const offers = Object.freeze({
  church: Object.freeze({
    tier: 'church',
    label: licenseTiers.church,
    shortLabel: 'Church',
    description: 'For a church, ministry or presentation booth using Zestage regularly.',
    prices: Object.freeze({
      paystack: Object.freeze({ currency: 'NGN', amount: 390_000 }),
      stripe: Object.freeze({ currency: 'usd', amount: 3_900 }),
    }),
  }),
  multi_campus: Object.freeze({
    tier: 'multi_campus',
    label: licenseTiers.multi_campus,
    shortLabel: 'Multi-Campus',
    description: 'For ministries running Zestage across several campuses.',
    prices: Object.freeze({
      paystack: Object.freeze({ currency: 'NGN', amount: 390_000 }),
    }),
    extraCampus: Object.freeze({ currency: 'NGN', amount: 150_000 }),
  }),
  supporter: Object.freeze({
    tier: 'supporter',
    label: licenseTiers.supporter,
    shortLabel: 'Supporter',
    description: "For individuals who would like to support Zestage's development.",
    prices: Object.freeze({
      paystack: Object.freeze({ currency: 'NGN', amount: 150_000 }),
      stripe: Object.freeze({ currency: 'usd', amount: 1_500 }),
    }),
  }),
});
