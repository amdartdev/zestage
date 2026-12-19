import Stripe from 'stripe';
import { D1OrderStore } from './d1-store.mjs';
import { licensePayload, signLicense } from './license.mjs';
import { offers, productMarker } from './offers.mjs';
import { fulfillSession } from './orders.mjs';
import { createMailer } from './mailer.mjs';
import { productionPublicKeyBase64 } from './verification-key.mjs';

const fulfillmentEvents = new Set([
  'checkout.session.completed',
  'checkout.session.async_payment_succeeded',
]);

function reply(status, message) {
  return new Response(message, {
    status,
    headers: {
      'Content-Type': 'text/plain; charset=utf-8',
      'Cache-Control': 'no-store',
    },
  });
}

function assertConfiguration(env) {
  const mode = env.STRIPE_MODE;
  if (!(mode === 'test' || mode === 'live') ||
      !new RegExp(`^(?:sk|rk)_${mode}_`).test(env.STRIPE_SECRET_KEY ?? '') ||
      !env.STRIPE_WEBHOOK_SECRET?.startsWith('whsec_') ||
      !env.LICENSE_PRIVATE_SEED_BASE64 ||
      !env.LICENSE_PUBLIC_KEY_BASE64 ||
      !env.DB ||
      (mode === 'live') !== (env.LICENSE_PUBLIC_KEY_BASE64 === productionPublicKeyBase64) ||
      (mode === 'test' && !env.TEST_RECIPIENT_EMAIL?.includes('@'))) {
    throw new Error('Checkout service is not configured.');
  }
  for (const offer of Object.values(offers)) {
    if (!env[offer.priceVariable]?.startsWith('price_') ||
        !env[offer.linkVariable]?.startsWith('plink_')) {
      throw new Error('Checkout offers are not configured.');
    }
  }
}

function stripeClient(env) {
  return new Stripe(env.STRIPE_SECRET_KEY, {
    httpClient: Stripe.createFetchHttpClient(),
  });
}

async function assertReady(env) {
  await env.DB.prepare('SELECT session_id FROM license_orders LIMIT 1').first();
  const sample = licensePayload({
    licenseId: 'ZST-CHECKOUT-READINESS',
    licensee: 'Zestage readiness check',
    email: 'readiness@example.com',
    tier: 'supporter',
    issuedAt: new Date(0),
  });
  await signLicense(sample, {
    seedBase64: env.LICENSE_PRIVATE_SEED_BASE64,
    publicKeyBase64: env.LICENSE_PUBLIC_KEY_BASE64,
  });
}

async function validatePaymentLink(stripe, offer, env) {
  const link = await stripe.paymentLinks.retrieve(env[offer.linkVariable], {
    expand: ['line_items'],
  });
  const item = link.line_items?.data?.[0];
  const nameField = link.custom_fields?.find((field) => field.key === 'licensee');
  if (!link.active || link.livemode !== (env.STRIPE_MODE === 'live') ||
      link.metadata?.product !== productMarker ||
      link.metadata?.tier !== offer.tier ||
      link.line_items?.has_more || link.line_items?.data?.length !== 1 ||
      item?.price?.id !== env[offer.priceVariable] ||
      item?.price?.type !== 'one_time' ||
      item?.price?.currency !== offer.currency ||
      item?.price?.unit_amount !== offer.amount ||
      item?.quantity !== 1 || link.allow_promotion_codes ||
      nameField?.type !== 'text' || nameField.optional !== false ||
      !link.url?.startsWith('https://buy.stripe.com/')) {
    throw new Error('The Stripe payment link is not configured for this license.');
  }
  return link.url;
}

function checkoutPage(testMode) {
  const notice = testMode ? '<p class="notice">Test checkout • No real charges</p>' : '';
  return new Response(`<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Support Zestage</title>
<style>
  :root{color-scheme:dark;font-family:system-ui,sans-serif;background:#111827;color:#f1f5f9}
  body{margin:0;padding:32px 20px}main{max-width:800px;margin:auto}
  h1{font-size:clamp(2rem,5vw,3rem);margin:0 0 12px}p{color:#cbd5e1;line-height:1.55}
  .plans{display:grid;grid-template-columns:repeat(auto-fit,minmax(230px,1fr));gap:16px;margin:30px 0}
  section{background:#1e293b;border:1px solid #475569;border-radius:12px;padding:24px}
  h2{font-size:1.15rem;margin:0 0 16px}.price{font-size:2.25rem;font-weight:700;color:#f1f5f9}
  a.buy{display:block;text-align:center;background:#bef264;color:#18210d;padding:12px 16px;border-radius:8px;font-weight:700;text-decoration:none;margin-top:20px}
  a{color:#bef264}.notice{color:#facc15}footer{border-top:1px solid #475569;margin-top:30px;padding-top:12px}
</style></head><body><main>
<h1>Support Zestage</h1>
<p>Choose a one-time license. Your payment supports ongoing development, and your offline license removes the evaluation reminder.</p>
${notice}
<div class="plans">
<section><h2>Church / Single Booth</h2><div class="price">$39 <small>USD</small></div>
<p>For a church, ministry or presentation booth using Zestage regularly.</p>
<a class="buy" href="/buy/church">Buy Church License</a></section>
<section><h2>Supporter</h2><div class="price">$15 <small>USD</small></div>
<p>For individuals who would like to support Zestage's development.</p>
<a class="buy" href="/buy/supporter">Buy Supporter License</a></section></div>
<p>After Stripe confirms payment, we email your signed license key and .zlic file. Activate in <strong>Settings → License &amp; About</strong>.</p>
<footer><a href="https://amdartdev.github.io/zestage/getting-started/installation">Installation and license activation guide</a></footer>
</main></body></html>`, {
    headers: {
      'Content-Type': 'text/html; charset=utf-8',
      'Cache-Control': 'no-store',
      'Content-Security-Policy': "default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; frame-ancestors 'none'",
    },
  });
}

export function createHandler({ makeStripe = stripeClient, makeMailer = createMailer } = {}) {
  return async (request, env) => {
    const path = new URL(request.url).pathname;
    if ((path === '/' || path === '/license') && request.method === 'GET') {
      try {
        assertConfiguration(env);
        makeMailer(env);
        await assertReady(env);
        return checkoutPage(env.STRIPE_MODE === 'test');
      } catch {
        return reply(503, 'License checkout is temporarily unavailable.');
      }
    }
    if (path.startsWith('/buy/') && request.method === 'GET') {
      const tier = path.substring('/buy/'.length);
      if (!Object.hasOwn(offers, tier)) return reply(404, 'Unknown license.');
      try {
        assertConfiguration(env);
        makeMailer(env);
        await assertReady(env);
        const url = await validatePaymentLink(makeStripe(env), offers[tier], env);
        return Response.redirect(url, 303);
      } catch {
        return reply(503, 'License checkout is temporarily unavailable.');
      }
    }
    if (path !== '/stripe/webhook') return reply(404, 'Not found.');
    if (request.method !== 'POST') return reply(405, 'Method not allowed.');

    const signature = request.headers.get('Stripe-Signature');
    if (!signature) return reply(400, 'Missing Stripe signature.');
    let stripe;
    try {
      assertConfiguration(env);
      stripe = makeStripe(env);
    } catch {
      return reply(503, 'License checkout is temporarily unavailable.');
    }
    let event;
    try {
      const body = await request.text();
      if (body.length > 1_000_000) return reply(413, 'Webhook payload too large.');
      event = await stripe.webhooks.constructEventAsync(
        body, signature, env.STRIPE_WEBHOOK_SECRET, 300,
        Stripe.createSubtleCryptoProvider(),
      );
    } catch {
      return reply(400, 'Invalid Stripe signature or payload.');
    }
    if (event.livemode !== (env.STRIPE_MODE === 'live')) {
      return reply(400, 'Incorrect Stripe payment mode.');
    }
    if (!fulfillmentEvents.has(event.type)) return reply(200, 'Ignored.');
    const sessionId = event.data?.object?.id;
    if (typeof sessionId !== 'string' || !sessionId.startsWith('cs_')) {
      return reply(400, 'Invalid Checkout Session.');
    }
    try {
      const outcome = await fulfillSession({
        stripe,
        store: new D1OrderStore(env.DB),
        mailer: makeMailer(env),
        env,
        sessionId,
      });
      return reply(200, outcome);
    } catch {
      console.error('License fulfillment failed for Stripe event:', event.id);
      return reply(500, 'Fulfillment pending. Retry webhook.');
    }
  };
}

export default { fetch: createHandler() };
