'use strict';

const test = require('node:test');
const assert = require('node:assert');
const crypto = require('crypto');
const op = require('../src/openpay');

const SECRET = 'whsec_test_secret';
const sign = (ts, body, secret = SECRET) =>
  'sha256=' + crypto.createHmac('sha256', secret).update(`${ts}.${body}`).digest('hex');

test('numéros du Congo', () => {
  assert.strictEqual(op.normalizePhone('06 620 34 20'), '242066203420');
  assert.strictEqual(op.normalizePhone('+242 05 123 45 67'), '242051234567');
  assert.strictEqual(op.normalizePhone('00242044444444'), '242044444444');
  assert.strictEqual(op.normalizePhone('242066203420'), '242066203420');
  assert.strictEqual(op.normalizePhone('0712345678'), null);
  assert.strictEqual(op.normalizePhone('06620'), null);
  assert.strictEqual(op.normalizePhone(null), null);
  assert.strictEqual(op.providerOf('066203420'), 'MTN');
  assert.strictEqual(op.providerOf('051234567'), 'AIRTEL');
});

test('le prix vient du serveur, surcharges bornées', () => {
  assert.strictEqual(op.planFor('pro_month').amount, 1000);
  assert.strictEqual(op.planFor('inconnu'), null);
  assert.strictEqual(op.planFor('pro_month', { pro_month: { amount: 1500 } }).amount, 1500);
  assert.strictEqual(op.planFor('pro_month', { pro_month: { amount: 1 } }).amount, 1000);
  assert.strictEqual(op.planFor('pro_month', { pro_month: { amount: '9' } }).amount, 1000);
});

test('signature des callbacks', () => {
  const now = Date.now();
  const ts = String(Math.floor(now / 1000));
  const body = JSON.stringify({ reference: 'PTXN1', amount: '1000', status: 'success' });
  assert.ok(op.verifySignature({ rawBody: body, signature: sign(ts, body), timestamp: ts, secret: SECRET, now }));
  // Corps modifié, mauvais secret, sans préfixe, trop vieux, en-têtes absents.
  assert.ok(!op.verifySignature({ rawBody: body + ' ', signature: sign(ts, body), timestamp: ts, secret: SECRET, now }));
  assert.ok(!op.verifySignature({ rawBody: body, signature: sign(ts, body, 'autre'), timestamp: ts, secret: SECRET, now }));
  assert.ok(op.verifySignature({ rawBody: body, signature: sign(ts, body).slice(7), timestamp: ts, secret: SECRET, now }));
  const old = String(Math.floor(now / 1000) - 6 * 60);
  assert.ok(!op.verifySignature({ rawBody: body, signature: sign(old, body), timestamp: old, secret: SECRET, now }));
  assert.ok(!op.verifySignature({ rawBody: body, signature: '', timestamp: ts, secret: SECRET, now }));
  assert.ok(!op.verifySignature({ rawBody: body, signature: sign(ts, body), timestamp: 'x', secret: SECRET, now }));
  assert.ok(!op.verifySignature({ rawBody: body, signature: 'sha256=zz', timestamp: ts, secret: SECRET, now }));
});

test('statuts et contrôle du montant', () => {
  assert.strictEqual(op.orderStatus('success'), 'paid');
  assert.strictEqual(op.orderStatus('failed'), 'failed');
  assert.strictEqual(op.orderStatus('cancelled'), 'failed');
  assert.strictEqual(op.orderStatus('pending'), null);
  const order = { amount: 1000, reference: 'PTXN1' };
  assert.ok(op.matchesOrder(order, { reference: 'PTXN1', amount: '1000', currency: 'XAF' }));
  assert.ok(!op.matchesOrder(order, { reference: 'PTXN1', amount: '100', currency: 'XAF' }));
  assert.ok(!op.matchesOrder(order, { reference: 'PTXN2', amount: '1000', currency: 'XAF' }));
  assert.ok(!op.matchesOrder(order, { reference: 'PTXN1', amount: '1000', currency: 'EUR' }));
});

test('période Pro prolongée', () => {
  const now = new Date('2026-12-14T00:00:00Z');
  assert.strictEqual(op.proEnd(null, 30, now).toISOString(), '2027-01-13T00:00:00.000Z');
  const later = new Date('2026-12-20T00:00:00Z');
  assert.strictEqual(op.proEnd(later, 30, now).toISOString(), '2027-01-19T00:00:00.000Z');
});

test('appel OpenPay : en-têtes et corps', async () => {
  let seen;
  const fake = async (url, init) => {
    seen = { url, init };
    return { ok: true, status: 200, text: async () => JSON.stringify({ reference: 'PTXN9', status: 'pending' }) };
  };
  const r = await op.startPayment(
    'sk_test',
    { amount: 1000, phone: '242066203420', provider: 'MTN', orderId: 'ORDER123456', uid: 'u1', plan: 'pro_month' },
    fake,
  );
  assert.strictEqual(r.reference, 'PTXN9');
  assert.strictEqual(seen.url, 'https://api.openpay-cg.com/v1/transaction/payment');
  assert.strictEqual(seen.init.headers['XO-API-KEY'], 'sk_test');
  assert.strictEqual(seen.init.headers['Idempotency-Key'], 'ORDER123456');
  const body = JSON.parse(seen.init.body);
  assert.deepStrictEqual(body.metadata, { order_id: 'ORDER123456', uid: 'u1', plan: 'pro_month' });
  assert.strictEqual(body.payment_phone_number, '242066203420');
  const bad = async () => ({ ok: false, status: 401, text: async () => '{"error":"Clé invalide"}' });
  await assert.rejects(op.paymentStatus('sk', 'PTXN9', bad), (e) => e.status === 401 && /Clé invalide/.test(e.message));
});

test('ad_day: 500 FCFA per day, 1 to 90 days', () => {
  const op = require('../src/openpay');
  assert.deepEqual(
    [op.planFor('ad_day', {}, 1).amount, op.planFor('ad_day', {}, 7).amount, op.planFor('ad_day', {}, 7).days],
    [500, 3500, 7],
  );
  assert.equal(op.planFor('ad_day', {}, 0), null);
  assert.equal(op.planFor('ad_day', {}, 91), null);
  assert.equal(op.planFor('ad_day', {}, 'x'), null);
  assert.equal(op.planFor('pro_month', {}).amount, 1000);
});
