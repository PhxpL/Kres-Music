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
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
import { COPY, keyHTML, keyMail } from './emails.mjs';
import { firestoreStore, memoryStore } from './store.mjs';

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

test('email words and layout are the same as in Code.gs', () => {
  const code = readFileSync(new URL('../pro-delivery/Code.gs', import.meta.url), 'utf8');
  const script = vm.createContext({});
  const theirs = vm.runInContext(code + '\n;COPY', script);
  assert.equal(Object.keys(COPY).length, 8);
  assert.equal(JSON.stringify(COPY), JSON.stringify(theirs));
  for (const lang of Object.keys(COPY)) {
    assert.equal(keyHTML('KRES-x', lang), script.keyHTML('KRES-x', lang));
    assert.equal(keyMail('KRES-x', lang, { canReply: true }).text, script.keyText('KRES-x', lang));
    assert.ok(!keyMail('KRES-x', lang).text.includes(COPY[lang].help));
  }
});

/** The parts of Firestore the store uses, kept in a Map that outlives the store. */
function fakeFirestore() {
  const docs = new Map();
  let version = 0;
  const reply = (status, body = {}) => ({ ok: status < 300, status, json: async () => body });
  const fetch = async (address, options = {}) => {
    const url = new URL(address);
    if (url.hostname === 'metadata.google.internal') return reply(200, { access_token: 't', expires_in: 3600 });
    assert.equal(options.headers.Authorization, 'Bearer t');
    const path = url.pathname.split('/documents/')[1];
    const save = (name) => {
      const doc = { name, fields: JSON.parse(options.body).fields, updateTime: String(++version) };
      docs.set(name, doc);
      return reply(200, doc);
    };
    if (options.method === 'POST') {
      const name = path + '/' + url.searchParams.get('documentId');
      return docs.has(name) ? reply(409) : save(name);
    }
    if (options.method === 'PATCH') {
      const wanted = url.searchParams.get('currentDocument.updateTime');
      return wanted && docs.get(path)?.updateTime !== wanted ? reply(400) : save(path);
    }
    if (options.method === 'DELETE') { docs.delete(path); return reply(200); }
    if (!path.includes('/')) {
      return reply(200, { documents: [...docs.values()].filter((d) => d.name.startsWith(path + '/')) });
    }
    return docs.has(path) ? reply(200, docs.get(path)) : reply(404);
  };
  return { docs, fetch };
}

const paidSale = (changes = {}) => ({
  id: 'evt_1', type: 'checkout.session.completed',
  data: { object: { id: 'cs_live_1', payment_status: 'paid', payment_intent: 'pi_1',
    customer_details: { email: 'buyer@example.com' }, ...changes } }
});

function post(handle, event) {
  const body = JSON.stringify(event);
  const now = Math.floor(Date.now() / 1000);
  return handle({ method: 'POST', url: '/webhooks/stripe', headers: { 'stripe-signature': signStripe(body, 's', now) } },
    Buffer.from(body));
}

test('after a restart nothing is sent twice and a refund still revokes', async () => {
  const cloud = fakeFirestore();
  const signingKey = randomBytes(32).toString('base64');
  const sent = [];
  const boot = () => createWebhookHandler({
    signingKey, webhookSecret: 's', sendEmail: async (m) => sent.push(m),
    store: firestoreStore({ projectId: 'p', fetch: cloud.fetch })
  });
  const first = await post(boot(), paidSale());
  assert.equal((await post(boot(), paidSale())).body.duplicate, true);
  assert.equal(sent.length, 1);
  await post(boot(), { id: 'evt_2', type: 'charge.refunded', data: { object: { payment_intent: 'pi_1' } } });
  const list = await boot()({ method: 'GET', url: '/revoked.json', headers: {} }, Buffer.alloc(0));
  assert.deepEqual(list.body.revoked, [first.body.orderNumber]);
  assert.ok(![...cloud.docs.values()].some((d) => /@|KRES-/.test(JSON.stringify(d))));
});

test('a failed email can be tried again, and a send cut off midway is taken over after five minutes', async () => {
  let fail = true;
  const handle = createWebhookHandler({
    signingKey: randomBytes(32).toString('base64'), webhookSecret: 's', store: memoryStore(),
    sendEmail: async () => { if (fail) throw new Error('down'); }
  });
  await assert.rejects(post(handle, paidSale()), /down/);
  fail = false;
  assert.ok((await post(handle, paidSale())).body.orderNumber);

  let time = 1_000_000;
  const cloud = fakeFirestore();
  const store = firestoreStore({ projectId: 'p', fetch: cloud.fetch, now: () => time });
  assert.equal(await store.claimDelivery('cs_1'), 'claimed');
  assert.equal(await store.claimDelivery('cs_1'), 'busy');
  time += 5 * 60 * 1000;
  assert.equal(await store.claimDelivery('cs_1'), 'claimed');
  await store.markSent('cs_1');
  assert.equal(await store.claimDelivery('cs_1'), 'sent');
});

test('no key for a checkout that was not paid for', async () => {
  const sent = [];
  const handle = createWebhookHandler({
    signingKey: randomBytes(32).toString('base64'), webhookSecret: 's', sendEmail: async (m) => sent.push(m)
  });
  await post(handle, paidSale({ payment_status: 'no_payment_required' }));
  assert.equal(sent.length, 0);
});
