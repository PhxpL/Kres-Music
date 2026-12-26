// What the webhook must remember after Cloud Run stops it: which sales were emailed, which order belongs to
// which payment, and which orders are revoked. No email address or key is stored.

/** A send that has not finished after this long is taken over by the next retry from Stripe. */
const LEASE_MS = 5 * 60 * 1000;
const REVOKED_CACHE_MS = 60 * 1000;

/** For tests. Everything is lost on restart. */
export function memoryStore() {
  const deliveries = new Map();
  const orders = new Map();
  const revoked = new Set();
  return {
    async claimDelivery(sessionId) {
      const state = deliveries.get(sessionId);
      if (state) return state === 'sent' ? 'sent' : 'busy';
      deliveries.set(sessionId, 'sending');
      return 'claimed';
    },
    async markSent(sessionId) { deliveries.set(sessionId, 'sent'); },
    async releaseDelivery(sessionId) { deliveries.delete(sessionId); },
    async saveOrder(paymentIntent, orderNumber) { orders.set(paymentIntent, orderNumber); },
    async orderFor(paymentIntent) { return orders.get(paymentIntent) || null; },
    async revoke(orderNumber) { revoked.add(orderNumber); },
    async revokedOrders() { return [...revoked]; }
  };
}

const METADATA_TOKEN = 'http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/token';

/** Firestore over its REST API, signed in as the Cloud Run service account. */
export function firestoreStore({ projectId, fetch = globalThis.fetch, now = Date.now }) {
  if (!projectId) throw new Error('FIRESTORE_PROJECT is not configured.');
  const base = `https://firestore.googleapis.com/v1/projects/${encodeURIComponent(projectId)}/databases/(default)/documents`;
  let token = { value: '', until: 0 };
  let cache = null;

  async function accessToken() {
    if (now() < token.until) return token.value;
    const res = await fetch(METADATA_TOKEN, { headers: { 'Metadata-Flavor': 'Google' } });
    if (!res.ok) throw new Error(`No access token (${res.status}).`);
    const body = await res.json();
    token = { value: body.access_token, until: now() + (Number(body.expires_in || 120) - 60) * 1000 };
    return token.value;
  }

  /** Returns the parsed answer, or null when the status is one the caller expects. */
  async function call(method, path, { fields, expected = [] } = {}) {
    const res = await fetch(base + path, {
      method,
      headers: { Authorization: `Bearer ${await accessToken()}`, 'Content-Type': 'application/json' },
      ...(fields && { body: JSON.stringify({ fields }) })
    });
    if (expected.includes(res.status)) return null;
    if (!res.ok) throw new Error(`Firestore ${method} failed (${res.status}).`);
    return res.json();
  }

  const doc = (collection, id) => `/${collection}/${encodeURIComponent(id)}`;
  const string = (value) => ({ stringValue: String(value) });
  const delivery = (status) => ({ status: string(status), at: string(now()) });

  return {
    async claimDelivery(sessionId) {
      // Creating a document that exists fails with 409, so only one request can claim a sale.
      const created = await call('POST', `/pro_deliveries?documentId=${encodeURIComponent(sessionId)}`,
        { fields: delivery('sending'), expected: [409] });
      if (created) return 'claimed';
      const found = await call('GET', doc('pro_deliveries', sessionId), { expected: [404] });
      if (!found) return 'busy';
      if (found.fields.status.stringValue === 'sent') return 'sent';
      if (now() - Number(found.fields.at.stringValue) < LEASE_MS) return 'busy';
      // The write succeeds only if nobody else changed the document since it was read.
      const taken = await call('PATCH',
        `${doc('pro_deliveries', sessionId)}?currentDocument.updateTime=${encodeURIComponent(found.updateTime)}`,
        { fields: delivery('sending'), expected: [400, 404, 409] });
      return taken ? 'claimed' : 'busy';
    },
    async markSent(sessionId) {
      await call('PATCH', doc('pro_deliveries', sessionId), { fields: delivery('sent') });
    },
    async releaseDelivery(sessionId) {
      await call('DELETE', doc('pro_deliveries', sessionId));
    },
    async saveOrder(paymentIntent, orderNumber) {
      await call('PATCH', doc('pro_payments', paymentIntent), { fields: { orderNumber: string(orderNumber) } });
    },
    async orderFor(paymentIntent) {
      const found = await call('GET', doc('pro_payments', paymentIntent), { expected: [404] });
      return found ? found.fields.orderNumber.stringValue : null;
    },
    async revoke(orderNumber) {
      await call('PATCH', doc('pro_revoked', orderNumber), { fields: { at: string(now()) } });
      cache = null;
    },
    async revokedOrders() {
      // /revoked.json is public, so it must not read the whole collection on every request.
      if (cache && now() < cache.until) return cache.list;
      const list = [];
      let page = '';
      do {
        const body = await call('GET', `/pro_revoked?pageSize=300${page && '&pageToken=' + encodeURIComponent(page)}`);
        for (const item of body.documents || []) list.push(item.name.split('/').pop());
        page = body.nextPageToken || '';
      } while (page);
      cache = { list, until: now() + REVOKED_CACHE_MS };
      return list;
    }
  };
}
