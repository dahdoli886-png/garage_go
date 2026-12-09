'use strict';

const {initializeApp} = require('firebase-admin/app');
const {getFirestore} = require('firebase-admin/firestore');
const {onDocumentCreated, onDocumentWritten} = require('firebase-functions/v2/firestore');
const {onCall} = require('firebase-functions/v2/https');
const f3 = require('./inspection');
const {changed, reconcileAffected} = require('./publisher');
const {notifyOrder, notifyReview} = require('./notifications');

initializeApp();
const db = getFirestore();

const options = document => ({document, retry: true});
const source = event => [event.data?.before.data(), event.data?.after.data()];

exports.directoryProfileChanged = onDocumentWritten(options('users/{workshopId}'), async event => {
  const [before, after] = source(event);
  if (before?.role !== 'workshop' && after?.role !== 'workshop') return;
  if (changed(before, after, ['role', 'status', 'name', 'shopImageUrl', 'specializationIds'])) {
    await reconcileAffected(db, event.params.workshopId);
  }
});

exports.directoryApprovalChanged = onDocumentWritten(
  options('workshopPublication/{workshopId}'),
  event => reconcileAffected(db, event.params.workshopId),
);

exports.directoryReviewChanged = onDocumentWritten(options('serviceReviews/{orderId}'), async event => {
  const [before, after] = source(event);
  await reconcileAffected(db, before?.workshopId, after?.workshopId);
});

exports.directoryReviewedOrderChanged = onDocumentWritten(options('orders/{orderId}'), async event => {
  const [before, after] = source(event);
  if (!changed(before, after, ['status', 'workshopId', 'customerId', 'completedAt', 'customerReceivedAt'])) return;
  if (!before?.customerReceivedAt && !after?.customerReceivedAt) return;
  const review = await db.collection('serviceReviews').doc(event.params.orderId).get();
  if (review.exists) await reconcileAffected(db, before?.workshopId, after?.workshopId, review.data().workshopId);
});

exports.orderNotificationsChanged = onDocumentWritten(options('orders/{orderId}'), event =>
  notifyOrder(db, event.params.orderId, ...source(event), event.data?.after.updateTime));

exports.reviewNotificationCreated = onDocumentCreated(options('serviceReviews/{orderId}'), event =>
  event.data && notifyReview(db, event.data));

exports.createInspectionReport = onCall(request => f3.createReport(db, request.auth, request.data));
exports.decideInspectionItem = onCall(request => f3.decideItem(db, request.auth, request.data));
exports.transitionInspectionMaintenance = onCall(request => f3.moveMaintenance(db, request.auth, request.data));
