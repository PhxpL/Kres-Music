import assert from 'node:assert/strict';
import { createHmac, createPublicKey, randomBytes, verify } from 'node:crypto';
import { test } from 'node:test';
import {
  createWebhookHandler,
  DEFAULT_PAYMENT_LINK,
  licenseForSession,
  privateKeyFromSeed,
  signRevokedList,
  verifyStripeSignature
} from './lib.mjs';

function signStripe(rawBody, secret, timestamp) {
  const sig = createHmac('sha256', secret).update(`${timestamp}.${rawBody}`).digest('hex');
  return `t=${timestamp},v1=${sig}`;
}

test('verifyStripeSignature accepts valid header and rejects tampered or expired payloads', () => {
  const secret = 'whsec_test_123';
  const body = JSON.stringify({ id: 'evt_1' });
  const now = 1_700_000_000;
  assert.equal(verifyStripeSignature(body, signStripe(body, secret, now), secret, now), true);
  assert.equal(verifyStripeSignature(body + ' ', signStripe(body, secret, now), secret, now), false);
  assert.equal(verifyStripeSignature(body, signStripe(body, secret, now - 301), secret, now), false);
  assert.equal(verifyStripeSignature(body, 't=bad,v1=00', secret, now), false);
});

test('licenseForSession produces valid Ed25519 KRES- keys matching ProLicense.swift', () => {
  const seed = randomBytes(32).toString('base64');
  const { orderNumber, licenseKey } = licenseForSession(seed, 'cs_live_test123456');
  assert.ok(licenseKey.startsWith('KRES-'));
  const raw = Buffer.from(licenseKey.slice(5).replace(/-/g, '+').replace(/_/g, '/'), 'base64');
  assert.equal(raw.length, 72);
  const numberBytes = raw.subarray(0, 8);
  const sig = raw.subarray(8);
  assert.equal(numberBytes.readBigUInt64BE(0).toString(), orderNumber);
  const { key } = privateKeyFromSeed(seed);
  const pub = createPublicKey(key);
  assert.equal(verify(null, Buffer.concat([Buffer.from('KresMusic Pro 1'), numberBytes]), pub, sig), true);
});

test('webhook delivers paid session once, handles PromptPay async payment, and revokes on refund', async () => {
  const seed = randomBytes(32).toString('base64');
  const secret = 'whsec_test_secret';
  const now = 1_700_000_000;
  const sent = [];
  const events = [];
  const handle = createWebhookHandler({
    signingKey: seed,
    webhookSecret: secret,
    sendEmail: async (m) => sent.push(m),
    recordEvent: async (e) => events.push(e),
    nowSeconds: () => now
  });

  const health = await handle({ method: 'GET', url: '/healthz', headers: {} }, Buffer.alloc(0));
  assert.equal(health.status, 200);

  const paidEvent = JSON.stringify({
    id: 'evt_paid_1',
    type: 'checkout.session.async_payment_succeeded',
    data: {
      object: {
        id: 'cs_live_promptpay_1',
        payment_link: DEFAULT_PAYMENT_LINK,
        payment_status: 'paid',
        payment_intent: 'pi_123',
        amount_total: 17900,
        locale: 'th',
        customer_details: { email: 'buyer@example.com' }
      }
    }
  });
  const res1 = await handle(
    { method: 'POST', url: '/webhooks/stripe', headers: { 'stripe-signature': signStripe(paidEvent, secret, now) } },
    Buffer.from(paidEvent)
  );
  assert.equal(res1.status, 200);
  assert.equal(sent.length, 1);
  assert.equal(sent[0].lang, 'th');

  // Duplicate event is ignored cleanly.
  const dup = await handle(
    { method: 'POST', url: '/webhooks/stripe', headers: { 'stripe-signature': signStripe(paidEvent, secret, now) } },
    Buffer.from(paidEvent)
  );
  assert.equal(dup.body.duplicate, true);
  assert.equal(sent.length, 1);

  // Refund adds orderNumber to signed revoked.json.
  const refundEvent = JSON.stringify({
    id: 'evt_ref_1',
    type: 'charge.refunded',
    data: { object: { payment_intent: 'pi_123' } }
  });
  const resRef = await handle(
    { method: 'POST', url: '/webhooks/stripe', headers: { 'stripe-signature': signStripe(refundEvent, secret, now) } },
    Buffer.from(refundEvent)
  );
  assert.equal(resRef.body.revoked, true);

  const rev = await handle({ method: 'GET', url: '/revoked.json', headers: {} }, Buffer.alloc(0));
  assert.deepEqual(rev.body.revoked, [res1.body.orderNumber]);
  const { key } = privateKeyFromSeed(seed);
  const pub = createPublicKey(key);
  assert.equal(
    verify(null, Buffer.from('KresMusic Pro revoked 1\n' + rev.body.payload), pub, Buffer.from(rev.body.signature, 'base64')),
    true
  );
  assert.equal(events.length, 2);
});

test('signRevokedList deduplicates and sorts order IDs with no PII', () => {
  const seed = randomBytes(32).toString('base64');
  const out = signRevokedList(seed, ['200', '100', '200'], '2026-12-26T00:00:00Z');
  assert.deepEqual(out.revoked, ['100', '200']);
  assert.ok(!out.payload.includes('@'));
});
