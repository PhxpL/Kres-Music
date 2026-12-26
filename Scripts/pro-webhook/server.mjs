import http from 'node:http';
import { createWebhookHandler, DEFAULT_PAYMENT_LINK } from './lib.mjs';

const port = Number(process.env.PORT || 8080);
const signingKey = process.env.SIGNING_KEY || '';
const webhookSecret = process.env.STRIPE_WEBHOOK_SECRET || '';
const paymentLink = process.env.PAYMENT_LINK || DEFAULT_PAYMENT_LINK;
const resendApiKey = process.env.RESEND_API_KEY || '';
const mailFrom = process.env.MAIL_FROM || 'KresMusic <noreply@kresmusic.app>';

async function sendEmail({ to, licenseKey, lang }) {
  if (!resendApiKey) {
    throw new Error('RESEND_API_KEY is not configured.');
  }
  const isThai = lang === 'th';
  const subject = isThai ? 'คีย์ KresMusic Pro ของคุณ' : 'Your KresMusic Pro key';
  const text = isThai
    ? `ขอบคุณที่ซื้อ KresMusic Pro!\n\nคีย์ของคุณ:\n${licenseKey}\n\nเปิด KresMusic > Settings > KresMusic Pro แล้ววางคีย์เพื่อปลดล็อก\n`
    : `Thank you for buying KresMusic Pro!\n\nYour key:\n${licenseKey}\n\nOpen KresMusic > Settings > KresMusic Pro and paste it to unlock.\n`;

  const res = await fetch('https://api.resend.com/emails', {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${resendApiKey}`,
      'Content-Type': 'application/json'
    },
    body: JSON.stringify({ from: mailFrom, to: [to], subject, text })
  });
  if (!res.ok) {
    const body = await res.text().catch(() => '');
    throw new Error(`Email send failed (${res.status}): ${body.slice(0, 200)}`);
  }
}

const handler = createWebhookHandler({
  signingKey,
  webhookSecret,
  paymentLink,
  sendEmail,
  recordEvent: async (evt) => {
    // Structured non-PII event log for Cloud Logging (email intentionally omitted).
    console.log(JSON.stringify({
      type: evt.type,
      eventId: evt.eventId,
      orderNumber: evt.orderNumber || null,
      lang: evt.lang || null,
      at: evt.at
    }));
  }
});

const server = http.createServer((req, res) => {
  const chunks = [];
  let total = 0;
  req.on('data', (chunk) => {
    total += chunk.length;
    if (total > 1_048_576) {
      res.writeHead(413, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ error: 'Payload too large' }));
      req.destroy();
      return;
    }
    chunks.push(chunk);
  });
  req.on('end', async () => {
    try {
      const result = await handler(req, Buffer.concat(chunks));
      res.writeHead(result.status, {
        'Content-Type': 'application/json; charset=utf-8',
        'Cache-Control': result.status === 200 && req.url === '/revoked.json' ? 'public, max-age=300' : 'no-store'
      });
      res.end(JSON.stringify(result.body));
    } catch (err) {
      console.error('webhook error:', err.message);
      res.writeHead(500, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ error: 'Internal error' }));
    }
  });
});

server.listen(port, '0.0.0.0', () => {
  console.log(`kresmusic-pro-webhook listening on :${port}`);
});
