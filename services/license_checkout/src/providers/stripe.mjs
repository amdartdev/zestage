import { offers, formatMoney, productMarker } from '../offers.mjs';

const webhookEvents = new Set([
  'checkout.session.completed',
  'checkout.session.async_payment_succeeded',
]);

export const webhookPath = '/stripe/webhook';

const stripeOfferConfig = Object.freeze({
  church: Object.freeze({
    priceEnv: 'STRIPE_CHURCH_PRICE_ID',
    linkEnv: 'STRIPE_CHURCH_PAYMENT_LINK_ID',
  }),
  supporter: Object.freeze({
    priceEnv: 'STRIPE_SUPPORTER_PRICE_ID',
    linkEnv: 'STRIPE_SUPPORTER_PAYMENT_LINK_ID',
  }),
});

function configFor(tier) {
  const offer = offers[tier];
  const config = stripeOfferConfig[tier];
  const price = offer?.prices?.stripe;
  if (!offer || !config || !price) return null;
  return { ...offer, ...config, currency: price.currency, amount: price.amount };
}

export function isConfigured(env) {
  const mode = env.STRIPE_MODE;
  if (!(mode === 'test' || mode === 'live') ||
      !new RegExp(`^(?:sk|rk)_${mode}_`).test(env.STRIPE_SECRET_KEY ?? '') ||
      !env.STRIPE_WEBHOOK_SECRET?.startsWith('whsec_')) {
    return false;
  }
  if (mode === 'test' && !env.TEST_RECIPIENT_EMAIL?.includes('@')) return false;
  return Object.values(offers)
    .filter((offer) => offer.prices?.stripe)
    .every((offer) => {
      const config = stripeOfferConfig[offer.tier];
      return env[config.priceEnv]?.startsWith('price_') &&
        env[config.linkEnv]?.startsWith('plink_');
    });
}

export function assertConfigured(env) {
  if (!isConfigured(env)) throw new Error('Stripe checkout is not configured.');
}

export function availableTiers() {
  return Object.keys(offers).filter((tier) => offers[tier].prices?.stripe);
}

export function priceLabel(tier) {
  const config = configFor(tier);
  if (!config) return null;
  return formatMoney(config.currency, config.amount);
}

export function paymentLinkParameters(offer) {
  return {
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
        custom_message: 'Your Zestage license will be emailed after payment is confirmed. Open Settings > License & About in Zestage to activate it.',
      },
    },
  };
}

function configuredOffer(session, env) {
  if (session.metadata?.product !== productMarker) return null;
  const offer = configFor(session.metadata?.tier);
  if (!offer || !Object.hasOwn(offers, session.metadata.tier)) {
    throw new Error('Unrecognized license offer.');
  }
  const items = session.line_items;
  const item = items?.data?.[0];
  if (
    session.mode !== 'payment' ||
    session.status !== 'complete' ||
    session.livemode !== (env.STRIPE_MODE === 'live') ||
    session.payment_link !== env[offer.linkEnv] ||
    items?.has_more || items?.data?.length !== 1 ||
    item?.quantity !== 1 ||
    item?.price?.id !== env[offer.priceEnv] ||
    item?.price?.type !== 'one_time' ||
    item?.price?.currency !== offer.currency ||
    item?.price?.unit_amount !== offer.amount ||
    session.currency !== offer.currency ||
    session.amount_subtotal !== offer.amount ||
    !Number.isSafeInteger(session.amount_total) || session.amount_total < offer.amount ||
    session.total_details?.amount_discount > 0
  ) {
    throw new Error('Checkout Session does not match its license offer.');
  }
  return offer;
}

export async function resolvePaidOrder({ stripe, env, sessionId }) {
  const session = await stripe.checkout.sessions.retrieve(sessionId, {
    expand: ['line_items'],
  });
  if (session.id !== sessionId) throw new Error('Unexpected Checkout Session.');
  if (session.metadata?.product !== productMarker) return { ignored: 'ignored' };
  if (session.payment_status !== 'paid') return { ignored: 'pending' };

  const offer = configuredOffer(session, env);
  const nameField = session.custom_fields?.find((field) => field.key === 'licensee');
  const licensee = nameField?.text?.value?.trim();
  const email = session.customer_details?.email?.trim();
  if (!licensee || licensee.length > 120 || !email || email.length > 254 ||
      !/^[^\s@,;]+@[^\s@,;]+\.[^\s@,;]+$/.test(email)) {
    throw new Error('Paid checkout is missing valid license delivery details.');
  }
  if (env.STRIPE_MODE === 'test' &&
      email.toLowerCase() !== env.TEST_RECIPIENT_EMAIL?.toLowerCase()) {
    throw new Error('Test checkout email is not authorized.');
  }

  return {
    order: {
      orderId: session.id,
      licensee,
      email,
      tier: offer.tier,
    },
  };
}

export function createProvider({ stripe, StripeSdk }) {
  return {
    name: 'stripe',
    webhookPath,
    isConfigured: (env) => isConfigured(env),
    assertConfigured: (env) => assertConfigured(env),
    testMode: (env) => env.STRIPE_MODE === 'test',
    availableTiers: () => availableTiers(),
    priceLabel: (tier) => priceLabel(tier),
    async getBuyUrl(tier, env) {
      const offer = configFor(tier);
      if (!offer) return null;
      const link = await stripe.paymentLinks.retrieve(env[offer.linkEnv], {
        expand: ['line_items'],
      });
      const item = link.line_items?.data?.[0];
      const nameField = link.custom_fields?.find((field) => field.key === 'licensee');
      if (!link.active || link.livemode !== (env.STRIPE_MODE === 'live') ||
          link.metadata?.product !== productMarker ||
          link.metadata?.tier !== offer.tier ||
          link.line_items?.has_more || link.line_items?.data?.length !== 1 ||
          item?.price?.id !== env[offer.priceEnv] ||
          item?.price?.type !== 'one_time' ||
          item?.price?.currency !== offer.currency ||
          item?.price?.unit_amount !== offer.amount ||
          item?.quantity !== 1 || link.allow_promotion_codes ||
          nameField?.type !== 'text' || nameField.optional !== false ||
          !link.url?.startsWith('https://buy.stripe.com/')) {
        throw new Error('The Stripe payment link is not configured for this license.');
      }
      return link.url;
    },

    async parseWebhook(request, env) {
      const signature = request.headers.get('Stripe-Signature');
      if (!signature) return { ok: false, status: 400, message: 'Missing Stripe signature.' };

      let event;
      try {
        const body = await request.text();
        if (body.length > 1_000_000) return { ok: false, status: 413, message: 'Webhook payload too large.' };
        event = await stripe.webhooks.constructEventAsync(
          body, signature, env.STRIPE_WEBHOOK_SECRET, 300,
          StripeSdk.createSubtleCryptoProvider(),
        );
      } catch {
        return { ok: false, status: 400, message: 'Invalid Stripe signature or payload.' };
      }

      if (event.livemode !== (env.STRIPE_MODE === 'live')) {
        return { ok: false, status: 400, message: 'Incorrect Stripe payment mode.' };
      }
      if (!webhookEvents.has(event.type)) return { ok: true, ignore: 'ignored' };

      const sessionId = event.data?.object?.id;
      if (typeof sessionId !== 'string' || !sessionId.startsWith('cs_')) {
        return { ok: false, status: 400, message: 'Invalid Checkout Session.' };
      }

      const resolved = await resolvePaidOrder({ stripe, env, sessionId });
      if (resolved.ignored) return { ok: true, ignore: resolved.ignored };
      return { ok: true, eventId: event.id, order: resolved.order };
    },
  };
}
