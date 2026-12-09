'use strict';

const {FieldValue} = require('firebase-admin/firestore');
const {HttpsError} = require('firebase-functions/v2/https');

const MAX_ITEMS = 50;
const MAX_CHARGE = 1000000000000;
const STATES = ['pending', 'approved', 'rejected', 'notRequired'];
const CONDITIONS = ['red', 'orange', 'green'];

function fail(code, key) {
  throw new HttpsError(code, key, key);
}

function id(value) {
  return typeof value === 'string' && value.length <= 512 && value.trim() === value &&
    value.length > 0 && value !== '.' && value !== '..' && !value.includes('/') &&
    !/^__.*__$/.test(value);
}

function requireId(value) {
  if (!id(value)) fail('invalid-argument', 'f3_invalid_item');
  return value;
}

function actorUid(auth) {
  if (!auth || auth.token?.email_verified !== true || !id(auth.uid)) {
    fail('unauthenticated', 'f3_sign_in');
  }
  return auth.uid;
}

function readyForInspection(order) {
  return order.remotePickup !== true || order.pickupStatus === 'delivered';
}

function charge(value) {
  return Number.isFinite(value) && value >= 0 && value <= MAX_CHARGE;
}

function image(value) {
  if (value === null || value === undefined || value === '') return null;
  if (typeof value !== 'string' || value.length > 2048) fail('invalid-argument', 'f3_invalid_item');
  try {
    const url = new URL(value);
    if (url.protocol === 'https:' && url.hostname && !url.username && !url.password) return value;
  } catch {}
  fail('invalid-argument', 'f3_invalid_item');
}

function summarize(items) {
  let pendingCount = 0;
  let approvedCount = 0;
  for (const item of items) {
    if (item.approvalStatus === 'pending') pendingCount++;
    if (item.approvalStatus === 'approved') approvedCount++;
  }
  return {itemCount: items.length, pendingCount, approvedCount,
    status: pendingCount === 0 ? 'reviewed' : 'awaitingApproval'};
}

function validateExistingItems(items) {
  if (!Array.isArray(items) || items.length === 0) fail('failed-precondition', 'f3_invalid_report');
  const ids = new Set();
  for (const item of items) {
    if (!item || typeof item !== 'object' || !id(item.id) || ids.has(item.id) ||
        !CONDITIONS.includes(item.condition) || !STATES.includes(item.approvalStatus) ||
        !Number.isFinite(item.partPrice) || item.partPrice < 0 ||
        !Number.isFinite(item.laborCost) || item.laborCost < 0 ||
        !Number.isFinite(item.partPrice + item.laborCost) ||
        (item.condition === 'green'
          ? item.approvalStatus !== 'notRequired' || item.partPrice !== 0 || item.laborCost !== 0
          : item.approvalStatus === 'notRequired')) {
      fail('failed-precondition', 'f3_invalid_report');
    }
    ids.add(item.id);
  }
  return summarize(items);
}

function newItems(items) {
  if (!Array.isArray(items) || items.length < 1 || items.length > MAX_ITEMS) {
    fail('invalid-argument', 'f3_item_limit');
  }
  const ids = new Set();
  return items.map((item, ordinal) => {
    if (!item || typeof item !== 'object' || !id(item.id) || ids.has(item.id) ||
        typeof item.name !== 'string' || !item.name.trim() || item.name.length > 200 ||
        typeof item.notes !== 'string' || item.notes.length > 4000 ||
        !CONDITIONS.includes(item.condition) || !charge(item.partPrice) || !charge(item.laborCost) ||
        (item.condition === 'green'
          ? item.approvalStatus !== 'notRequired' || item.partPrice !== 0 || item.laborCost !== 0
          : item.approvalStatus !== 'pending')) {
      fail('invalid-argument', 'f3_invalid_item');
    }
    ids.add(item.id);
    return {id: item.id, ordinal, name: item.name.trim(), condition: item.condition,
      imageUrl: image(item.imageUrl), notes: item.notes,
      partPrice: item.partPrice, laborCost: item.laborCost, approvalStatus: item.approvalStatus};
  });
}

function version(report) { return report.schemaVersion ?? 1; }

function validateHeader(report) {
  const {itemCount, pendingCount, approvedCount, revision, status} = report;
  if (!Number.isInteger(itemCount) || itemCount < 1 || itemCount > MAX_ITEMS ||
      !Number.isInteger(pendingCount) || pendingCount < 0 ||
      !Number.isInteger(approvedCount) || approvedCount < 0 || pendingCount + approvedCount > itemCount ||
      !Number.isInteger(revision) || revision < 0 || revision > itemCount ||
      status !== (pendingCount === 0 ? 'reviewed' : 'awaitingApproval')) {
    fail('failed-precondition', 'f3_invalid_report');
  }
  return report;
}

async function ownedOrder(tx, db, orderRef, uid, role) {
  const [orderSnap, actorSnap] = await tx.getAll(orderRef, db.collection('users').doc(uid));
  const order = orderSnap.data(), actor = actorSnap.data();
  if (!order || actor?.role !== role ||
      (role === 'workshop'
        ? actor.status !== 'approved' || order.workshopId !== uid
        : order.customerId !== uid)) {
    fail('permission-denied', 'f3_access_denied');
  }
  if (!readyForInspection(order)) fail('failed-precondition', 'f3_delivery_required');
  return order;
}

async function linkedReport(tx, orderRef, order, reportId) {
  if (!id(reportId) || order.inspectionReportId !== reportId) {
    fail('failed-precondition', 'f3_invalid_report');
  }
  const ref = orderRef.collection('inspectionReports').doc(reportId);
  const report = (await tx.get(ref)).data();
  if (!report || report.orderId !== orderRef.id || report.workshopId !== order.workshopId ||
      ![1, 2].includes(version(report)) || report.status !== order.inspectionStatus) {
    fail('failed-precondition', 'f3_invalid_report');
  }
  return {ref, report};
}

async function createReport(db, auth, data = {}) {
  const uid = actorUid(auth), orderId = requireId(data?.orderId);
  const items = newItems(data?.items);
  const state = summarize(items);
  const orderRef = db.collection('orders').doc(orderId);
  const reportRef = orderRef.collection('inspectionReports').doc();
  return db.runTransaction(async tx => {
    const order = await ownedOrder(tx, db, orderRef, uid, 'workshop');
    if (order.status !== 'inspecting') fail('failed-precondition', 'f3_status_unavailable');
    if (order.inspectionReportId != null && order.inspectionReportId !== '') {
      fail('already-exists', 'f3_report_exists');
    }
    tx.create(reportRef, {schemaVersion: 2, orderId, workshopId: uid, revision: 0,
      createdAt: FieldValue.serverTimestamp(), ...state});
    for (const item of items) tx.create(reportRef.collection('items').doc(item.id), item);
    tx.update(orderRef, {inspectionReportId: reportRef.id, inspectionStatus: state.status});
    return {reportId: reportRef.id};
  });
}

function selectedDecision(items, itemId, decision) {
  validateExistingItems(items);
  const selected = items.find(item => item.id === itemId);
  if (!selected || selected.approvalStatus !== 'pending') {
    fail('failed-precondition', 'f3_decision_unavailable');
  }
  return items.map(item => item.id === itemId ? {...item, approvalStatus: decision} : item);
}

async function decideItem(db, auth, data = {}) {
  const uid = actorUid(auth), orderId = requireId(data?.orderId);
  const reportId = requireId(data?.reportId), itemId = requireId(data?.itemId);
  const decision = data?.decision;
  if (!['approved', 'rejected'].includes(decision)) fail('invalid-argument', 'f3_invalid_item');
  const orderRef = db.collection('orders').doc(orderId);
  return db.runTransaction(async tx => {
    const order = await ownedOrder(tx, db, orderRef, uid, 'customer');
    if (!['inspecting', 'pending_approval'].includes(order.status) || order.inspectionStatus !== 'awaitingApproval') {
      fail('failed-precondition', 'f3_decision_unavailable');
    }
    const {ref, report} = await linkedReport(tx, orderRef, order, reportId);
    let status;
    if (version(report) === 2) {
      validateHeader(report);
      const itemRef = ref.collection('items').doc(itemId);
      const item = (await tx.get(itemRef)).data();
      if (!item || item.id !== itemId || !['red', 'orange'].includes(item.condition) ||
          item.approvalStatus !== 'pending' || !charge(item.partPrice) || !charge(item.laborCost)) {
        fail('failed-precondition', 'f3_decision_unavailable');
      }
      const pendingCount = report.pendingCount - 1;
      status = pendingCount === 0 ? 'reviewed' : 'awaitingApproval';
      tx.update(itemRef, {approvalStatus: decision});
      tx.update(ref, {pendingCount, status, revision: report.revision + 1,
        approvedCount: report.approvedCount + (decision === 'approved' ? 1 : 0)});
    } else {
      const items = selectedDecision(report.items, itemId, decision);
      status = summarize(items).status;
      tx.update(ref, {items, status});
    }
    if (status !== order.inspectionStatus) tx.update(orderRef, {inspectionStatus: status});
    return {status};
  });
}

async function moveMaintenance(db, auth, data = {}) {
  const uid = actorUid(auth), orderId = requireId(data?.orderId);
  const next = data?.status;
  if (!['fixing', 'completed'].includes(next)) fail('invalid-argument', 'f3_status_unavailable');
  const orderRef = db.collection('orders').doc(orderId);
  return db.runTransaction(async tx => {
    const order = await ownedOrder(tx, db, orderRef, uid, 'workshop');
    if (!(order.status === 'ready' && next === 'completed')) {
      if (!['inspecting', 'pending_approval', 'fixing'].includes(order.status)) {
        fail('failed-precondition', 'f3_status_unavailable');
      }
      const {report} = await linkedReport(tx, orderRef, order, order.inspectionReportId);
      const state = version(report) === 2 ? validateHeader(report) : validateExistingItems(report.items);
      if (report.status !== 'reviewed' || state.pendingCount !== 0) {
        fail('failed-precondition', 'f3_pending_decisions');
      }
      if (order.status !== 'fixing' ? next !== (state.approvedCount > 0 ? 'fixing' : 'completed')
          : next !== 'completed' || state.approvedCount === 0) {
        fail('failed-precondition', 'f3_status_unavailable');
      }
    }
    tx.update(orderRef, {status: next, ...(next === 'completed' ? {completedAt: FieldValue.serverTimestamp()} : {})});
    return {status: next};
  });
}

module.exports = {MAX_ITEMS, newItems, summarize, validateExistingItems, selectedDecision,
  actorUid, createReport, decideItem, moveMaintenance};
