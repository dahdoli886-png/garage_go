'use strict';

const {createHash} = require('node:crypto');
const {Timestamp} = require('firebase-admin/firestore');
const {validId} = require('./publisher');

function orderEvents(before, after) {
  if (!after || !validId(after.customerId) || !validId(after.workshopId)) return [];
  const {customerId, workshopId, assignedDriverId, status, inspectionStatus} = after;
  if (!before) return status === 'pending' ? [[workshopId, 'newRequest']] : [];
  if (before.customerId !== customerId || before.workshopId !== workshopId) return [];
  const events = [];
  if (before.status === 'pending') {
    if (status === 'accepted') events.push([customerId, 'orderAccepted']);
    if (status === 'refused') events.push([customerId, 'orderRefused']);
    if (status === 'cancelled') events.push([workshopId, 'orderCancelled']);
  }
  if (after.remotePickup === true && before.remotePickup === true &&
      before.status === 'accepted' && validId(assignedDriverId)) {
    const transition = `${before.pickupStatus ?? 'awaitingDriver'}:${after.pickupStatus}`;
    switch (transition) {
      case 'awaitingDriver:assigned':
        if (status === 'accepted' && after.pickupAssignedAt instanceof Timestamp) {
          events.push([customerId, 'driverAssigned'], [assignedDriverId, 'taskAssigned']);
        }
        break;
      case 'assigned:arrived':
        if (status === 'accepted' && after.pickupArrivedAt instanceof Timestamp) {
          events.push([customerId, 'driverArrived']);
        }
        break;
      case 'awaitingWorkshopApproval:approved':
      case 'awaitingWorkshopApproval:rejected':
        if (after.pickupDecision === after.pickupStatus &&
            after.pickupDecidedBy === workshopId && after.pickupDecisionAt instanceof Timestamp &&
            (after.pickupStatus === 'approved' ? status === 'accepted' : status === 'cancelled')) {
          events.push([customerId, after.pickupStatus === 'approved'
            ? 'customerPickupApproved' : 'customerPickupRejected']);
        }
        break;
      case 'approved:delivered':
        if (status === 'accepted' && after.deliveredAt instanceof Timestamp) {
          events.push([customerId, 'customerPickupDelivered']);
        }
        break;
    }
  }
  const inspecting = ['inspecting', 'pending_approval'];
  if (inspecting.includes(status) && validId(after.inspectionReportId)) {
    if (inspectionStatus === 'awaitingApproval' && !before.inspectionReportId) {
      events.push([customerId, 'inspectionReady']);
    }
    if (inspectionStatus === 'reviewed' && before.inspectionStatus === 'awaitingApproval' &&
        before.inspectionReportId === after.inspectionReportId) {
      events.push([workshopId, 'inspectionDecided']);
    }
  }
  if (status === 'fixing' && inspecting.includes(before.status) && inspectionStatus === 'reviewed') {
    events.push([customerId, 'maintenanceStarted']);
  }
  if ((status === 'ready' && before.status === 'fixing') ||
      (status === 'completed' && [...inspecting, 'fixing', 'ready'].includes(before.status) &&
       after.completedAt instanceof Timestamp)) {
    events.push([customerId, 'vehicleReady']);
  }
  if (before.status === 'completed' && status === 'completed' &&
      before.customerReceivedAt == null && after.customerReceivedAt instanceof Timestamp) {
    events.push([workshopId, 'receiptConfirmed'], [customerId, 'ratingReminder']);
  }
  return events;
}

function noticeRef(db, recipientId, orderId, type) {
  const id = createHash('sha256').update(JSON.stringify([orderId, type])).digest('hex');
  return db.doc(`users/${recipientId}/pickupNotifications/event_${id}`);
}

async function writeEvents(tx, db, orderId, events, createdAt) {
  if (events.length === 0) return;
  const refs = events.map(([recipientId, type]) => noticeRef(db, recipientId, orderId, type));
  const sparkRefs = events.map(([recipient, type]) =>
    db.doc(`users/${recipient}/pickupNotifications/${orderId}_${type}`));
  const existing = await tx.getAll(...refs, ...sparkRefs);
  for (const [index, [recipientId, type]] of events.entries()) {
    if (!existing[index].exists && !existing[index + refs.length].exists) {
      tx.create(refs[index], {recipientId, orderId, type, createdAt});
    }
  }
}

async function notifyOrder(db, orderId, before, after, createdAt) {
  if (!validId(orderId) || !(createdAt instanceof Timestamp)) return;
  const events = orderEvents(before, after);
  if (events.length === 0) return;
  await db.runTransaction(async tx => {
    const rating = events.some(([, type]) => type === 'ratingReminder');
    const reviewed = rating && (await tx.get(db.doc(`serviceReviews/${orderId}`))).exists;
    const pending = reviewed ? events.filter(([, type]) => type !== 'ratingReminder') : events;
    await writeEvents(tx, db, orderId, pending, createdAt);
  });
}

async function notifyReview(db, review) {
  const {id} = review;
  const data = review.data();
  if (!validId(id) || data?.orderId !== id || !validId(data.workshopId) ||
      !validId(data.customerId) || !Number.isInteger(data.rating) ||
      data.rating < 1 || data.rating > 5 || !(data.createdAt instanceof Timestamp) ||
      !(review.createTime instanceof Timestamp)) return;
  await db.runTransaction(async tx => {
    const [order, star] = await tx.getAll(
      db.doc(`orders/${id}`), db.doc(`workshopRatings/${data.workshopId}/stars/${id}`));
    const source = order.data();
    const pair = star.data();
    if (source?.workshopId !== data.workshopId || source.customerId !== data.customerId ||
        source.status !== 'completed' || !(source.customerReceivedAt instanceof Timestamp) ||
        source.customerReceivedAt.valueOf() > data.createdAt.valueOf() ||
        !star.exists || !review.createTime.isEqual(star.createTime) ||
        !review.createTime.isEqual(star.updateTime) ||
        pair?.rating !== data.rating || Object.keys(pair).length !== 1) return;
    await writeEvents(tx, db, id, [[data.workshopId, 'reviewReceived']], review.createTime);
  });
}

module.exports = { notifyOrder, notifyReview };
