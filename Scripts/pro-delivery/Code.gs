// Sends the key of KresMusic Pro to everyone who paid. It runs in the owner's Google account as an Apps Script.
// How to set it up: README.md in this folder.
//
// A buyer gets the key twice: on the page Stripe opens after the payment (doGet), and by email. A timer looks for
// payments every five minutes, for buyers who closed that page or whose bank was slow.
//
// Two secrets are in Project Settings > Script Properties, never in this file:
//   STRIPE_KEY   a restricted key (rk_live_...) that can only read Checkout Sessions. The owner adds it.
//   SIGNING_KEY  makes the buyers' keys. setup() makes it once. If it changes, new keys no longer open the app.

const PAYMENT_LINK = 'plink_1UqcWSIITYqE7zKpy16tTmOs';
const DAYS_TO_LOOK_BACK = 30;
const DAYS_TO_REMEMBER = 45;

/** Run this once by hand. It checks the Stripe key, makes the signing key, starts the timer and emails you a sample. */
function setup() {
  paidSessions();
  makePrivateKey();
  const publicKey = toBase64(ed25519PublicKey(privateKey()));
  ScriptApp.getProjectTriggers()
    .filter((trigger) => trigger.getHandlerFunction() === 'deliverAll')
    .forEach((trigger) => ScriptApp.deleteTrigger(trigger));
  ScriptApp.newTrigger('deliverAll').timeBased().everyMinutes(5).create();
  sendKey(Session.getEffectiveUser().getEmail(), 'KRES-THIS-IS-A-SAMPLE-AND-OPENS-NOTHING');
  console.log('Ready. Public key, for publicKey in ProAccess.swift: ' + publicKey);
}

/** The timer runs this. One failed email does not stop the others; Google tells the owner about the failure. */
function deliverAll() {
  const failures = [];
  paidSessions().forEach((session) => {
    try {
      deliver(session);
    } catch (error) {
      failures.push(session.id + ': ' + error.message);
    }
  });
  forgetOldSales();
  if (failures.length) throw new Error('Not delivered, will be tried again:\n' + failures.join('\n'));
}

/** The page after the payment: .../exec?session={CHECKOUT_SESSION_ID}
 *  Activation ping from the app: .../exec?activate={ORDER_NUMBER} */
function doGet(event) {
  const activate = String((event && event.parameter && event.parameter.activate) || '');
  if (/^\d{1,20}$/.test(activate)) return jsonReply({ ok: recordActivation(activate) });
  const id = String((event && event.parameter && event.parameter.session) || '');
  if (!/^cs_(live|test)_[A-Za-z0-9]{10,200}$/.test(id)) return page(NOT_FOUND);
  let session;
  try {
    session = stripe('checkout/sessions/' + id);
  } catch (error) {
    console.error(error.message);
    return page(NOT_FOUND);
  }
  if (session.payment_link !== PAYMENT_LINK) return page(NOT_FOUND);
  if (!isPaid(session)) return page(WAITING);
  try {
    deliver(session);
  } catch (error) {
    // The key is on the page all the same, and the timer tries the email again.
    console.error(error.message);
  }
  recordLog(session, { viewedAt: new Date().toISOString() });
  return page(keyHTML(keyFor(session.id), buyerLang(session)), buyerLang(session));
}

// Sales

function isPaid(session) {
  return session.status === 'complete' && session.payment_status === 'paid';
}

function paidSessions() {
  const since = Math.floor(Date.now() / 1000) - DAYS_TO_LOOK_BACK * 86400;
  const sessions = [];
  let after = '';
  for (;;) {
    const list = stripe('checkout/sessions?limit=100&status=complete&payment_link=' + PAYMENT_LINK +
      '&created%5Bgte%5D=' + since + (after && '&starting_after=' + after));
    sessions.push(...list.data);
    if (!list.has_more) return sessions.filter(isPaid);
    after = list.data[list.data.length - 1].id;
  }
}

/** Emails the key of a sale, once. */
function deliver(session) {
  const sales = PropertiesService.getScriptProperties();
  const name = 'sent_' + session.id;
  if (sales.getProperty(name)) return;
  const lock = LockService.getScriptLock();
  lock.waitLock(30000);
  try {
    if (sales.getProperty(name)) return;
    const email = session.customer_details && session.customer_details.email;
    if (!email) throw new Error('The sale has no email address.');
    sendKey(email, keyFor(session.id), buyerLang(session));
    sales.setProperty(name, String(Date.now()));
    recordLogUnlocked(session, { sentAt: new Date().toISOString() });
  } finally {
    lock.releaseLock();
  }
}

/** Numeric order ID matching ProLicense.number in the Swift app (8-byte big-endian unsigned int). */
function orderNumber(sessionID) {
  const bytes8 = sha512(privateKey(), text('KresMusic Pro sale ' + sessionID)).slice(0, 8);
  return bytes8.reduce((n, b) => (n << BigInt(8)) | BigInt(b), ZERO).toString();
}

/** Saves a minimal delivery/view/activation record (never stores the raw license key). Caller must hold script lock. */
function recordLogUnlocked(session, update) {
  try {
    const store = PropertiesService.getScriptProperties();
    const key = 'log_' + session.id;
    const prev = JSON.parse(store.getProperty(key) || '{}');
    const email = (session.customer_details && session.customer_details.email) || prev.email || '';
    const ord = prev.orderNumber || orderNumber(session.id);
    const next = Object.assign({}, prev, update, {
      sessionId: session.id,
      orderNumber: ord,
      email: email,
      lang: buyerLang(session),
      amountThb: typeof session.amount_total === 'number' ? Math.round(session.amount_total / 100) : prev.amountThb,
      updatedAt: Date.now()
    });
    store.setProperty(key, JSON.stringify(next));
    store.setProperty('ord_' + ord, session.id);
    syncOrderToSheet(next, session);
  } catch (error) {
    console.error('log failed: ' + error.message);
  }
}

/** Optional Google Sheet mirror (set LOG_SHEET_ID in Script Properties). Keeps full history beyond 500 KB PropertiesService cap. */
function syncOrderToSheet(entry, session) {
  if (typeof SpreadsheetApp === 'undefined') return;
  try {
    const sheetId = PropertiesService.getScriptProperties().getProperty('LOG_SHEET_ID');
    if (!sheetId) return;
    const ss = SpreadsheetApp.openById(sheetId);
    const sheet = ss.getSheetByName('Orders') || ss.getSheets()[0];
    const header = ['orderNumber', 'sessionId', 'email', 'lang', 'amountThb', 'status', 'sentAt', 'viewedAt', 'firstActivatedAt', 'activations'];
    if (sheet.getLastRow() === 0) {
      sheet.appendRow(header);
    }
    const amount = session && typeof session.amount_total === 'number'
      ? Math.round(session.amount_total / 100)
      : (entry.amountThb || '');
    const status = entry.status || (session && session.payment_status === 'paid' ? 'paid' : 'paid');
    const rowValues = [
      // The apostrophe keeps the number as text. Sheets would round a 64-bit number.
      entry.orderNumber ? "'" + entry.orderNumber : '',
      String(entry.sessionId || ''),
      String(entry.email || ''),
      String(entry.lang || 'en'),
      amount,
      status,
      String(entry.sentAt || ''),
      String(entry.viewedAt || ''),
      String(entry.firstActivatedAt || entry.activatedAt || ''),
      Number(entry.activations || 0)
    ];
    const lastRow = sheet.getLastRow();
    // Sheets searches column B itself, so the whole column is not read into the script.
    const found = lastRow >= 2 && entry.sessionId &&
      sheet.getRange(2, 2, lastRow - 1, 1).createTextFinder(String(entry.sessionId)).matchEntireCell(true).findNext();
    if (found) {
      sheet.getRange(found.getRow(), 1, 1, header.length).setValues([rowValues]);
      return;
    }
    sheet.appendRow(rowValues);
  } catch (error) {
    console.error('sheet log failed: ' + error.message);
  }
}

/** Saves a minimal delivery/view/activation record under the script lock. */
function recordLog(session, update) {
  const lock = LockService.getScriptLock();
  lock.waitLock(10000);
  try {
    recordLogUnlocked(session, update);
  } finally {
    lock.releaseLock();
  }
}

/** Marks an order as activated when the app sends its numeric order ID after Unlock succeeds. */
function recordActivation(ord) {
  const lock = LockService.getScriptLock();
  lock.waitLock(10000);
  try {
    const store = PropertiesService.getScriptProperties();
    const sessionId = store.getProperty('ord_' + ord);
    if (!sessionId) return false;
    const key = 'log_' + sessionId;
    const prev = JSON.parse(store.getProperty(key) || '{}');
    const nowIso = new Date().toISOString();
    const next = Object.assign({}, prev, {
      firstActivatedAt: prev.firstActivatedAt || prev.activatedAt || nowIso,
      activatedAt: nowIso,
      activations: (prev.activations || 0) + 1,
      updatedAt: Date.now()
    });
    store.setProperty(key, JSON.stringify(next));
    syncOrderToSheet(next, null);
    return true;
  } catch (error) {
    console.error('activation log failed: ' + error.message);
    return false;
  } finally {
    lock.releaseLock();
  }
}

function jsonReply(obj) {
  const text = JSON.stringify(obj);
  if (typeof ContentService !== 'undefined') {
    return ContentService.createTextOutput(text).setMimeType(ContentService.MimeType.JSON);
  }
  return page(text);
}

/** Run from the Apps Script editor to inspect which emails received, opened, or activated a key. */
function listIssuedKeys() {
  const all = PropertiesService.getScriptProperties().getProperties();
  const rows = Object.keys(all)
    .filter((k) => k.startsWith('log_'))
    .map((k) => {
      try { return JSON.parse(all[k]); } catch (_) { return null; }
    })
    .filter(Boolean)
    .sort((a, b) => String(b.activatedAt || b.sentAt || b.viewedAt || '').localeCompare(String(a.activatedAt || a.sentAt || a.viewedAt || '')));
  rows.forEach((r) => {
    console.log([
      r.email || '-',
      r.lang || 'en',
      'sent=' + (r.sentAt || '-'),
      'viewed=' + (r.viewedAt || '-'),
      'activated=' + (r.activatedAt || '-') + (r.activations ? ' (x' + r.activations + ')' : ''),
      r.sessionId
    ].join(' | '));
  });
  return rows;
}

function forgetOldSales() {
  const sales = PropertiesService.getScriptProperties();
  const all = sales.getProperties();
  const oldest = Date.now() - DAYS_TO_REMEMBER * 86400000;
  Object.keys(all).forEach((name) => {
    if (name.startsWith('sent_') && Number(all[name]) < oldest) {
      sales.deleteProperty(name);
    } else if (name.startsWith('log_')) {
      try {
        const entry = JSON.parse(all[name] || '{}');
        const ts = entry.updatedAt || Date.parse(entry.activatedAt || entry.sentAt || entry.viewedAt || '') || 0;
        if (ts > 0 && ts < oldest) {
          if (entry.orderNumber) sales.deleteProperty('ord_' + entry.orderNumber);
          sales.deleteProperty(name);
        }
      } catch (_) {}
    }
  });
}

function stripe(path) {
  const key = secret('STRIPE_KEY');
  if (!key.startsWith('rk_')) throw new Error('STRIPE_KEY must be a restricted key. It starts with rk_.');
  const answer = UrlFetchApp.fetch('https://api.stripe.com/v1/' + path, {
    headers: { Authorization: 'Bearer ' + key },
    muteHttpExceptions: true
  });
  const body = JSON.parse(answer.getContentText());
  if (answer.getResponseCode() !== 200) {
    throw new Error('Stripe ' + answer.getResponseCode() + ': ' + ((body.error && body.error.message) || 'no reason given'));
  }
  return body;
}

function secret(name) {
  const value = (PropertiesService.getScriptProperties().getProperty(name) || '').trim();
  if (!value) throw new Error(name + ' is missing in Project Settings > Script Properties. Run setup first.');
  return value;
}

// Keys, in the shape ProLicense.swift reads

/** Never replaces a key that is there, because the app knows only that one. */
function makePrivateKey() {
  const settings = PropertiesService.getScriptProperties();
  if (settings.getProperty('SIGNING_KEY')) return;
  // Each getUuid() has 122 random bits from Java's secure generator.
  const random = Array.from({ length: 8 }, () => Utilities.getUuid()).join('');
  settings.setProperty('SIGNING_KEY', toBase64(sha512(text(random)).slice(0, 32)));
}

function privateKey() {
  const seed = bytes(Utilities.base64Decode(secret('SIGNING_KEY')));
  if (seed.length !== 32) throw new Error('SIGNING_KEY is damaged. Put back your copy of it.');
  return seed;
}

/** One sale always gets the same key, so nothing has to be stored to send it again. */
function keyFor(sessionID) {
  const seed = privateKey();
  const number = sha512(seed, text('KresMusic Pro sale ' + sessionID)).slice(0, 8);
  const signature = ed25519Sign(seed, [...text('KresMusic Pro 1'), ...number]);
  return 'KRES-' + toBase64([...number, ...signature]).replace(/\+/g, '-').replace(/\//g, '_');
}

function text(string) {
  return bytes(Utilities.newBlob(string).getBytes());
}

/** Apps Script counts bytes from -128 to 127. */
function bytes(signed) {
  return Array.from(signed, (byte) => byte & 255);
}

function toBase64(unsigned) {
  return Utilities.base64Encode(unsigned.map((byte) => (byte << 24) >> 24));
}

function sha512(...parts) {
  const all = [].concat(...parts).map((byte) => (byte << 24) >> 24);
  return bytes(Utilities.computeDigest(Utilities.DigestAlgorithm.SHA_512, all));
}

// Ed25519 signatures (RFC 8032). Apps Script has none of its own,
// and its editor does not know numbers like 2n.

const ZERO = BigInt(0), ONE = BigInt(1), TWO = BigInt(2);
const P = TWO ** BigInt(255) - BigInt(19);
const ORDER = TWO ** BigInt(252) + BigInt('27742317777372353535851937790883648493');
const D = mod(BigInt(-121665) * power(BigInt('121666'), P - TWO));
const BASE = (() => {
  const x = BigInt('15112221349535400772501151409588531511454012693041857206046113283949847762202');
  const y = BigInt('46316835694926478169428394003475163141307993866256225615783033603165251855960');
  return [x, y, ONE, mod(x * y)];
})();

function mod(a, m = P) {
  const rest = a % m;
  return rest < ZERO ? rest + m : rest;
}

function power(base, exponent) {
  let result = ONE;
  for (let b = mod(base), e = exponent; e > ZERO; e >>= ONE, b = mod(b * b)) if (e & ONE) result = mod(result * b);
  return result;
}

function addPoints([x1, y1, z1, t1], [x2, y2, z2, t2]) {
  const a = mod((y1 - x1) * (y2 - x2)), b = mod((y1 + x1) * (y2 + x2));
  const c = mod(TWO * t1 * t2 * D), d = mod(TWO * z1 * z2);
  const e = b - a, f = d - c, g = d + c, h = b + a;
  return [mod(e * f), mod(g * h), mod(f * g), mod(e * h)];
}

function encodedMultiple(scalar) {
  let sum = [ZERO, ONE, ONE, ZERO];
  for (let point = BASE, s = scalar; s > ZERO; s >>= ONE, point = addPoints(point, point)) if (s & ONE) sum = addPoints(sum, point);
  const inverse = power(sum[2], P - TWO);
  const x = mod(sum[0] * inverse), y = mod(sum[1] * inverse);
  return littleEndian(y | ((x & ONE) << BigInt(255)));
}

function littleEndian(number) {
  return Array.from({ length: 32 }, (_, i) => Number((number >> BigInt(8 * i)) & BigInt(255)));
}

function fromLittleEndian(list) {
  return list.reduceRight((number, byte) => (number << BigInt(8)) | BigInt(byte), ZERO);
}

function secretScalar(hash) {
  const half = hash.slice(0, 32);
  half[0] &= 248;
  half[31] = (half[31] & 127) | 64;
  return fromLittleEndian(half);
}

function ed25519PublicKey(seed) {
  return encodedMultiple(secretScalar(sha512(seed)));
}

function ed25519Sign(seed, message) {
  const hash = sha512(seed), scalar = secretScalar(hash);
  const r = mod(fromLittleEndian(sha512(hash.slice(32), message)), ORDER);
  const R = encodedMultiple(r);
  const k = mod(fromLittleEndian(sha512(R, encodedMultiple(scalar), message)), ORDER);
  return [...R, ...littleEndian(mod(r + k * scalar, ORDER))];
}

// What the buyer reads

function buyerLang(session) {
  const raw = String((session && session.locale) || '').toLowerCase();
  const base = raw.split(/[-_]/)[0];
  if (COPY[base]) return base;
  const country = String((session && session.customer_details && session.customer_details.address && session.customer_details.address.country) || '').toUpperCase();
  if (country === 'TH') return 'th';
  return 'en';
}

const COPY = {
  en: {
    subject: 'Your KresMusic Pro key',
    thanks: 'Thank you for buying KresMusic Pro',
    yourKey: 'Your key:',
    step1: 'Open KresMusic on your Mac and go to Settings › KresMusic Pro.',
    step2: 'Paste the whole key into "Your key" and click Unlock.',
    keep: 'Keep this key for when you change your Mac.',
    help: 'Need help? Reply to this email.'
  },
  th: {
    subject: 'คีย์ KresMusic Pro ของคุณ',
    thanks: 'ขอบคุณที่ซื้อ KresMusic Pro',
    yourKey: 'คีย์ของคุณ:',
    step1: 'เปิด KresMusic บน Mac แล้วไปที่ การตั้งค่า › KresMusic Pro',
    step2: 'วางคีย์ทั้งบรรทัดในช่อง "Your key" แล้วกด Unlock',
    keep: 'เก็บคีย์นี้ไว้ใช้เมื่อเปลี่ยนเครื่อง',
    help: 'มีปัญหา ตอบกลับอีเมลนี้ได้เลย'
  },
  ja: {
    subject: 'KresMusic Pro のライセンスキー',
    thanks: 'KresMusic Pro をご購入いただきありがとうございます',
    yourKey: 'あなたのキー:',
    step1: 'Mac で KresMusic を開き、設定 › KresMusic Pro に移動します。',
    step2: 'キー全体を「Your key」に貼り付け、「Unlock」をクリックします。',
    keep: 'Mac を買い替えたときのために、このキーを保管してください。',
    help: 'お困りの場合は、このメールに返信してください。'
  },
  zh: {
    subject: '你的 KresMusic Pro 密钥',
    thanks: '感谢购买 KresMusic Pro',
    yourKey: '你的密钥：',
    step1: '在 Mac 上打开 KresMusic，前往 设置 › KresMusic Pro。',
    step2: '将完整密钥粘贴到“Your key”输入框，然后点击 Unlock。',
    keep: '请妥善保存此密钥，更换 Mac 时可继续使用。',
    help: '需要帮助？请直接回复此邮件。'
  },
  ko: {
    subject: 'KresMusic Pro 라이선스 키',
    thanks: 'KresMusic Pro를 구매해 주셔서 감사합니다',
    yourKey: '라이선스 키:',
    step1: 'Mac에서 KresMusic을 열고 설정 › KresMusic Pro로 이동하세요.',
    step2: '"Your key"에 전체 키를 붙여 넣고 Unlock을 클릭하세요.',
    keep: 'Mac을 바꿀 때 다시 사용할 수 있도록 이 키를 보관하세요.',
    help: '도움이 필요하시면 이 이메일에 회신해 주세요.'
  },
  de: {
    subject: 'Dein KresMusic Pro-Schlüssel',
    thanks: 'Vielen Dank für den Kauf von KresMusic Pro',
    yourKey: 'Dein Schlüssel:',
    step1: 'Öffne KresMusic auf deinem Mac und gehe zu Einstellungen › KresMusic Pro.',
    step2: 'Füge den gesamten Schlüssel in „Your key“ ein und klicke auf Unlock.',
    keep: 'Bewahre diesen Schlüssel für einen späteren Mac-Wechsel auf.',
    help: 'Brauchst du Hilfe? Antworte einfach auf diese E-Mail.'
  },
  fr: {
    subject: 'Votre clé KresMusic Pro',
    thanks: 'Merci pour votre achat de KresMusic Pro',
    yourKey: 'Votre clé :',
    step1: 'Ouvrez KresMusic sur votre Mac et allez dans Réglages › KresMusic Pro.',
    step2: 'Collez toute la clé dans « Your key » puis cliquez sur Unlock.',
    keep: 'Conservez cette clé pour votre prochain Mac.',
    help: 'Besoin d’aide ? Répondez simplement à cet e-mail.'
  },
  es: {
    subject: 'Tu clave de KresMusic Pro',
    thanks: 'Gracias por comprar KresMusic Pro',
    yourKey: 'Tu clave:',
    step1: 'Abre KresMusic en tu Mac y ve a Ajustes › KresMusic Pro.',
    step2: 'Pega la clave completa en "Your key" y haz clic en Unlock.',
    keep: 'Guarda esta clave para cuando cambies de Mac.',
    help: '¿Necesitas ayuda? Responde a este correo.'
  }
};

const NOT_FOUND = '<h1>Order not found</h1><p>If you have paid, your key comes by email within a few minutes.</p>' +
  '<h2>ไม่พบรายการนี้</h2><p>ถ้าจ่ายเงินแล้ว รหัสจะส่งไปทางอีเมลภายในไม่กี่นาที</p>';
const WAITING = '<h1>Waiting for your payment</h1><p>Your key comes by email once the bank confirms it. You can also reload this page in a moment.</p>' +
  '<h2>กำลังรอการยืนยันการจ่ายเงิน</h2><p>รหัสจะส่งไปทางอีเมลเมื่อธนาคารยืนยันแล้ว หรือโหลดหน้านี้ใหม่ในอีกสักครู่</p>';

function keyHTML(key, lang) {
  const c = COPY[lang] || COPY.en;
  return '<h1>' + c.thanks + '</h1><p>' + c.yourKey + '</p>' +
    '<p style="padding:14px;border-radius:10px;background:#f1f1f4;color:#111;font:14px ui-monospace,Menlo,monospace;' +
    'word-break:break-all;-webkit-user-select:all;user-select:all">' + key + '</p>' +
    '<ol><li>' + c.step1 + '</li><li>' + c.step2 + '</li></ol>' +
    '<p>' + c.keep + '</p>';
}

function keyText(key, lang) {
  const c = COPY[lang] || COPY.en;
  return c.thanks + '\n\n' + c.yourKey + '\n\n' + key + '\n\n' +
    '1. ' + c.step1 + '\n2. ' + c.step2 + '\n\n' + c.keep + '\n\n' + c.help;
}

function sendKey(email, key, lang) {
  const c = COPY[lang] || COPY.en;
  MailApp.sendEmail({
    to: email,
    name: 'KresMusic',
    subject: c.subject,
    body: keyText(key, lang),
    htmlBody: '<div style="max-width:520px;font:16px/1.6 -apple-system,sans-serif">' + keyHTML(key, lang) +
      '<p>' + c.help + '</p></div>'
  });
}

function page(content, lang) {
  return HtmlService.createHtmlOutput(
    '<html lang="' + (COPY[lang] ? lang : 'en') + '"><style>body{max-width:520px;margin:8vh auto;padding:0 20px;font:16px/1.6 -apple-system,sans-serif;color:#111}' +
    'h1{font-size:24px}h2{font-size:18px;margin-top:32px}</style>' + content + '</html>'
  ).setTitle('KresMusic Pro').addMetaTag('viewport', 'width=device-width, initial-scale=1');
}
