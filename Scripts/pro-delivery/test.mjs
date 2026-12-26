// Runs Code.gs with stand-ins for Google's services: node --test Scripts/pro-delivery/test.mjs
import assert from 'node:assert/strict';
import { createHash, createPrivateKey, createPublicKey, randomBytes, randomUUID, sign, verify } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import vm from 'node:vm';

const code = readFileSync(new URL('Code.gs', import.meta.url), 'utf8');
const LINK = 'plink_1UqcWSIITYqE7zKpy16tTmOs';
const signed = (buffer) => [...new Int8Array(buffer)];

function nodeKey(seed) {
  const key = createPrivateKey({
    key: Buffer.concat([Buffer.from('302e020100300506032b657004220420', 'hex'), seed]), format: 'der', type: 'pkcs8'
  });
  return { key, raw: createPublicKey(key).export({ format: 'der', type: 'spki' }).subarray(-32) };
}

function sale(id, changes = {}) {
  return {
    id: 'cs_live_' + id.padEnd(12, 'x'), status: 'complete', payment_status: 'paid', payment_link: LINK,
    customer_details: { email: id + '@example.com' }, ...changes
  };
}

function start({ sessions = [], pageSize = 100, seed = randomBytes(32), stripeKey = 'rk_live_x', spreadsheetApp } = {}) {
  const properties = { STRIPE_KEY: stripeKey, ...(seed && { SIGNING_KEY: seed.toString('base64') }) };
  const mails = [], triggers = [], state = { mailFails: () => false };
  const context = vm.createContext({
    ...(spreadsheetApp ? { SpreadsheetApp: spreadsheetApp } : {}),
    console: { log() {}, error() {} },
    PropertiesService: { getScriptProperties: () => ({
      getProperty: (name) => properties[name] ?? null, getProperties: () => ({ ...properties }),
      setProperty: (name, value) => { properties[name] = value; }, deleteProperty: (name) => { delete properties[name]; }
    }) },
    LockService: { getScriptLock: () => ({ waitLock() {}, releaseLock() {} }) },
    MailApp: { sendEmail: (mail) => { if (state.mailFails(mail)) throw new Error('quota'); mails.push(mail); } },
    Session: { getEffectiveUser: () => ({ getEmail: () => 'owner@example.com' }) },
    ScriptApp: {
      getProjectTriggers: () => [...triggers], deleteTrigger: (trigger) => triggers.splice(triggers.indexOf(trigger), 1),
      newTrigger: (name) => ({ timeBased: () => ({ everyMinutes: (minutes) => ({
        create: () => triggers.push({ getHandlerFunction: () => name, minutes })
      }) }) })
    },
    HtmlService: { createHtmlOutput: (html) => ({ html, setTitle() { return this; }, addMetaTag() { return this; } }) },
    ContentService: { MimeType: { JSON: 'application/json' }, createTextOutput: (text) => ({ text, setMimeType() { return this; } }) },
    Utilities: {
      getUuid: () => randomUUID(),
      DigestAlgorithm: { SHA_512: 'sha512' },
      computeDigest: (name, data) => signed(createHash(name).update(Int8Array.from(data)).digest()),
      base64Encode: (data) => Buffer.from(Int8Array.from(data).buffer).toString('base64'),
      base64Decode: (string) => signed(Buffer.from(string, 'base64')),
      newBlob: (string) => ({ getBytes: () => signed(Buffer.from(string)) })
    },
    UrlFetchApp: { fetch: (address, options) => {
      assert.equal(options.headers.Authorization, 'Bearer ' + stripeKey);
      const url = new URL(address), reply = (status, body) => ({
        getResponseCode: () => status, getContentText: () => JSON.stringify(body)
      });
      const id = url.pathname.split('/')[4];
      if (id) {
        const found = sessions.find((session) => session.id === id);
        return found ? reply(200, found) : reply(404, { error: { message: 'No such session' } });
      }
      assert.equal(url.searchParams.get('payment_link'), LINK);
      assert.ok(Number(url.searchParams.get('created[gte]')) > 0);
      const mine = sessions.filter((session) => session.payment_link === LINK && session.status === 'complete');
      const from = mine.findIndex((session) => session.id === url.searchParams.get('starting_after')) + 1;
      return reply(200, { data: mine.slice(from, from + pageSize), has_more: from + pageSize < mine.length });
    } }
  });
  vm.runInContext(code, context);
  return { app: context, mails, triggers, properties, state, seed };
}

/** What ProLicense.swift does with a key. */
function opens(key, publicKey) {
  if (!key.startsWith('KRES-')) return false;
  const data = Buffer.from(key.slice(5), 'base64url');
  return data.length === 72 &&
    verify(null, Buffer.concat([Buffer.from('KresMusic Pro 1'), data.subarray(0, 8)]), publicKey, data.subarray(8));
}

const keyIn = (string) => string.match(/KRES-[A-Za-z0-9_-]+/)?.[0];

test('no number is written like 2n, which the Apps Script editor refuses', () => {
  assert.doesNotMatch(code.replace(/\/\/.*/g, ''), /\b\d+n\b/);
});

test('signatures and public keys are the same as those of Node', () => {
  const { app } = start();
  for (let i = 0; i < 50; i++) {
    const seed = randomBytes(32), message = randomBytes(i), { key, raw } = nodeKey(seed);
    assert.deepEqual(Buffer.from(app.ed25519PublicKey([...seed])), raw);
    assert.deepEqual(Buffer.from(app.ed25519Sign([...seed], [...message])), sign(null, message, key));
  }
});

test('every paid sale gets one email with its own key, on every page of the list', () => {
  const sessions = ['a', 'b', 'c', 'd', 'e'].map((id) => sale(id));
  const { app, mails, seed } = start({ sessions, pageSize: 2 });
  app.deliverAll();
  app.deliverAll();
  assert.deepEqual(mails.map((mail) => mail.to), sessions.map((session) => session.customer_details.email));
  const keys = mails.map((mail) => keyIn(mail.body));
  assert.equal(new Set(keys).size, 5);
  const { key } = nodeKey(seed);
  for (const [i, text] of keys.entries()) {
    assert.ok(opens(text, createPublicKey(key)));
    assert.equal(keyIn(mails[i].htmlBody), text);
  }
});

test('nothing is sent before the money is there', () => {
  const slow = sale('slow', { payment_status: 'unpaid' });
  const { app, mails } = start({ sessions: [slow, sale('open', { status: 'open', payment_status: 'unpaid' })] });
  app.deliverAll();
  assert.equal(keyIn(app.doGet({ parameter: { session: slow.id } }).html), undefined);
  assert.equal(mails.length, 0);
  slow.payment_status = 'paid';
  app.deliverAll();
  assert.equal(mails.length, 1);
});

test('the page shows the key that is in the email, and does not send it twice', () => {
  const paid = sale('page');
  const { app, mails } = start({ sessions: [paid] });
  const shown = keyIn(app.doGet({ parameter: { session: paid.id } }).html);
  app.doGet({ parameter: { session: paid.id } });
  app.deliverAll();
  assert.equal(mails.length, 1);
  assert.equal(keyIn(mails[0].body), shown);
});

test('the page gives nothing for other sales, made-up numbers or no number', () => {
  const other = sale('other', { payment_link: 'plink_other' });
  const { app, mails } = start({ sessions: [other] });
  for (const event of [undefined, {}, { parameter: {} }, { parameter: { session: other.id } },
    { parameter: { session: 'cs_live_madeupnumber' } }, { parameter: { session: '../customers' } }]) {
    assert.equal(keyIn(app.doGet(event).html), undefined);
  }
  assert.equal(mails.length, 0);
});

test('a failed email is reported, tried again, and holds up nobody else', () => {
  const sessions = [sale('first'), sale('second')];
  const { app, mails, state } = start({ sessions });
  state.mailFails = (mail) => mail.to.startsWith('first');
  assert.throws(() => app.deliverAll(), /quota/);
  assert.deepEqual(mails.map((mail) => mail.to), ['second@example.com']);
  assert.ok(keyIn(app.doGet({ parameter: { session: sessions[0].id } }).html));
  state.mailFails = () => false;
  app.deliverAll();
  assert.equal(mails.length, 2);
});

test('sales are forgotten only after Stripe no longer lists them', () => {
  const { app, properties } = start();
  properties.sent_old = String(Date.now() - 46 * 86400000);
  properties.sent_new = String(Date.now() - 31 * 86400000);
  app.deliverAll();
  assert.equal(properties.sent_old, undefined);
  assert.ok(properties.sent_new && properties.STRIPE_KEY && properties.SIGNING_KEY);
});

test('setup starts one timer and sends the owner a sample that opens nothing', () => {
  const { app, mails, triggers, seed } = start();
  app.setup();
  app.setup();
  assert.equal(triggers.length, 1);
  assert.equal(mails[0].to, 'owner@example.com');
  assert.equal(opens(keyIn(mails[0].body), createPublicKey(nodeKey(seed).key)), false);
});

test('setup makes the signing key once, and buyers get keys made with it', () => {
  const { app, mails, properties } = start({ seed: null, sessions: [sale('buyer')] });
  app.setup();
  const made = properties.SIGNING_KEY;
  assert.equal(Buffer.from(made, 'base64').length, 32);
  app.setup();
  assert.equal(properties.SIGNING_KEY, made);
  app.deliverAll();
  assert.ok(opens(keyIn(mails.at(-1).body), createPublicKey(nodeKey(Buffer.from(made, 'base64')).key)));
  assert.notEqual(start({ seed: null }).properties.SIGNING_KEY, made);
});

test('setup refuses a Stripe key with full access and a damaged signing key', () => {
  assert.throws(() => start({ stripeKey: 'sk_live_x' }).app.setup(), /restricted/);
  assert.throws(() => start({ seed: randomBytes(20) }).app.setup(), /SIGNING_KEY/);
});

test('emails and post-payment pages follow the buyer locale with safe fallbacks', () => {
  const sessions = [
    { ...sale('thai'), locale: 'th' },
    { ...sale('japanese'), locale: 'ja' },
    { ...sale('german'), locale: 'de-DE' },
    { ...sale('thai-country'), customer_details: { email: 'thai-country@example.com', address: { country: 'TH' } } },
    { ...sale('fallback'), locale: 'pt-BR' }
  ];
  const { app, mails } = start({ sessions });
  app.deliverAll();
  const byTo = Object.fromEntries(mails.map((m) => [m.to, m]));
  assert.match(byTo['thai@example.com'].subject, /คีย์/);
  assert.match(byTo['japanese@example.com'].subject, /ライセンスキー/);
  assert.match(byTo['german@example.com'].subject, /Schlüssel/);
  assert.match(byTo['thai-country@example.com'].subject, /คีย์/);
  assert.equal(byTo['fallback@example.com'].subject, 'Your KresMusic Pro key');
  const page = app.doGet({ parameter: { session: sessions[1].id } });
  assert.match(page.html, /lang="ja"/);
  assert.match(page.html, /ご購入/);
});

test('listIssuedKeys records buyer email, language, sentAt, and viewedAt without storing the raw key', () => {
  const sessions = [sale('tracked')];
  const { app, properties } = start({ sessions });
  app.deliverAll();
  app.doGet({ parameter: { session: sessions[0].id } });
  const rows = app.listIssuedKeys();
  assert.equal(rows.length, 1);
  assert.equal(rows[0].email, 'tracked@example.com');
  assert.ok(rows[0].sentAt && rows[0].viewedAt);
  assert.ok(!properties['log_' + sessions[0].id].includes('KRES-'));
});

test('activation ping (?activate=<orderNumber>) marks the matching email as activated without storing the raw key', () => {
  const sessions = [sale('buyer')];
  const { app, mails, properties } = start({ sessions });
  app.deliverAll();
  const key = keyIn(mails[0].body);
  const raw = Buffer.from(key.slice(5).replace(/-/g, '+').replace(/_/g, '/'), 'base64');
  const ord = raw.subarray(0, 8).readBigUInt64BE(0).toString();
  const reply = app.doGet({ parameter: { activate: ord } });
  assert.deepEqual(JSON.parse(reply.text), { ok: true });
  const rows = app.listIssuedKeys();
  assert.equal(rows.length, 1);
  assert.equal(rows[0].email, 'buyer@example.com');
  assert.ok(rows[0].activatedAt);
  assert.equal(rows[0].activations, 1);
  assert.ok(!Object.values(properties).some((v) => String(v).includes('KRES-')));
  const unknown = app.doGet({ parameter: { activate: '999999999' } });
  assert.deepEqual(JSON.parse(unknown.text), { ok: false });
});

test('forgetOldSales removes expired sent_, log_, and ord_ entries while keeping recent ones', () => {
  const { app, properties } = start({ sessions: [] });
  const oldTs = Date.now() - 60 * 86400000;
  const recentTs = Date.now() - 5 * 86400000;
  properties['sent_old'] = String(oldTs);
  properties['log_old'] = JSON.stringify({ sessionId: 'old', orderNumber: '111', updatedAt: oldTs });
  properties['ord_111'] = 'old';
  properties['sent_new'] = String(recentTs);
  properties['log_new'] = JSON.stringify({ sessionId: 'new', orderNumber: '222', updatedAt: recentTs });
  properties['ord_222'] = 'new';
  app.forgetOldSales();
  assert.equal(properties['sent_old'], undefined);
  assert.equal(properties['log_old'], undefined);
  assert.equal(properties['ord_111'], undefined);
  assert.ok(properties['sent_new']);
  assert.ok(properties['log_new']);
  assert.ok(properties['ord_222']);
});

test('syncOrderToSheet writes and updates rows when LOG_SHEET_ID is configured', () => {
  const rows = [['orderNumber', 'sessionId', 'email', 'lang', 'amountThb', 'status', 'sentAt', 'viewedAt', 'firstActivatedAt', 'activations']];
  // Like Sheets: digits become a number (long ones lose precision), a leading ' keeps text.
  const typed = (v) => typeof v !== 'string' ? v : v.startsWith("'") ? v.slice(1) : /^\d+$/.test(v) ? Number(v) : v;
  const fakeSheet = {
    getLastRow: () => rows.length,
    appendRow: (r) => rows.push(r.map(typed)),
    getRange: (r, c, numRows, numCols) => ({
      getValues: () => rows.slice(r - 1, r - 1 + numRows).map((row) => row.slice(c - 1, c - 1 + numCols)),
      setValues: (vals) => {
        for (let i = 0; i < vals.length; i++) {
          rows[r - 1 + i] = vals[i].map(typed);
        }
      },
      createTextFinder: (wanted) => ({ matchEntireCell: () => ({ findNext: () => {
        const i = rows.slice(r - 1, r - 1 + numRows).findIndex((row) => String(row[c - 1]) === wanted);
        return i < 0 ? null : { getRow: () => r + i };
      } }) })
    })
  };
  const spreadsheetApp = {
    openById: (id) => {
      assert.equal(id, 'test-sheet-id');
      return { getSheetByName: (name) => (name === 'Orders' ? fakeSheet : null), getSheets: () => [fakeSheet] };
    }
  };
  const { app, properties } = start({ sessions: [], spreadsheetApp });
  properties['LOG_SHEET_ID'] = 'test-sheet-id';
  app.syncOrderToSheet({ orderNumber: '42', sessionId: 'cs_live_1', email: 'a@example.com', lang: 'th', sentAt: '2026-12-26T00:00:00Z', activations: 0 }, { amount_total: 17900, payment_status: 'paid' });
  assert.equal(rows.length, 2);
  assert.equal(rows[1][0], '42');
  assert.equal(rows[1][4], 179);
  app.syncOrderToSheet({ orderNumber: '42', sessionId: 'cs_live_1', email: 'a@example.com', lang: 'th', sentAt: '2026-12-26T00:00:00Z', firstActivatedAt: '2026-12-26T01:00:00Z', activations: 1 }, null);
  assert.equal(rows.length, 2);
  assert.equal(rows[1][9], 1);
  const long = { orderNumber: '12345678901234567890', sessionId: 'cs_live_2', amountThb: 179 };
  app.syncOrderToSheet(long, null);
  app.syncOrderToSheet(long, null);
  assert.equal(rows.length, 3);
  assert.equal(rows[2][0], long.orderNumber);
  assert.equal(rows[2][4], 179);
});

test('only a paid sale gets a key, not a free checkout', () => {
  const { app, mails } = start({ sessions: [sale('free', { payment_status: 'no_payment_required' })] });
  app.deliverAll();
  assert.equal(mails.length, 0);
});
