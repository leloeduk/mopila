'use strict';

// OpenPay (Congo, MTN / Airtel Money) — pure helpers, no network or Firebase,
// so they are unit-tested (functions/test). API: https://www.openpay.cg/docs
//   POST /v1/transaction/payment          start a collection
//   GET  /v1/transaction/status/:ref      its status
//   header XO-API-KEY: <secret key>       (server side only)

const crypto = require('crypto');

const API_BASE = 'https://api.openpay-cg.com/v1';
const WEBHOOK_TOLERANCE_S = 5 * 60;

/// What can be bought. The price is decided here, on the server: the app
/// only sends the plan id. Amounts in whole XAF (OpenPay takes no decimals).
/// app_config/pricing in Firestore can override `amount` and `days`.
const PLANS = {
  pro_month: { plan: 'pro', amount: 1000, days: 30, label: 'Mopila Pro · 1 mois' },
  pro_year: { plan: 'pro', amount: 8000, days: 365, label: 'Mopila Pro · 1 an' },
  ecole_month: { plan: 'ecole', amount: 10000, days: 30, label: 'Mopila Auto-école · 1 mois' },
  ecole_year: { plan: 'ecole', amount: 90000, days: 365, label: 'Mopila Auto-école · 1 an' },
  // A player's ad on the road billboards: price per day, times the days bought.
  ad_day: { plan: 'ad', amount: 500, days: 1, label: 'Mopila Pub · par jour' },
};

/// Most days of ad bought in one payment.
const MAX_AD_DAYS = 90;

const PROVIDERS = ['MTN', 'AIRTEL'];

/// "06 620 34 20", "+242066203420", "242066203420" -> "242066203420", or
/// null. Congo mobile numbers: 242 + 9 digits starting with 0 (MTN 06…,
/// Airtel 05… / 04…).
function normalizePhone(input) {
  if (typeof input !== 'string') return null;
  let d = input.replace(/[^\d]/g, '');
  if (d.startsWith('00242')) d = d.slice(2);
  if (!d.startsWith('242')) d = '242' + d;
  return /^2420[4-6]\d{7}$/.test(d) ? d : null;
}

/// The operator a number belongs to (06 = MTN, 05 / 04 = Airtel).
function providerOf(phone) {
  const n = normalizePhone(phone);
  if (!n) return null;
  return n[4] === '6' ? 'MTN' : 'AIRTEL';
}

/// Plan [id] with the overrides of app_config/pricing applied, or null.
function planFor(id, overrides, adDays) {
  const base = PLANS[id];
  if (!base) return null;
  const o = (overrides && overrides[id]) || {};
  const amount = Number.isSafeInteger(o.amount) && o.amount >= 100 ? o.amount : base.amount;
  const days = Number.isSafeInteger(o.days) && o.days > 0 ? o.days : base.days;
  if (base.plan === 'ad') {
    // [amount] is the price of one day; the player buys 1..MAX_AD_DAYS days.
    const n = Number(adDays);
    if (!Number.isSafeInteger(n) || n < 1 || n > MAX_AD_DAYS) return null;
    return { id, ...base, amount: amount * n, days: n };
  }
  return { id, ...base, amount, days };
}

/// Checks a callback: X-OpenPay-Signature = "sha256=" + hex
/// HMAC-SHA256(secret, timestamp + "." + raw body), timestamp at most 5 min
/// old, compared in constant time.
function verifySignature({ rawBody, signature, timestamp, secret, now = Date.now() }) {
  if (!rawBody || !signature || !timestamp || !secret) return false;
  if (!/^\d+$/.test(String(timestamp))) return false;
  const ts = Number(timestamp);
  if (Math.abs(Math.floor(now / 1000) - ts) > WEBHOOK_TOLERANCE_S) return false;
  const hex = String(signature).replace(/^sha256=/, '');
  if (!/^[0-9a-f]{64}$/i.test(hex)) return false;
  const body = Buffer.isBuffer(rawBody) ? rawBody : Buffer.from(String(rawBody));
  const expected = crypto.createHmac('sha256', secret).update(`${timestamp}.`).update(body).digest();
  const given = Buffer.from(hex, 'hex');
  return given.length === expected.length && crypto.timingSafeEqual(expected, given);
}

/// OpenPay status -> our order status (null = still waiting).
function orderStatus(openpayStatus) {
  switch (String(openpayStatus || '').toLowerCase()) {
    case 'success':
    case 'successful':
    case 'completed':
      return 'paid';
    case 'failed':
    case 'cancelled':
    case 'canceled':
    case 'expired':
    case 'rejected':
      return 'failed';
    default:
      return null;
  }
}

/// Whether a transaction reported by OpenPay really pays [order]: same
/// reference, same amount, XAF.
function matchesOrder(order, tx) {
  if (!order || !tx) return false;
  if (order.reference && tx.reference && String(order.reference) !== String(tx.reference)) return false;
  if (tx.currency && String(tx.currency).toUpperCase() !== 'XAF') return false;
  return Number(tx.amount) === Number(order.amount);
}

/// End of the paid period: added after the current one if it still runs.
function proEnd(currentEnd, days, now = new Date()) {
  const base = currentEnd && currentEnd > now ? currentEnd : now;
  return new Date(base.getTime() + days * 24 * 3600 * 1000);
}

class OpenPayError extends Error {
  constructor(status, message, code) {
    super(message || `OpenPay ${status}`);
    this.name = 'OpenPayError';
    this.status = status;
    this.code = code || null;
  }
}

async function call(apiKey, path, { method = 'GET', body, idempotencyKey, fetchImpl = fetch } = {}) {
  if (!apiKey) throw new OpenPayError(401, 'Clé OpenPay absente.');
  const headers = { 'XO-API-KEY': apiKey, Accept: 'application/json' };
  if (body !== undefined) headers['Content-Type'] = 'application/json';
  if (idempotencyKey) headers['Idempotency-Key'] = idempotencyKey;
  const ctl = new AbortController();
  const timer = setTimeout(() => ctl.abort(), 20000);
  let res;
  try {
    res = await fetchImpl(`${API_BASE}${path}`, {
      method,
      headers,
      body: body === undefined ? undefined : JSON.stringify(body),
      signal: ctl.signal,
    });
  } finally {
    clearTimeout(timer);
  }
  const text = await res.text();
  let data = {};
  try {
    data = text ? JSON.parse(text) : {};
  } catch (_) {
    data = { error: 'Réponse OpenPay illisible.' };
  }
  if (!res.ok) throw new OpenPayError(res.status, data.error || data.message, data.code);
  return data;
}

/// Starts a collection: the customer gets a prompt on their phone.
function startPayment(apiKey, { amount, phone, provider, orderId, uid, plan }, fetchImpl) {
  return call(apiKey, '/transaction/payment', {
    method: 'POST',
    idempotencyKey: orderId,
    fetchImpl,
    body: {
      amount,
      payment_phone_number: phone,
      provider,
      customer_external_id: uid,
      metadata: { order_id: orderId, uid, plan },
    },
  });
}

function paymentStatus(apiKey, reference, fetchImpl) {
  return call(apiKey, `/transaction/status/${encodeURIComponent(reference)}`, { fetchImpl });
}

module.exports = {
  API_BASE,
  PLANS,
  MAX_AD_DAYS,
  PROVIDERS,
  normalizePhone,
  providerOf,
  planFor,
  verifySignature,
  orderStatus,
  matchesOrder,
  proEnd,
  OpenPayError,
  startPayment,
  paymentStatus,
};
