import Stripe from 'stripe';
import { offers, productMarker } from '../src/offers.mjs';
import { paymentLinkParameters } from '../src/providers/stripe.mjs';

const stripeConfig = {
  church: { priceEnv: 'STRIPE_CHURCH_PRICE_ID', linkEnv: 'STRIPE_CHURCH_PAYMENT_LINK_ID' },
  supporter: { priceEnv: 'STRIPE_SUPPORTER_PRICE_ID', linkEnv: 'STRIPE_SUPPORTER_PAYMENT_LINK_ID' },
};

const key = process.env.STRIPE_SECRET_KEY;
const mode = process.argv.includes('--live') ? 'live' : 'test';
if (!key || !new RegExp(`^(?:sk|rk)_${mode}_`).test(key)) {
  throw new Error(`Set STRIPE_SECRET_KEY to a ${mode} secret key in your environment.`);
}
if (mode === 'live' && !process.argv.includes('--confirm-live')) {
  throw new Error('Live provisioning requires --live --confirm-live.');
}

const stripe = new Stripe(key);
for (const offer of Object.values(offers)) {
  const config = stripeConfig[offer.tier];
  const offerPrice = offer.prices?.stripe;
  if (!config || !offerPrice) continue;
  const lookupKey = `zestage_${offer.tier}_${offerPrice.currency}_${offerPrice.amount}_v1`;
  const prices = await stripe.prices.list({ lookup_keys: [lookupKey], active: true });
  if (prices.data.length > 1) throw new Error('Multiple matching prices exist.');
  let price = prices.data[0];
  if (!price) {
    price = await stripe.prices.create({
      currency: offerPrice.currency,
      unit_amount: offerPrice.amount,
      lookup_key: lookupKey,
      product_data: {
        name: `Zestage - ${offer.label}`,
        metadata: { product: productMarker, tier: offer.tier },
      },
    }, { idempotencyKey: `zestage-price-${lookupKey}` });
  }
  if (price.type !== 'one_time' || price.currency !== offerPrice.currency ||
      price.unit_amount !== offerPrice.amount) {
    throw new Error('Existing Stripe price does not match the approved offer.');
  }

  let link;
  for await (const candidate of stripe.paymentLinks.list({ active: true, limit: 100 })) {
    if (candidate.metadata?.product === productMarker &&
        candidate.metadata?.tier === offer.tier) {
      if (link) throw new Error('Multiple active payment links exist for this offer.');
      link = candidate;
    }
  }
  if (link) {
    const items = await stripe.paymentLinks.listLineItems(link.id, { limit: 2 });
    if (items.data.length !== 1 || items.data[0].price?.id !== price.id ||
        items.data[0].quantity !== 1) {
      throw new Error('Existing payment link uses a different price.');
    }
    link = await stripe.paymentLinks.update(link.id, {
      metadata: { product: productMarker, tier: offer.tier },
      ...paymentLinkParameters(offer),
    });
  } else {
    link = await stripe.paymentLinks.create({
      line_items: [{ price: price.id, quantity: 1 }],
      ...paymentLinkParameters(offer),
    }, {
      idempotencyKey: `zestage-link-${lookupKey}`,
    });
  }
  console.log(`${config.priceEnv}=${price.id}`);
  console.log(`${config.linkEnv}=${link.id}`);
}
