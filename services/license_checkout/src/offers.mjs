import { licenseTiers } from './license.mjs';

export const productMarker = 'zestage_license_v1';

export const offers = Object.freeze({
  church: Object.freeze({
    tier: 'church',
    label: licenseTiers.church,
    currency: 'usd',
    amount: 3900,
  }),
  supporter: Object.freeze({
    tier: 'supporter',
    label: licenseTiers.supporter,
    currency: 'usd',
    amount: 1500,
  }),
});
