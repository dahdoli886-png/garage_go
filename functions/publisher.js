'use strict';

const CONTRACT = 'users-status-v1';
const PATHS = {
  config: 'directoryPublisherConfig/active',
  approval: 'workshopPublication',
  directory: 'workshopDirectory',
};
const SPECIALIZATIONS = [
  'generalMechanics', 'automotiveElectrical', 'computerDiagnostics',
  'oilAndFilters', 'tires', 'brakes', 'airConditioningAndCooling',
  'engineAndTransmission', 'hybridAndElectric', 'bodyworkAndPainting',
];

const {isDeepStrictEqual} = require('node:util');
const {Timestamp} = require('firebase-admin/firestore');

function validId(id) {
  return typeof id === 'string' && id === id.trim() && id.length > 0 &&
    id.length <= 512 && !id.includes('/') && id !== '.' && id !== '..' && id !== 'all';
}

function timestamp(value) {
  return value instanceof Timestamp;
}

function compare(a, b) {
  return a.seconds - b.seconds || a.nanoseconds - b.nanoseconds;
}

function enabled(config) {
  return config?.enabled === true && config.contractVersion === CONTRACT &&
    timestamp(config.reviewsTrustedFrom);
}

function safeImage(profile, approval) {
  const value = approval.publicStorefrontUrl;
  if (typeof value !== 'string' || value !== profile.shopImageUrl || value.length > 2048) return null;
  try {
    const url = new URL(value);
    if (url.protocol === 'https:' && url.hostname && !url.username && !url.password &&
        !url.search && !url.hash) return url.href;
  } catch {}
  return null;
}

function candidate(id, config, profile, approval) {
  if (!enabled(config)) return {reason: 'contract-unconfirmed'};
  if (profile?.role !== 'workshop' || profile.status !== 'approved' ||
      approval?.contractVersion !== CONTRACT || approval.approved !== true) {
    return {reason: 'not-approved'};
  }
  const displayName = typeof profile.name === 'string' ? profile.name.trim() : '';
  if (!displayName || displayName.length > 200) return {reason: 'invalid-display-name'};
  const requested = Array.isArray(profile.specializationIds) ? profile.specializationIds : [];
  return {entry: {
    workshopId: id,
    displayName,
    imageUrl: safeImage(profile, approval),
    specializationIds: SPECIALIZATIONS.filter(value => requested.includes(value)),
    approved: true,
  }};
}

function eligibleReview(review, order, star, workshopId, cutoff) {
  const data = review.data();
  const source = order?.data();
  const pair = star?.data();
  const rating = data?.rating;
  return validId(review.id) && data?.orderId === review.id && data.workshopId === workshopId &&
    validId(data.customerId) && Number.isInteger(rating) && rating >= 1 && rating <= 5 &&
    source?.workshopId === workshopId && source.customerId === data.customerId &&
    source.status === 'completed' && timestamp(source.completedAt) &&
    timestamp(source.customerReceivedAt) && timestamp(data.createdAt) &&
    compare(source.completedAt, source.customerReceivedAt) <= 0 &&
    compare(source.customerReceivedAt, data.createdAt) <= 0 &&
    timestamp(review.createTime) && timestamp(star?.createTime) &&
    compare(review.createTime, cutoff) >= 0 &&
    compare(review.createTime, star.createTime) === 0 &&
    // Request time and storage commit time are distinct Firestore clocks.
    // The rules bind createdAt to request.time. Both times must be post-cutover.
    compare(data.createdAt, cutoff) >= 0 &&
    timestamp(review.updateTime) && timestamp(star.updateTime) &&
    compare(review.updateTime, review.createTime) === 0 &&
    compare(star.updateTime, star.createTime) === 0 &&
    pair && Object.keys(pair).length === 1 && pair.rating === rating;
}

async function plan(tx, db, id) {
  const projection = db.collection(PATHS.directory).doc(id);
  const [config, profile, approval, previous] = await tx.getAll(
    db.doc(PATHS.config), db.collection('users').doc(id),
    db.collection(PATHS.approval).doc(id), projection,
  );
  const {entry, reason} = candidate(id, config.data(), profile.data(), approval.data());
  if (!entry) return {projection, action: previous.exists ? 'remove' : 'skip', reason};

  const reviews = await tx.get(db.collection('serviceReviews').where('workshopId', '==', id));
  let count = 0;
  let sum = 0;
  // Chunk document reads so one RPC does not grow with all order history.
  for (let offset = 0; offset < reviews.docs.length; offset += 100) {
    const batch = reviews.docs.slice(offset, offset + 100).filter(review => validId(review.id));
    if (batch.length === 0) continue;
    const records = await tx.getAll(...batch.flatMap(review => [
      db.collection('orders').doc(review.id),
      db.collection('workshopRatings').doc(id).collection('stars').doc(review.id),
    ]));
    for (let i = 0; i < batch.length; i++) {
      if (eligibleReview(batch[i], records[2 * i], records[2 * i + 1], id, config.data().reviewsTrustedFrom)) {
        count++;
        sum += batch[i].data().rating;
      }
    }
  }

  const next = {...entry, averageRating: count === 0 ? null : sum / count, reviewCount: count};
  return {
    projection,
    next,
    action: isDeepStrictEqual(previous.data(), next) ? 'unchanged' : 'write',
    eligibleReviews: count,
    excludedReviews: reviews.size - count,
  };
}

async function reconcileWorkshop(db, id, {reportOnly = false} = {}) {
  if (!validId(id)) return {action: 'skip', reason: 'invalid-workshop-id'};
  return db.runTransaction(async tx => {
    const {projection, next, ...result} = await plan(tx, db, id);
    if (!reportOnly) {
      if (result.action === 'remove') tx.delete(projection);
      if (result.action === 'write') tx.set(projection, next);
    }
    return result;
  }, reportOnly ? {readOnly: true} : undefined);
}

// Trusted Admin integration hook. The caller owns the existing private
// approval transition. An atomic revoke also removes the visible projection.
async function setPublicationApproval(db, id, {approved, publicStorefrontUrl = null}) {
  if (!validId(id) || typeof approved !== 'boolean') throw new Error('Invalid publication request');
  await db.runTransaction(async tx => {
    const control = db.collection(PATHS.approval).doc(id);
    const projection = db.collection(PATHS.directory).doc(id);
    if (approved) {
      const [config, profile] = await tx.getAll(db.doc(PATHS.config), db.collection('users').doc(id));
      const data = profile.data();
      if (!enabled(config.data()) || data?.role !== 'workshop' || data.status !== 'approved') {
        throw new Error('Workshop or approval contract is not confirmed');
      }
      if (publicStorefrontUrl != null && !safeImage(data, {publicStorefrontUrl})) {
        throw new Error('Storefront URL must match the reviewed public image');
      }
    }
    tx.set(control, {contractVersion: CONTRACT, approved, publicStorefrontUrl: approved ? publicStorefrontUrl : null});
    if (!approved) tx.delete(projection);
  });
}

function changed(before, after, fields) {
  return fields.some(key => !isDeepStrictEqual(before?.[key], after?.[key]));
}

async function reconcileAffected(db, ...ids) {
  for (const id of new Set(ids.filter(validId))) await reconcileWorkshop(db, id);
}

module.exports = {
  CONTRACT, PATHS, SPECIALIZATIONS, candidate, changed, eligibleReview, enabled,
  reconcileAffected, reconcileWorkshop, setPublicationApproval, validId,
};
