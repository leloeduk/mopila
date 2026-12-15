'use strict';

// Mopila Pro payments with OpenPay (MTN / Airtel Money, XAF).
//
// payments/{orderId}  uid, planId, plan, amount, days, phone, provider,
//                     reference, status pending|paid|failed, createdAt,
//                     paidAt  (written only here; the player reads their own)
// members/{uid}       plan free|pro|ecole, proUntil  (the paid period)
// ads/{adId}          a paid ad ('ad_day', 500 FCFA a day) goes on the road
//                     billboards: status approved, paidUntil
//
// The OpenPay key and the callback signing secret live in Secret Manager:
//   firebase functions:secrets:set OPENPAY_API_KEY
//   firebase functions:secrets:set OPENPAY_WEBHOOK_SECRET
// Callback URL to set in the OpenPay dashboard:
//   https://mopila-fd7a6.web.app/api/openpay/callback

const { onCall, onRequest, HttpsError } = require('firebase-functions/v2/https');
const { onDocumentWritten } = require('firebase-functions/v2/firestore');
const { defineSecret } = require('firebase-functions/params');
const { setGlobalOptions, logger } = require('firebase-functions/v2');
const admin = require('firebase-admin');
const op = require('./src/openpay');

admin.initializeApp();
const db = admin.firestore();

setGlobalOptions({ region: 'europe-west1', maxInstances: 20 });

const OPENPAY_API_KEY = defineSecret('OPENPAY_API_KEY');
const OPENPAY_WEBHOOK_SECRET = defineSecret('OPENPAY_WEBHOOK_SECRET');

async function pricing() {
  try {
    const snap = await db.doc('app_config/pricing').get();
    return snap.exists ? snap.data() : {};
  } catch (_) {
    return {};
  }
}

/// Marks [orderRef] paid or failed from an OpenPay transaction, once: the
/// first answer wins (callback and polling may both arrive). A paid order
/// extends the player's plan.
async function settle(orderRef, tx) {
  const status = op.orderStatus(tx.status);
  if (!status) return null;
  return db.runTransaction(async (t) => {
    // Firestore transactions: every read before the first write.
    const snap = await t.get(orderRef);
    if (!snap.exists) return null;
    const order = snap.data();
    if (order.status !== 'pending') return order.status;
    if (status === 'paid' && !op.matchesOrder(order, tx)) {
      logger.error('OpenPay: montant ou référence différents', { order: snap.id, tx });
      t.update(orderRef, { status: 'failed', failure: 'mismatch', updatedAt: admin.firestore.FieldValue.serverTimestamp() });
      return 'failed';
    }
    const isAd = order.plan === 'ad';
    const targetRef = isAd ? db.collection('ads').doc(order.adId) : db.collection('members').doc(order.uid);
    const target = status === 'paid' ? await t.get(targetRef) : null;

    t.update(orderRef, {
      status,
      openpayStatus: String(tx.status || ''),
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      ...(status === 'paid' ? { paidAt: admin.firestore.FieldValue.serverTimestamp() } : {}),
    });
    if (status !== 'paid') return status;
    const d = target.exists ? target.data() : {};
    if (isAd) {
      // A paid ad goes on the road at once, for the days bought (added
      // after the current period if it still runs).
      if (!target.exists) return status;
      const current = d.paidUntil && d.paidUntil.toDate ? d.paidUntil.toDate() : null;
      t.update(targetRef, {
        status: 'approved',
        paid: true,
        paidUntil: admin.firestore.Timestamp.fromDate(op.proEnd(current, order.days)),
        lastPayment: snap.id,
      });
      return status;
    }
    const current = d.proUntil && d.proUntil.toDate ? d.proUntil.toDate() : null;
    // An auto-école plan is never downgraded by a player plan.
    const plan = d.plan === 'ecole' && order.plan === 'pro' && current && current > new Date() ? 'ecole' : order.plan;
    t.set(
      targetRef,
      {
        plan,
        proUntil: admin.firestore.Timestamp.fromDate(op.proEnd(current, order.days)),
        lastPayment: snap.id,
      },
      { merge: true },
    );
    return status;
  });
}

/// The app asks to pay [planId] from [phone] ([provider] optional, guessed
/// from the number). Returns the order to follow; the player approves the
/// payment on their phone (MTN / Airtel prompt).
exports.startProPayment = onCall({ secrets: [OPENPAY_API_KEY], enforceAppCheck: false }, async (req) => {
  const uid = req.auth && req.auth.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Connecte-toi pour passer Pro.');
  const { planId, phone: rawPhone, provider: rawProvider, adId: rawAdId, days: adDays } = req.data || {};
  const plan = op.planFor(String(planId || ''), await pricing(), adDays);
  if (!plan) throw new HttpsError('invalid-argument', 'Offre inconnue.');
  // An ad payment must name one of the player's own ads.
  let adId = null;
  if (plan.plan === 'ad') {
    adId = String(rawAdId || '');
    if (!/^[A-Za-z0-9]{10,40}$/.test(adId)) throw new HttpsError('invalid-argument', 'Publicité inconnue.');
    const ad = await db.collection('ads').doc(adId).get();
    if (!ad.exists || ad.data().uid !== uid) throw new HttpsError('not-found', 'Publicité inconnue.');
    if (ad.data().status === 'rejected') throw new HttpsError('failed-precondition', 'Cette publicité a été refusée.');
  }
  const phone = op.normalizePhone(String(rawPhone || ''));
  if (!phone) throw new HttpsError('invalid-argument', 'Numéro invalide : 06 XXX XX XX (MTN) ou 05 XXX XX XX (Airtel).');
  const provider = op.PROVIDERS.includes(rawProvider) ? rawProvider : op.providerOf(phone);

  // One pending payment at a time per player (no double prompts).
  const recent = await db
    .collection('payments')
    .where('uid', '==', uid)
    .where('status', '==', 'pending')
    .where('createdAt', '>', admin.firestore.Timestamp.fromMillis(Date.now() - 5 * 60 * 1000))
    .limit(1)
    .get();
  if (!recent.empty) {
    const o = recent.docs[0];
    return { orderId: o.id, status: 'pending', amount: o.data().amount, reused: true };
  }

  const orderRef = db.collection('payments').doc();
  await orderRef.set({
    uid,
    planId: plan.id,
    plan: plan.plan,
    amount: plan.amount,
    days: plan.days,
    ...(adId ? { adId } : {}),
    phone,
    provider,
    status: 'pending',
    createdAt: admin.firestore.FieldValue.serverTimestamp(),
  });
  let tx;
  try {
    tx = await op.startPayment(OPENPAY_API_KEY.value(), {
      amount: plan.amount,
      phone,
      provider,
      orderId: orderRef.id,
      uid,
      plan: plan.id,
    });
  } catch (e) {
    logger.error('OpenPay: paiement non lancé', { status: e.status, message: e.message, code: e.code });
    await orderRef.update({ status: 'failed', failure: String(e.message || e).slice(0, 200) });
    throw new HttpsError('unavailable', 'Le paiement n\'a pas pu être lancé. Réessaie dans un instant.');
  }
  await orderRef.update({ reference: tx.reference || null, openpayStatus: String(tx.status || '') });
  const status = tx.reference ? await settle(orderRef, tx) : null;
  return { orderId: orderRef.id, status: status || 'pending', amount: plan.amount };
});

/// The app follows its order (every few seconds while the player approves
/// on their phone): asks OpenPay when still pending.
exports.checkProPayment = onCall({ secrets: [OPENPAY_API_KEY] }, async (req) => {
  const uid = req.auth && req.auth.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Connecte-toi.');
  const orderId = String((req.data && req.data.orderId) || '');
  if (!/^[A-Za-z0-9]{10,40}$/.test(orderId)) throw new HttpsError('invalid-argument', 'Commande inconnue.');
  const orderRef = db.collection('payments').doc(orderId);
  const snap = await orderRef.get();
  if (!snap.exists || snap.data().uid !== uid) throw new HttpsError('not-found', 'Commande inconnue.');
  const order = snap.data();
  if (order.status !== 'pending' || !order.reference) return { status: order.status };
  try {
    const tx = await op.paymentStatus(OPENPAY_API_KEY.value(), order.reference);
    return { status: (await settle(orderRef, tx)) || 'pending' };
  } catch (e) {
    logger.warn('OpenPay: statut non lu', { status: e.status, message: e.message });
    return { status: 'pending' };
  }
});

/// OpenPay's callback (set its URL in the OpenPay dashboard). The signature
/// is checked on the raw body, then the status is read again from OpenPay
/// before anything is granted. Always answers 200 to a valid call (OpenPay
/// retries otherwise).
exports.openpayCallback = onRequest(
  { secrets: [OPENPAY_API_KEY, OPENPAY_WEBHOOK_SECRET], cors: false },
  async (req, res) => {
    if (req.method !== 'POST') {
      res.status(405).send('POST only');
      return;
    }
    const ok = op.verifySignature({
      rawBody: req.rawBody,
      signature: req.get('X-OpenPay-Signature'),
      timestamp: req.get('X-OpenPay-Timestamp'),
      secret: OPENPAY_WEBHOOK_SECRET.value(),
    });
    if (!ok) {
      logger.warn('OpenPay: callback refusé (signature)');
      res.status(401).json({ success: false });
      return;
    }
    const body = req.body || {};
    if (body.type && body.type !== 'payment') {
      res.status(200).json({ success: true });
      return;
    }
    const orderId = body.metadata && body.metadata.order_id;
    let orderRef = null;
    if (typeof orderId === 'string' && /^[A-Za-z0-9]{10,40}$/.test(orderId)) {
      orderRef = db.collection('payments').doc(orderId);
    } else if (body.reference) {
      const q = await db.collection('payments').where('reference', '==', String(body.reference)).limit(1).get();
      if (!q.empty) orderRef = q.docs[0].ref;
    }
    if (!orderRef) {
      res.status(200).json({ success: true });
      return;
    }
    try {
      // Never trust the callback alone: ask OpenPay for the transaction.
      const snap = await orderRef.get();
      const ref = (snap.exists && snap.data().reference) || body.reference;
      const tx = ref ? await op.paymentStatus(OPENPAY_API_KEY.value(), ref) : null;
      if (tx) await settle(orderRef, tx);
    } catch (e) {
      logger.error('OpenPay: callback non traité', { message: e.message });
      res.status(500).json({ success: false }); // OpenPay retries
      return;
    }
    res.status(200).json({ success: true });
  },
);

/// "Supprimer mon compte": everything that belongs to the player, then the
/// account itself (admin SDK: no need to sign in again). Payments stay, as
/// accounting records, with the player's link removed.
exports.deleteMyAccount = onCall(async (req) => {
  const uid = req.auth && req.auth.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Connecte-toi.');
  if (!req.data || req.data.confirm !== 'SUPPRIMER') throw new HttpsError('invalid-argument', 'Confirmation manquante.');
  const refs = [
    db.collection('users').doc(uid),
    db.collection('leaderboard').doc(uid),
    db.collection('members').doc(uid),
  ];
  // Competition entries: competition/{week}/players/{uid}, a few dozen weeks.
  const weekDocs = await db.collection('competition').listDocuments();
  const weeks = weekDocs.map((w) => w.collection('players').doc(uid));
  // The company the player joined (sent by the app), if any.
  const code = typeof req.data.company === 'string' && /^[A-Z0-9]{4,10}$/.test(req.data.company) ? req.data.company : null;
  const drivers = code ? [db.collection('companies').doc(code).collection('drivers').doc(uid)] : [];
  const [ads, owned, pays] = await Promise.all([
    db.collection('ads').where('uid', '==', uid).get().then((q) => q.docs.map((d) => d.ref)),
    db.collection('companies').where('owner', '==', uid).get().then((q) => q.docs.map((d) => d.ref)),
    db.collection('payments').where('uid', '==', uid).get().then((q) => q.docs.map((d) => d.ref)),
  ]);
  const all = [...refs, ...weeks, ...drivers, ...ads];
  for (let i = 0; i < all.length; i += 400) {
    const b = db.batch();
    for (const r of all.slice(i, i + 400)) b.delete(r);
    await b.commit();
  }
  for (const c of owned) await db.recursiveDelete(c);
  for (const p of pays) await p.update({ uid: 'supprimé', phone: admin.firestore.FieldValue.delete() });
  await admin.auth().deleteUser(uid).catch((e) => {
    if (e.code !== 'auth/user-not-found') throw e;
  });
  logger.info('Compte supprimé', { docs: all.length });
  return { ok: true };
});

/// Push to every installed app (topic "all") when the team publishes a new
/// version in app_config/version { latest, minimum, url, notes }: the
/// update reaches players even when the app is closed. The app itself also
/// checks this document at start and offers the Play Store.
exports.notifyNewVersion = onDocumentWritten('app_config/version', async (event) => {
  const before = event.data.before.exists ? event.data.before.data() : {};
  const after = event.data.after.exists ? event.data.after.data() : null;
  if (!after || !after.latest || after.latest === before.latest) return;
  const notes = typeof after.notes === 'string' && after.notes.trim() ? after.notes.trim().slice(0, 140) : 'Nouveautés et corrections : mets Mopila à jour.';
  await admin.messaging().send({
    topic: 'all',
    notification: { title: `Mopila ${after.latest} est disponible`, body: notes },
    data: { kind: 'update', latest: String(after.latest), url: String(after.url || '') },
    android: { priority: 'high' },
  });
  logger.info('Push mise à jour envoyé', { latest: after.latest });
});

/// Push written by an admin in the Firebase console: create a document in
/// pushes/ { title, body } and every app receives it (topic "all").
exports.sendPush = onDocumentWritten('pushes/{id}', async (event) => {
  const p = event.data.after.exists ? event.data.after.data() : null;
  if (!p || p.sentAt || !p.title) return;
  await admin.messaging().send({
    topic: typeof p.topic === 'string' && /^[a-z_]{2,20}$/.test(p.topic) ? p.topic : 'all',
    notification: { title: String(p.title).slice(0, 80), body: String(p.body || '').slice(0, 240) },
    data: { kind: 'news' },
    android: { priority: 'high' },
  });
  await event.data.after.ref.update({ sentAt: admin.firestore.FieldValue.serverTimestamp() });
});
