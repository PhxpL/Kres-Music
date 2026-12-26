import { createHash, createHmac, createPrivateKey, sign, timingSafeEqual } from 'node:crypto';

export const DEFAULT_PAYMENT_LINK = 'plink_1UqcWSIITYqE7zKpy16tTmOs';
const PKCS8_ED25519_PREFIX = Buffer.from('302e020100300506032b657004220420', 'hex');
const TOLERANCE_SECONDS = 300;

/** Derives an Ed25519 private key from a 32-byte raw seed (same format as Apps Script SIGNING_KEY). */
export function privateKeyFromSeed(seedBase64) {
  const seed = Buffer.from((seedBase64 || '').trim(), 'base64');
  if (seed.length !== 32) {
    throw new Error('SIGNING_KEY must decode to exactly 32 bytes.');
  }
  const key = createPrivateKey({
    key: Buffer.concat([PKCS8_ED25519_PREFIX, seed]),
    format: 'der',
    type: 'pkcs8'
  });
  return { seed, key };
}

/**
 * Generates the deterministic KresMusic Pro key & 64-bit orderNumber matching
 * Scripts/pro-delivery/Code.gs and Sources/RushCore/Pro/ProLicense.swift byte-for-byte.
 */
export function licenseForSession(seedBase64, sessionId) {
  const { seed, key } = privateKeyFromSeed(seedBase64);
  const hash = createHash('sha512')
    .update(seed)
    .update(Buffer.from('KresMusic Pro sale ' + sessionId, 'utf8'))
    .digest();
  const numberBytes = hash.subarray(0, 8);
  const orderNumber = numberBytes.readBigUInt64BE(0).toString();
  const message = Buffer.concat([Buffer.from('KresMusic Pro 1', 'utf8'), numberBytes]);
  const signature = sign(null, message, key);
  const licenseKey = 'KRES-' + Buffer.concat([numberBytes, signature])
    .toString('base64')
    .replace(/\+/g, '-')
    .replace(/\//g, '_');
  return { orderNumber, licenseKey };
}

/** Signs a sorted list of revoked numeric order IDs (no emails or PII). */
export function signRevokedList(seedBase64, orderNumbers, updatedAt = new Date().toISOString()) {
  const { key } = privateKeyFromSeed(seedBase64);
  const uniqueSorted = [...new Set(orderNumbers.map(String))].sort();
  const payload = JSON.stringify({ v: 1, updatedAt, revoked: uniqueSorted });
  const sig = sign(null, Buffer.from('KresMusic Pro revoked 1\n' + payload, 'utf8'), key)
    .toString('base64');
  return { payload, signature: sig, updatedAt, revoked: uniqueSorted };
}

/** Verifies Stripe's `Stripe-Signature` header using HMAC-SHA256 and constant-time comparison. */
export function verifyStripeSignature(rawBody, header, secret, nowSeconds = Math.floor(Date.now() / 1000)) {
  if (!header || !secret) return false;
  const parts = Object.create(null);
  const v1s = [];
  for (const piece of String(header).split(',')) {
    const idx = piece.indexOf('=');
    if (idx <= 0) continue;
    const k = piece.slice(0, idx).trim();
    const v = piece.slice(idx + 1).trim();
    if (k === 'v1') v1s.push(v);
    else parts[k] = v;
  }
  const timestamp = Number(parts.t);
  if (!Number.isFinite(timestamp) || Math.abs(nowSeconds - timestamp) > TOLERANCE_SECONDS) {
    return false;
  }
  if (v1s.length === 0) return false;
  const bodyBuf = Buffer.isBuffer(rawBody) ? rawBody : Buffer.from(String(rawBody), 'utf8');
  const expected = createHmac('sha256', secret)
    .update(parts.t + '.')
    .update(bodyBuf)
    .digest('hex');
  const expectedBuf = Buffer.from(expected, 'hex');
  return v1s.some((candidate) => {
    if (!/^[0-9a-f]{64}$/i.test(candidate)) return false;
    const candidateBuf = Buffer.from(candidate, 'hex');
    return candidateBuf.length === expectedBuf.length && timingSafeEqual(candidateBuf, expectedBuf);
  });
}

export function buyerLang(session) {
  const supported = new Set(['en', 'th', 'ja', 'zh', 'ko', 'de', 'fr', 'es']);
  const locale = String((session && session.locale) || '').toLowerCase().split(/[-_]/)[0];
  if (supported.has(locale)) return locale;
  const country = String(
    (session && session.customer_details && session.customer_details.address && session.customer_details.address.country) || ''
  ).toUpperCase();
  const byCountry = { TH: 'th', JP: 'ja', CN: 'zh', TW: 'zh', HK: 'zh', KR: 'ko', DE: 'de', AT: 'de', FR: 'fr', ES: 'es' };
  return byCountry[country] || 'en';
}

export function createWebhookHandler({
  signingKey,
  webhookSecret,
  paymentLink = DEFAULT_PAYMENT_LINK,
  sendEmail = async () => {},
  recordEvent = async () => {},
  nowSeconds = () => Math.floor(Date.now() / 1000)
}) {
  const deliveredSessions = new Set();
  const processedEvents = new Set();
  const revokedOrders = new Set();
  const orderByPaymentIntent = new Map();

  return async function handle(req, rawBody) {
    const url = new URL(req.url || '/', 'http://localhost');

    if (req.method === 'GET' && url.pathname === '/healthz') {
      return { status: 200, body: { ok: true } };
    }

    if (req.method === 'GET' && url.pathname === '/revoked.json') {
      return { status: 200, body: signRevokedList(signingKey, [...revokedOrders]) };
    }

    if (req.method !== 'POST' || url.pathname !== '/webhooks/stripe') {
      return { status: 404, body: { error: 'Not Found' } };
    }

    const sigHeader = req.headers && (req.headers['stripe-signature'] || req.headers['Stripe-Signature']);
    if (!verifyStripeSignature(rawBody, sigHeader, webhookSecret, nowSeconds())) {
      return { status: 400, body: { error: 'Invalid signature' } };
    }

    let event;
    try {
      event = JSON.parse(Buffer.isBuffer(rawBody) ? rawBody.toString('utf8') : String(rawBody));
    } catch {
      return { status: 400, body: { error: 'Invalid JSON' } };
    }

    if (!event || !event.id || !event.type || !event.data || !event.data.object) {
      return { status: 400, body: { error: 'Malformed event' } };
    }

    if (processedEvents.has(event.id)) {
      return { status: 200, body: { ok: true, duplicate: true } };
    }

    const obj = event.data.object;

    if (event.type === 'checkout.session.completed' || event.type === 'checkout.session.async_payment_succeeded') {
      if (obj.payment_link && obj.payment_link !== paymentLink) {
        processedEvents.add(event.id);
        return { status: 200, body: { ok: true, ignored: 'other_payment_link' } };
      }
      if (obj.payment_status === 'unpaid') {
        processedEvents.add(event.id);
        return { status: 200, body: { ok: true, ignored: 'unpaid' } };
      }
      if (deliveredSessions.has(obj.id)) {
        processedEvents.add(event.id);
        return { status: 200, body: { ok: true, duplicate: true } };
      }
      const email = obj.customer_details && obj.customer_details.email;
      if (!email) {
        return { status: 422, body: { error: 'Missing buyer email' } };
      }
      const { orderNumber, licenseKey } = licenseForSession(signingKey, obj.id);
      const lang = buyerLang(obj);
      await sendEmail({ to: email, licenseKey, orderNumber, lang, sessionId: obj.id });
      deliveredSessions.add(obj.id);
      if (obj.payment_intent) orderByPaymentIntent.set(String(obj.payment_intent), orderNumber);
      await recordEvent({
        type: 'paid',
        eventId: event.id,
        sessionId: obj.id,
        orderNumber,
        email,
        lang,
        amountThb: typeof obj.amount_total === 'number' ? Math.round(obj.amount_total / 100) : null,
        at: new Date().toISOString()
      });
      processedEvents.add(event.id);
      return { status: 200, body: { ok: true, orderNumber } };
    }

    if (event.type === 'charge.refunded' || event.type === 'charge.dispute.created') {
      const pi = obj.payment_intent ? String(obj.payment_intent) : '';
      const ord = (obj.metadata && obj.metadata.orderNumber) || (pi && orderByPaymentIntent.get(pi)) || null;
      if (ord) {
        revokedOrders.add(String(ord));
      }
      await recordEvent({
        type: event.type === 'charge.refunded' ? 'refunded' : 'disputed',
        eventId: event.id,
        paymentIntent: pi || null,
        orderNumber: ord,
        at: new Date().toISOString()
      });
      processedEvents.add(event.id);
      return { status: 200, body: { ok: true, revoked: Boolean(ord) } };
    }

    processedEvents.add(event.id);
    return { status: 200, body: { ok: true, ignored: event.type } };
  };
}
