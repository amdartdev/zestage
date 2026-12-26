import Stripe from 'stripe';
import { D1OrderStore } from './d1-store.mjs';
import { createMailer } from './mailer.mjs';
import { assertFulfillmentConfigured, fulfillPaidOrder, revokeOrder } from './fulfillment.mjs';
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

function html(body, status = 200, formActionOrigins = []) {
  const formAction = ["'self'", ...formActionOrigins].join(' ');
  return new Response(body, {
    status,
    headers: {
      'Content-Type': 'text/html; charset=utf-8',
      'Cache-Control': 'no-store',
      'Content-Security-Policy': `default-src 'none'; style-src 'unsafe-inline'; form-action ${formAction}; base-uri 'none'; frame-ancestors 'none'`,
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

async function priceDisplay(tier, env, provider) {
  if (typeof provider?.pricePieces === 'function') {
    const pieces = await provider.pricePieces(tier, env);
    if (pieces) return { base: pieces.base ?? '', note: pieces.note ?? '' };
  }
  return { base: await offerPriceText(tier, env, provider), note: '' };
}

function providerTiers(provider, env) {
  if (typeof provider.availableTiers === 'function') return provider.availableTiers(env);
  return Object.keys(offers);
}

const checkIcon = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="m5 12 4 4L19 6"/></svg>';

function planIcon(tier) {
  if (tier === 'church') {
    return '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M4 21V8l8-5 8 5v13"/><path d="M9 21v-7h6v7"/><path d="M12 3v5"/></svg>';
  }
  if (tier === 'multi_campus') {
    return '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="3" y="4" width="8" height="7" rx="1.5"/><rect x="13" y="4" width="8" height="7" rx="1.5"/><rect x="8" y="14" width="8" height="6" rx="1.5"/></svg>';
  }
  return '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 20s-7-4.35-7-10a4 4 0 0 1 7-2.65A4 4 0 0 1 19 10c0 5.65-7 10-7 10Z"/></svg>';
}

function brandHeader() {
  return `<header class="site-header">
  <a class="brand" href="/" aria-label="Zestage licensing home">
    <span class="brand-mark" aria-hidden="true">Z</span>
    <span><span class="brand-name">Zestage</span><span class="brand-sub">Licensing</span></span>
  </a>
  <span class="header-pill">Perpetual license · One-time payment</span>
</header>`;
}

function siteFooter() {
  return `<footer class="site-footer">
  <span>Zestage · One-time purchase</span>
  <span>Secure checkout · Offline activation</span>
</footer>`;
}

function priceMarkup(price, className = 'price') {
  const note = price.note ? `<p class="price-note">${escapeHtml(price.note)}</p>` : '';
  return `<div class="${className}">${escapeHtml(price.base)}</div>${note}`;
}

const pageStyle = `
  :root {
    color-scheme: dark;
    --bg: #0a101c;
    --surface: #111827;
    --surface-2: #172033;
    --border: rgba(148, 163, 184, 0.18);
    --text: #f8fafc;
    --muted: #a8b3c7;
    --accent: #bef264;
    --accent-strong: #d9f99d;
    --accent-ink: #18210d;
    --warning: #fbbf24;
  }
  * { box-sizing: border-box; }
  html { min-height: 100%; }
  body {
    margin: 0;
    min-height: 100vh;
    background:
      radial-gradient(900px 500px at 82% -8%, rgba(190, 242, 100, 0.13), transparent 62%),
      radial-gradient(720px 440px at -8% 34%, rgba(56, 189, 248, 0.08), transparent 62%),
      var(--bg);
    color: var(--text);
    font-family: Inter, ui-sans-serif, system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
    line-height: 1.5;
    -webkit-font-smoothing: antialiased;
  }
  a { color: var(--accent); text-underline-offset: 3px; }
  a:hover { color: var(--accent-strong); }
  a:focus-visible, button:focus-visible { outline: 2px solid var(--accent); outline-offset: 3px; }
  .shell { width: min(1120px, calc(100% - 40px)); margin: 0 auto; padding: 28px 0 48px; }
  .shell-narrow { max-width: 720px; }
  .site-header { display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: 16px; margin-bottom: clamp(42px, 7vw, 72px); }
  .brand { display: inline-flex; align-items: center; gap: 12px; color: var(--text); text-decoration: none; }
  .brand:hover { color: var(--text); }
  .brand-mark { width: 38px; height: 38px; border-radius: 12px; display: grid; place-items: center; background: linear-gradient(135deg, var(--accent), #7dd3fc); color: #0f172a; font-weight: 800; font-size: 1.05rem; box-shadow: 0 8px 24px rgba(190, 242, 100, 0.16); }
  .brand-name { display: block; font-weight: 750; letter-spacing: -0.02em; font-size: 1.06rem; line-height: 1.1; }
  .brand-sub { display: block; color: var(--muted); font-size: 0.7rem; font-weight: 600; letter-spacing: 0.12em; text-transform: uppercase; margin-top: 3px; }
  .header-pill { display: inline-flex; align-items: center; gap: 8px; color: #cbd5e1; background: rgba(15, 23, 42, 0.55); border: 1px solid var(--border); border-radius: 999px; padding: 8px 14px; font-size: 0.8rem; font-weight: 600; }
  .hero { display: grid; grid-template-columns: minmax(0, 1.35fr) minmax(260px, 0.65fr); gap: 28px; align-items: end; margin-bottom: 32px; }
  .eyebrow { display: inline-flex; align-items: center; gap: 9px; color: var(--accent); font-size: 0.76rem; font-weight: 750; letter-spacing: 0.12em; text-transform: uppercase; margin: 0 0 14px; }
  .eyebrow::before { content: ""; width: 7px; height: 7px; border-radius: 50%; background: var(--accent); box-shadow: 0 0 0 4px rgba(190, 242, 100, 0.12); }
  h1 { margin: 0 0 16px; font-size: clamp(2.35rem, 5.2vw, 4.1rem); line-height: 1.02; letter-spacing: -0.055em; font-weight: 780; }
  .hero-copy { margin: 0; color: var(--muted); font-size: clamp(1rem, 1.4vw, 1.08rem); line-height: 1.65; max-width: 640px; }
  .glance { background: linear-gradient(160deg, rgba(30, 41, 59, 0.82), rgba(15, 23, 42, 0.74)); border: 1px solid var(--border); border-radius: 20px; padding: 22px; box-shadow: 0 18px 40px rgba(0, 0, 0, 0.18); }
  .glance-title { margin: 0 0 14px; font-size: 0.74rem; text-transform: uppercase; letter-spacing: 0.12em; color: var(--muted); font-weight: 700; }
  .check-list { list-style: none; padding: 0; margin: 0; display: grid; gap: 11px; }
  .check-list li { display: flex; align-items: center; gap: 10px; color: #e2e8f0; font-size: 0.9rem; font-weight: 550; line-height: 1.35; }
  .check-list svg { width: 18px; height: 18px; color: var(--accent); flex: 0 0 auto; }
  .notice { display: inline-flex; align-items: center; gap: 10px; margin: 20px 0 0; color: var(--warning); background: rgba(251, 191, 36, 0.08); border: 1px solid rgba(251, 191, 36, 0.28); border-radius: 999px; padding: 9px 14px; font-size: 0.82rem; font-weight: 650; }
  .notice::before { content: ""; width: 7px; height: 7px; border-radius: 50%; background: currentColor; box-shadow: 0 0 0 4px rgba(251, 191, 36, 0.12); }
  .plans { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 18px; margin: 0 0 24px; align-items: stretch; }
  .plan { position: relative; display: flex; flex-direction: column; padding: 26px; background: linear-gradient(180deg, rgba(30, 41, 59, 0.84), rgba(15, 23, 42, 0.94)); border: 1px solid var(--border); border-radius: 22px; box-shadow: 0 12px 32px rgba(0, 0, 0, 0.16); transition: transform 0.2s ease, border-color 0.2s ease, box-shadow 0.2s ease; }
  .plan::before { content: ""; position: absolute; inset: 0 0 auto; height: 1px; background: linear-gradient(90deg, transparent, rgba(190, 242, 100, 0.55), transparent); opacity: 0.6; }
  .plan:hover { transform: translateY(-3px); border-color: rgba(190, 242, 100, 0.28); box-shadow: 0 20px 46px rgba(0, 0, 0, 0.26); }
  .plan-head { display: flex; align-items: center; gap: 12px; margin-bottom: 14px; }
  .plan-icon { width: 38px; height: 38px; border-radius: 12px; display: grid; place-items: center; background: rgba(190, 242, 100, 0.08); border: 1px solid rgba(190, 242, 100, 0.16); color: var(--accent); flex: 0 0 auto; }
  .plan-icon svg { width: 20px; height: 20px; }
  .plan h2 { margin: 0; font-size: 1.04rem; line-height: 1.3; letter-spacing: -0.015em; font-weight: 720; }
  .plan-description { margin: 0 0 24px; color: var(--muted); font-size: 0.92rem; line-height: 1.62; }
  .plan-price { min-height: 100px; margin-top: auto; display: flex; flex-direction: column; justify-content: flex-end; }
  .price { font-size: clamp(1.72rem, 2.4vw, 2.12rem); line-height: 1.08; font-weight: 760; letter-spacing: -0.04em; color: #fff; }
  .price-note { margin: 8px 0 0; color: #b7c2d4; font-size: 0.82rem; line-height: 1.45; }
  .plan-cta { margin-top: 18px; }
  a.buy, button { display: inline-flex; align-items: center; justify-content: center; gap: 8px; width: 100%; min-height: 48px; padding: 12px 18px; text-align: center; background: var(--accent); color: var(--accent-ink); border: 0; border-radius: 12px; font: inherit; font-weight: 750; font-size: 0.95rem; text-decoration: none; cursor: pointer; transition: background-color 0.18s ease, transform 0.18s ease; }
  a.buy::after { content: "\\2192"; font-size: 1.05em; line-height: 1; }
  a.buy:hover, button:hover { background: var(--accent-strong); color: var(--accent-ink); }
  a.buy:active, button:active { transform: translateY(1px); }
  .aftercare { display: grid; grid-template-columns: minmax(0, 1.25fr) minmax(0, 0.75fr); gap: 18px; margin-bottom: 34px; }
  .panel { border: 1px solid var(--border); background: rgba(15, 23, 42, 0.58); border-radius: 20px; padding: 24px; }
  .panel h2 { margin: 0 0 14px; font-size: 1rem; letter-spacing: -0.01em; }
  .panel p { margin: 0; color: var(--muted); font-size: 0.9rem; line-height: 1.6; }
  .panel-kicker { display: block; color: var(--accent); font-size: 0.7rem; font-weight: 750; letter-spacing: 0.12em; text-transform: uppercase; margin: 0 0 8px; }
  .panel-action h2 { margin-bottom: 8px; }
  .panel-action p { margin-bottom: 18px; }
  .steps { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 12px; }
  .step { padding: 16px; border-radius: 14px; background: rgba(30, 41, 59, 0.42); border: 1px solid var(--border); }
  .step-number { display: block; color: var(--accent); font-size: 0.7rem; font-weight: 750; letter-spacing: 0.1em; margin-bottom: 8px; }
  .step strong { display: block; font-size: 0.88rem; margin-bottom: 5px; }
  .step p { font-size: 0.8rem; line-height: 1.5; }
  .text-link { display: inline-flex; align-items: center; gap: 6px; font-size: 0.88rem; font-weight: 650; text-decoration: none; }
  .text-link:hover { text-decoration: underline; }
  .site-footer { display: flex; flex-wrap: wrap; justify-content: space-between; gap: 10px 24px; padding-top: 20px; border-top: 1px solid var(--border); color: #8896ad; font-size: 0.8rem; }
  .form-card { background: linear-gradient(180deg, rgba(30, 41, 59, 0.84), rgba(15, 23, 42, 0.94)); border: 1px solid var(--border); border-radius: 24px; padding: clamp(24px, 4vw, 38px); box-shadow: 0 24px 60px rgba(0, 0, 0, 0.24); }
  .back-link { display: inline-flex; align-items: center; gap: 6px; color: var(--muted); font-size: 0.84rem; font-weight: 600; text-decoration: none; margin-bottom: 24px; }
  .back-link:hover { color: var(--accent); }
  .form-title { font-size: clamp(2rem, 5vw, 2.9rem); letter-spacing: -0.045em; margin: 0 0 14px; line-height: 1.05; }
  .form-price .price { font-size: clamp(1.65rem, 4vw, 2rem); }
  .checkout-form { margin-top: 26px; }
  label { display: block; margin-top: 18px; font-weight: 650; font-size: 0.88rem; color: #e2e8f0; }
  input { display: block; width: 100%; margin-top: 7px; padding: 13px 14px; border-radius: 12px; border: 1px solid var(--border); background: rgba(10, 16, 28, 0.72); color: var(--text); font: inherit; font-size: 1rem; transition: border-color 0.18s ease, box-shadow 0.18s ease; }
  input:hover { border-color: rgba(148, 163, 184, 0.4); }
  input:focus { outline: none; border-color: rgba(190, 242, 100, 0.65); box-shadow: 0 0 0 4px rgba(190, 242, 100, 0.12); }
  .field-note { margin: 9px 0 0; color: var(--muted); font-size: 0.8rem; line-height: 1.5; }
  .checkout-form button { margin-top: 26px; }
  .checkout-note { margin: 16px 0 0; color: var(--muted); font-size: 0.86rem; text-align: center; }
  .success-badge { width: 54px; height: 54px; border-radius: 16px; display: grid; place-items: center; background: rgba(190, 242, 100, 0.1); border: 1px solid rgba(190, 242, 100, 0.28); color: var(--accent); margin-bottom: 22px; }
  .success-badge svg { width: 28px; height: 28px; }
  .body-copy { margin: 0 0 20px; color: var(--muted); line-height: 1.65; }
  .next-step { padding: 16px 18px; border-radius: 14px; background: rgba(30, 41, 59, 0.48); border: 1px solid var(--border); margin-bottom: 22px; color: #e2e8f0; font-size: 0.9rem; line-height: 1.6; }
  @media (max-width: 900px) {
    .hero { grid-template-columns: 1fr; align-items: start; }
    .glance { max-width: none; }
    .plans { grid-template-columns: 1fr; }
    .plan-price { min-height: 0; }
    .aftercare { grid-template-columns: 1fr; }
  }
  @media (max-width: 620px) {
    .shell { width: min(1120px, calc(100% - 28px)); padding-top: 20px; }
    .header-pill { display: none; }
    .plan { padding: 22px; border-radius: 18px; }
    .steps { grid-template-columns: 1fr; }
    .site-footer { flex-direction: column; }
  }
  @media (prefers-reduced-motion: reduce) {
    *, *::before, *::after { transition: none !important; }
  }
`;

async function checkoutPage(testMode, env, provider) {
  const notice = testMode ? '<p class="notice" role="status">Test checkout - no real charges</p>' : '';
  const cards = [];
  for (const tier of providerTiers(provider, env)) {
    const offer = offers[tier];
    if (!offer) continue;
    const price = await priceDisplay(tier, env, provider);
    cards.push(`<article class="plan">
  <div class="plan-head">
    <span class="plan-icon" aria-hidden="true">${planIcon(tier)}</span>
    <h2>${escapeHtml(offer.label)}</h2>
  </div>
  <p class="plan-description">${escapeHtml(offer.description ?? '')}</p>
  <div class="plan-price">${priceMarkup(price)}</div>
  <div class="plan-cta"><a class="buy" href="/buy/${encodeURIComponent(tier)}">Buy ${escapeHtml(offer.shortLabel ?? offer.label)} License</a></div>
</article>`);
  }
  return html(`<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Support Zestage</title>
<style>${pageStyle}</style></head><body>
<div class="shell">
${brandHeader()}
<main>
  <section class="hero">
    <div>
      <p class="eyebrow">Zestage licensing</p>
      <h1>Support Zestage</h1>
      <p class="hero-copy">Choose a one-time license built for churches and ministries. Every feature stays unlocked, and your offline license removes the evaluation reminder for good.</p>
      ${notice}
    </div>
    <aside class="glance" aria-label="Included with every license">
      <p class="glance-title">Every license includes</p>
      <ul class="check-list">
        <li>${checkIcon}<span>All features unlocked</span></li>
        <li>${checkIcon}<span>Perpetual - never expires</span></li>
        <li>${checkIcon}<span>Offline activation by key or .zlic</span></li>
      </ul>
    </aside>
  </section>
  <section class="plans" aria-label="Available licenses">
${cards.join('\n')}
  </section>
  <section class="aftercare" aria-label="What happens after checkout">
    <div class="panel">
      <h2>What happens after checkout</h2>
      <div class="steps">
        <div class="step"><span class="step-number">01</span><strong>Pay once</strong><p>Complete a secure one-time payment.</p></div>
        <div class="step"><span class="step-number">02</span><strong>Get your key</strong><p>We email your signed key and .zlic file.</p></div>
        <div class="step"><span class="step-number">03</span><strong>Activate offline</strong><p>Use Settings &gt; License &amp; About in Zestage.</p></div>
      </div>
    </div>
    <div class="panel panel-action">
      <span class="panel-kicker">Need a hand?</span>
      <h2>Installation &amp; activation guide</h2>
      <p>Step-by-step instructions for setting up Zestage and activating your license offline.</p>
      <a class="text-link" href="https://amdartdev.github.io/zestage/getting-started/installation">Open the guide <span aria-hidden="true">&#8599;</span></a>
    </div>
  </section>
</main>
${siteFooter()}
</div>
</body></html>`);
}

async function checkoutForm(tier, testMode, env, provider) {
  const offer = offers[tier];
  const notice = testMode ? '<p class="notice" role="status">Test checkout - no real charges</p>' : '';
  const price = await priceDisplay(tier, env, provider);
  const note = provider.checkoutNote ? `<p class="checkout-note">${escapeHtml(provider.checkoutNote)}</p>` : '';
  const extra = offer.extraCampus
    ? `<label for="extraCampuses">Additional campuses (${escapeHtml(formatMoney(offer.extraCampus.currency, offer.extraCampus.amount))} each)</label>
  <input id="extraCampuses" name="extraCampuses" type="number" min="1" max="${maxExtraCampuses}" step="1" value="1" required>
  <p class="field-note">Includes the first campus. The total is calculated securely at checkout.</p>`
    : '';
  return html(`<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Buy ${escapeHtml(offer.label)} - Zestage</title>
<style>${pageStyle}</style></head><body>
<div class="shell shell-narrow">
${brandHeader()}
<main>
  <section class="form-card">
    <a class="back-link" href="/license">&#8592; All licenses</a>
    <p class="eyebrow">${escapeHtml(offer.shortLabel ?? offer.label)} license</p>
    <h1 class="form-title">${escapeHtml(offer.label)}</h1>
    <div class="form-price">${priceMarkup(price)}</div>
    ${notice}
    <form class="checkout-form" method="post" action="/checkout/${encodeURIComponent(tier)}">
      <label for="licensee">Name or church on license</label>
      <input id="licensee" name="licensee" maxlength="120" required autocomplete="organization">
      <label for="email">Email for license delivery</label>
      <input id="email" name="email" type="email" maxlength="254" required autocomplete="email">
      ${extra}
      <button type="submit">Continue to secure checkout</button>
    </form>
    ${note}
  </section>
</main>
${siteFooter()}
</div>
</body></html>`, 200, provider.formActionOrigins ?? []);
}

function callbackPage() {
  return html(`<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Payment received - Zestage</title>
<style>${pageStyle}</style></head><body>
<div class="shell shell-narrow">
${brandHeader()}
<main>
  <section class="form-card">
    <div class="success-badge" aria-hidden="true">${checkIcon}</div>
    <p class="eyebrow">Payment confirmed</p>
    <h1 class="form-title">Payment received</h1>
    <p class="body-copy">Thank you for supporting Zestage. Your signed perpetual license key and .zlic file will arrive by email once the payment is confirmed.</p>
    <div class="next-step">Open Zestage, go to <strong>Settings &gt; License &amp; About</strong>, and activate the key.</div>
    <a class="text-link" href="/license">&#8592; Back to licenses</a>
  </section>
</main>
${siteFooter()}
</div>
</body></html>`);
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

async function handleManualRevocation(request, env) {
  const expected = env.FULFILLMENT_SECRET;
  if (typeof expected !== 'string' || expected.length < 32) {
    return reply(503, 'Manual revocation is not configured.');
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
  const orderId = typeof body?.orderId === 'string' ? body.orderId.trim() : '';
  const licenseId = typeof body?.licenseId === 'string' ? body.licenseId.trim() : '';
  if (!orderId && !licenseId) {
    return reply(400, 'Provide orderId or licenseId.');
  }
  if (body?.reason != null && (typeof body.reason !== 'string' || body.reason.length > 120)) {
    return reply(400, 'Invalid revocation reason.');
  }
  if (body?.ref != null && (typeof body.ref !== 'string' || body.ref.length > 120)) {
    return reply(400, 'Invalid revocation reference.');
  }

  try {
    await assertReady(env);
    const result = await revokeOrder({
      store: new D1OrderStore(env.DB),
      orderId,
      licenseId,
      reason: body?.reason,
      ref: body?.ref,
    });
    if (result.outcome === 'not-found') {
      return json(404, { ok: false, outcome: 'not-found' });
    }
    return json(200, { ok: true, ...result });
  } catch {
    console.error('Manual license revocation failed.');
    return reply(500, 'Revocation failed.');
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

    if (path === '/v1/revoke' && request.method === 'POST') {
      return handleManualRevocation(request, env);
    }

    let provider = null;
    try {
      provider = providerFactory(env);
    } catch (error) {
      console.error('Checkout provider setup failed:', error?.message ?? 'unknown error');
      return reply(503, 'License checkout is temporarily unavailable.');
    }

    if ((path === '/' || path === '/license') && request.method === 'GET') {
      if (!provider) return reply(503, 'Online checkout is not configured.');
      try {
        provider.assertConfigured(env);
        makeMailer(env);
        await assertReady(env);
        return await checkoutPage(provider.testMode(env), env, provider);
      } catch (error) {
        console.error('Checkout page unavailable:', error?.message ?? 'unknown error');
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
      } catch (error) {
        console.error('Checkout form unavailable:', error?.message ?? 'unknown error');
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
      } catch (error) {
        console.error('Checkout session creation failed:', error?.message ?? 'unknown error');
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
      } catch (error) {
        console.error('Webhook handling unavailable:', error?.message ?? 'unknown error');
        return reply(503, 'License checkout is temporarily unavailable.');
      }
      if (!parsed.ok) return reply(parsed.status ?? 400, parsed.message ?? 'Invalid webhook.');
      if (parsed.ignore) return reply(200, parsed.ignore);

      if (parsed.action === 'revoke') {
        try {
          await assertReady(env);
          const result = await revokeOrder({
            store: new D1OrderStore(env.DB),
            ...parsed.revocation,
          });
          return reply(200, result.outcome);
        } catch {
          console.error('License revocation failed for payment event:', parsed.eventId ?? parsed.revocation?.orderId);
          return reply(500, 'Revocation pending. Retry webhook.');
        }
      }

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
