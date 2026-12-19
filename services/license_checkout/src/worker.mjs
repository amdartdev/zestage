import Stripe from 'stripe';
import { D1OrderStore } from './d1-store.mjs';
import { createMailer } from './mailer.mjs';
import { assertFulfillmentConfigured, fulfillPaidOrder } from './fulfillment.mjs';
import { offers, formatMoney } from './offers.mjs';
import { maxExtraCampuses } from './license.mjs';
import { createProvider as createStripeProvider } from './providers/stripe.mjs';
import { createProvider as createPaystackProvider } from './providers/paystack.mjs';

function reply(status, message) {
  return new Response(message, {
    status,
    headers: {
      'Content-Type': 'text/plain; charset=utf-8',
      'Cache-Control': 'no-store',
    },
  });
}

function json(status, body) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      'Content-Type': 'application/json; charset=utf-8',
      'Cache-Control': 'no-store',
    },
  });
}

function html(body, status = 200) {
  return new Response(body, {
    status,
    headers: {
      'Content-Type': 'text/html; charset=utf-8',
      'Cache-Control': 'no-store',
      'Content-Security-Policy': "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; base-uri 'none'; frame-ancestors 'none'",
    },
  });
}

function escapeHtml(value) {
  return String(value)
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');
}

function sameToken(left, right) {
  if (typeof left !== 'string' || typeof right !== 'string' || left.length !== right.length) {
    return false;
  }
  let mismatch = 0;
  for (let i = 0; i < left.length; i++) mismatch |= left.charCodeAt(i) ^ right.charCodeAt(i);
  return mismatch === 0;
}

function selectedProviderName(env) {
  const name = (env.CHECKOUT_PROVIDER ?? 'paystack').trim().toLowerCase();
  return name || 'paystack';
}

async function assertReady(env) {
  assertFulfillmentConfigured(env);
  await env.DB.prepare('SELECT session_id FROM license_orders LIMIT 1').first();
}

async function offerPriceText(tier, env, provider) {
  if (provider?.priceLabel) {
    const label = await provider.priceLabel(tier, env);
    if (label) return label;
  }
  const price = offers[tier]?.prices?.paystack;
  return price ? formatMoney(price.currency, price.amount) : '';
}

function providerTiers(provider, env) {
  if (typeof provider.availableTiers === 'function') return provider.availableTiers(env);
  return Object.keys(offers);
}

const pageStyle = `
  :root{color-scheme:dark;font-family:system-ui,sans-serif;background:#111827;color:#f1f5f9}
  body{margin:0;padding:32px 20px}main{max-width:760px;margin:auto}
  h1{font-size:clamp(2rem,5vw,3rem);margin:0 0 12px}p{color:#cbd5e1;line-height:1.55}
  .plans{display:grid;grid-template-columns:repeat(auto-fit,minmax(230px,1fr));gap:16px;margin:30px 0}
  section{background:#1e293b;border:1px solid #475569;border-radius:12px;padding:24px}
  h2{font-size:1.15rem;margin:0 0 16px}.price{font-size:clamp(1.35rem,3vw,2.25rem);font-weight:700;color:#f1f5f9;line-height:1.2}
  .price-note{font-size:0.95rem;color:#cbd5e1}
  a.buy,button{display:block;width:100%;text-align:center;background:#bef264;color:#18210d;padding:12px 16px;border:0;border-radius:8px;font:inherit;font-weight:700;text-decoration:none;margin-top:20px;cursor:pointer}
  a{color:#bef264}.notice{color:#facc15}footer{border-top:1px solid #475569;margin-top:30px;padding-top:12px}
  label{display:block;margin-top:14px;font-weight:600}input{width:100%;box-sizing:border-box;margin-top:6px;padding:10px;border-radius:8px;border:1px solid #475569;background:#0f172a;color:#f1f5f9;font:inherit}
`;

async function checkoutPage(testMode, env, provider) {
  const notice = testMode ? '<p class="notice">Test checkout - No real charges</p>' : '';
  const cards = [];
  for (const tier of providerTiers(provider, env)) {
    const offer = offers[tier];
    if (!offer) continue;
    const price = await offerPriceText(tier, env, provider);
    cards.push(`<section><h2>${escapeHtml(offer.label)}</h2><div class="price">${escapeHtml(price)}</div>
<p>${escapeHtml(offer.description ?? '')}</p>
<a class="buy" href="/buy/${encodeURIComponent(tier)}">Buy ${escapeHtml(offer.shortLabel ?? offer.label)} License</a></section>`);
  }
  return html(`<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Support Zestage</title>
<style>${pageStyle}</style></head><body><main>
<h1>Support Zestage</h1>
<p>Choose a license. Your payment supports ongoing development, and your offline license removes the evaluation reminder.</p>
${notice}
<div class="plans">
${cards.join('\n')}
</div>
<p>After payment is confirmed, we email your signed license key and .zlic file. Activate in <strong>Settings &gt; License &amp; About</strong>.</p>
<footer><a href="https://amdartdev.github.io/zestage/getting-started/installation">Installation and license activation guide</a></footer>
</main></body></html>`);
}

async function checkoutForm(tier, testMode, env, provider) {
  const offer = offers[tier];
  const notice = testMode ? '<p class="notice">Test checkout - No real charges</p>' : '';
  const price = await offerPriceText(tier, env, provider);
  const note = provider.checkoutNote ? `<p>${escapeHtml(provider.checkoutNote)}</p>` : '';
  const extra = offer.extraCampus
    ? `<label for="extraCampuses">Additional campuses (${escapeHtml(formatMoney(offer.extraCampus.currency, offer.extraCampus.amount))} each)</label>
  <input id="extraCampuses" name="extraCampuses" type="number" min="1" max="${maxExtraCampuses}" step="1" value="1" required>
  <p class="price-note">Includes the first campus. The total is calculated securely at checkout.</p>`
    : '';
  return html(`<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Buy ${escapeHtml(offer.label)} - Zestage</title>
<style>${pageStyle}</style></head><body><main>
<h1>${escapeHtml(offer.label)}</h1>
<p class="price">${escapeHtml(price)}</p>
${notice}
<form method="post" action="/checkout/${encodeURIComponent(tier)}">
  <label for="licensee">Name or church on license</label>
  <input id="licensee" name="licensee" maxlength="120" required autocomplete="organization">
  <label for="email">Email for license delivery</label>
  <input id="email" name="email" type="email" maxlength="254" required autocomplete="email">
  ${extra}
  <button type="submit">Continue to secure checkout</button>
</form>
${note}
<footer><a href="/license">Back to licenses</a></footer>
</main></body></html>`);
}

function callbackPage() {
  return html(`<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Payment received - Zestage</title>
<style>${pageStyle}</style></head><body><main>
<h1>Payment received</h1>
<p>Thank you for supporting Zestage. Your signed perpetual license key and .zlic file will arrive by email once the payment is confirmed.</p>
<p>Open Zestage, go to <strong>Settings &gt; License &amp; About</strong>, and activate the key.</p>
</main></body></html>`);
}

async function handleManualFulfillment(request, env, mailerFactory) {
  const expected = env.FULFILLMENT_SECRET;
  if (typeof expected !== 'string' || expected.length < 32) {
    return reply(503, 'Manual fulfillment is not configured.');
  }
  const provided = request.headers.get('X-Fulfillment-Secret') ??
    request.headers.get('Authorization')?.replace(/^Bearer\s+/i, '');
  if (!sameToken(provided, expected)) return reply(401, 'Unauthorized.');

  let body;
  try {
    body = await request.json();
  } catch {
    return reply(400, 'Invalid JSON payload.');
  }
  const { orderId, licensee, email, tier } = body ?? {};
  if (typeof orderId !== 'string' || !orderId.trim()) return reply(400, 'Invalid order ID.');
  if (typeof licensee !== 'string' || !licensee.trim() || licensee.length > 120) {
    return reply(400, 'Invalid licensee.');
  }
  if (typeof email !== 'string' || !/^[^\s@,;]+@[^\s@,;]+\.[^\s@,;]+$/.test(email) || email.length > 254) {
    return reply(400, 'Invalid email.');
  }
  if (!Object.hasOwn(offers, tier)) return reply(400, 'Invalid license tier.');
  let extraCampuses = null;
  if (offers[tier].extraCampus) {
    const rawExtra = body?.extraCampuses;
    extraCampuses = typeof rawExtra === 'number' || typeof rawExtra === 'string'
      ? Number(rawExtra)
      : NaN;
    if (!Number.isSafeInteger(extraCampuses) ||
        extraCampuses < 1 || extraCampuses > maxExtraCampuses) {
      return reply(400, `Additional campuses must be between 1 and ${maxExtraCampuses}.`);
    }
  }

  try {
    await assertReady(env);
    const outcome = await fulfillPaidOrder({
      store: new D1OrderStore(env.DB),
      mailer: mailerFactory(env),
      env,
      order: {
        orderId: orderId.trim(),
        licensee: licensee.trim(),
        email: email.trim(),
        tier,
        extraCampuses,
      },
    });
    return json(200, { ok: true, outcome });
  } catch (error) {
    console.error('Manual license fulfillment failed.');
    return reply(500, 'Fulfillment pending.');
  }
}

async function readCheckoutFields(request) {
  const contentType = request.headers.get('content-type') ?? '';
  if (contentType.includes('application/json')) {
    const body = await request.json();
    return {
      email: body?.email,
      licensee: body?.licensee,
      extraCampuses: body?.extraCampuses,
    };
  }
  if (contentType.includes('application/x-www-form-urlencoded') ||
      contentType.includes('multipart/form-data')) {
    const form = await request.formData();
    return {
      email: form.get('email'),
      licensee: form.get('licensee'),
      extraCampuses: form.get('extraCampuses'),
    };
  }
  return {};
}

export function createHandler({
  makeStripe = (env) => new Stripe(env.STRIPE_SECRET_KEY, { httpClient: Stripe.createFetchHttpClient() }),
  makeMailer = createMailer,
  makeProvider,
} = {}) {
  const providerFactory = makeProvider ?? ((env) => {
    const name = selectedProviderName(env);
    if (name === 'none') return null;
    if (name === 'stripe') return createStripeProvider({ stripe: makeStripe(env), StripeSdk: Stripe });
    if (name === 'paystack') return createPaystackProvider();
    throw new Error(`Unsupported checkout provider: ${name}`);
  });

  return async (request, env) => {
    const url = new URL(request.url);
    const path = url.pathname;

    if (path === '/v1/fulfill' && request.method === 'POST') {
      return handleManualFulfillment(request, env, makeMailer);
    }

    let provider = null;
    try {
      provider = providerFactory(env);
    } catch {
      return reply(503, 'License checkout is temporarily unavailable.');
    }

    if ((path === '/' || path === '/license') && request.method === 'GET') {
      if (!provider) return reply(503, 'Online checkout is not configured.');
      try {
        provider.assertConfigured(env);
        makeMailer(env);
        await assertReady(env);
        return await checkoutPage(provider.testMode(env), env, provider);
      } catch {
        return reply(503, 'License checkout is temporarily unavailable.');
      }
    }

    if (path.startsWith('/buy/') && request.method === 'GET') {
      if (!provider) return reply(503, 'Online checkout is not configured.');
      const tier = path.substring('/buy/'.length);
      if (!Object.hasOwn(offers, tier)) return reply(404, 'Unknown license.');
      try {
        provider.assertConfigured(env);
        makeMailer(env);
        await assertReady(env);
        if (provider.collectsCustomerDetails) {
          return await checkoutForm(tier, provider.testMode(env), env, provider);
        }
        const buyUrl = await provider.getBuyUrl(tier, env);
        if (!buyUrl) return reply(404, 'Unknown license.');
        return Response.redirect(buyUrl, 303);
      } catch {
        return reply(503, 'License checkout is temporarily unavailable.');
      }
    }

    if (path.startsWith('/checkout/') && request.method === 'POST') {
      if (!provider?.createCheckout) return reply(404, 'Not found.');
      const tier = path.substring('/checkout/'.length);
      if (!Object.hasOwn(offers, tier)) return reply(404, 'Unknown license.');
      let fields;
      try {
        fields = await readCheckoutFields(request);
      } catch {
        return reply(400, 'Invalid checkout details.');
      }
      const email = typeof fields.email === 'string' ? fields.email.trim() : '';
      const licensee = typeof fields.licensee === 'string' ? fields.licensee.trim() : '';
      if (!/^[^\s@,;]+@[^\s@,;]+\.[^\s@,;]+$/.test(email) || email.length > 254) {
        return reply(400, 'Enter a valid email address.');
      }
      if (!licensee || licensee.length > 120) {
        return reply(400, 'Enter the name or church for the license.');
      }
      let extraCampuses = 0;
      if (offers[tier].extraCampus) {
        const rawExtra = fields.extraCampuses;
        extraCampuses = typeof rawExtra === 'string' || typeof rawExtra === 'number'
          ? Number(rawExtra)
          : NaN;
        if (!Number.isSafeInteger(extraCampuses) ||
            extraCampuses < 1 || extraCampuses > maxExtraCampuses) {
          return reply(400, `Enter between 1 and ${maxExtraCampuses} additional campuses.`);
        }
      }
      try {
        provider.assertConfigured(env);
        await assertReady(env);
        const target = await provider.createCheckout({
          tier, email, licensee, extraCampuses, env, baseUrl: url.origin,
        });
        return Response.redirect(target, 303);
      } catch {
        return reply(503, 'License checkout is temporarily unavailable.');
      }
    }

    if (provider?.callbackPath && path === provider.callbackPath && request.method === 'GET') {
      return callbackPage();
    }

    if (provider && path === provider.webhookPath) {
      if (request.method !== 'POST') return reply(405, 'Method not allowed.');
      let parsed;
      try {
        provider.assertConfigured(env);
        parsed = await provider.parseWebhook(request, env);
      } catch {
        return reply(503, 'License checkout is temporarily unavailable.');
      }
      if (!parsed.ok) return reply(parsed.status ?? 400, parsed.message ?? 'Invalid webhook.');
      if (parsed.ignore) return reply(200, parsed.ignore);

      try {
        await assertReady(env);
        const outcome = await fulfillPaidOrder({
          store: new D1OrderStore(env.DB),
          mailer: makeMailer(env),
          env,
          order: parsed.order,
        });
        return reply(200, outcome);
      } catch (error) {
        console.error('License fulfillment failed for payment event:', parsed.eventId ?? parsed.order?.orderId);
        return reply(500, 'Fulfillment pending. Retry webhook.');
      }
    }

    return reply(404, 'Not found.');
  };
}

export default { fetch: createHandler() };
