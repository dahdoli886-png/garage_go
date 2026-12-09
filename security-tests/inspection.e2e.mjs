import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { setTimeout as delay } from 'node:timers/promises';
import { initializeApp, deleteApp } from 'firebase/app';
import { connectAuthEmulator, getAuth, signInWithEmailAndPassword } from 'firebase/auth';
import { getFunctions, connectFunctionsEmulator, httpsCallable } from 'firebase/functions';
import { collection, connectFirestoreEmulator, doc, getDoc, getDocs, getFirestore,
  orderBy, query, setDoc, updateDoc, where } from 'firebase/firestore';
import { assertFails } from '@firebase/rules-unit-testing';

const require = createRequire(new URL('../functions/package.json', import.meta.url));
const {initializeApp: initAdmin, deleteApp: deleteAdmin} = require('firebase-admin/app');
const {getAuth: adminAuth} = require('firebase-admin/auth');
const {getFirestore: adminFirestore, Timestamp} = require('firebase-admin/firestore');
const projectId = 'demo-garage-go';
const emulator = key => {
  const host = process.env[key];
  assert.match(host ?? '', /^127\.0\.0\.1:\d+$/);
  return host;
};
const authHost = emulator('FIREBASE_AUTH_EMULATOR_HOST');
const [dbHost, dbPort] = emulator('FIRESTORE_EMULATOR_HOST').split(':');
const apps = [];
let admin, customer, workshop, other, pending;
const password = 'Synthetic-Emulator-Password7!';

async function actor(uid, role, status) {
  const email = uid + '@example.test';
  await adminAuth(admin).createUser({uid, email, password, emailVerified: true});
  await adminFirestore(admin).doc('users/' + uid).set({role, status});
  const app = initializeApp({projectId, apiKey: 'demo-key'}, uid);
  apps.push(app);
  const auth = getAuth(app);
  connectAuthEmulator(auth, 'http://' + authHost, {disableWarnings: true});
  await signInWithEmailAndPassword(auth, email, password);
  const db = getFirestore(app);
  connectFirestoreEmulator(db, dbHost, Number(dbPort));
  const functions = getFunctions(app);
  connectFunctionsEmulator(functions, '127.0.0.1', 5007);
  return {db, invoke: async (name, data) => (await httpsCallable(functions, name)(data)).data};
}

before(async () => {
  admin = initAdmin({projectId}, 'f3-test');
  customer = await actor('f3Customer', 'customer', 'active');
  workshop = await actor('f3Workshop', 'workshop', 'approved');
  other = await actor('f3Other', 'customer', 'active');
  pending = await actor('f3Pending', 'workshop', 'pending');
});
after(async () => {
  await Promise.all(apps.map(deleteApp));
  if (admin) await deleteAdmin(admin);
});

const orderPath = order => 'orders/' + order;
const reportPath = (order, report) => orderPath(order) + '/inspectionReports/' + report;
const itemPath = (order, report, item) => reportPath(order, report) + '/items/' + item;
const seedOrder = (id, fields = {}) => adminFirestore(admin).doc(orderPath(id)).set({
  workshopId: 'f3Workshop', customerId: 'f3Customer', status: 'inspecting',
  remotePickup: false, ...fields,
});
const part = (n, condition = 'red') => ({id: 'part-' + n, name: 'Part ' + n, condition,
  notes: 'Workshop note', imageUrl: null, partPrice: condition === 'green' ? 0 : 10,
  laborCost: condition === 'green' ? 0 : 3, approvalStatus: condition === 'green' ? 'notRequired' : 'pending'});
const read = (actor, path) => getDoc(doc(actor.db, path));
const create = (actor, orderId, items) => actor.invoke('createInspectionReport', {orderId, items});
const decide = (actor, orderId, reportId, itemId, decision) =>
  actor.invoke('decideInspectionItem', {orderId, reportId, itemId, decision});
const move = (actor, orderId, status) => actor.invoke('transitionInspectionMaintenance', {orderId, status});
const denied = code => error => error.code === 'functions/' + code;

async function assertNotices(actor, uid, order, types) {
  const source = query(collection(actor.db, `users/${uid}/pickupNotifications`),
    where('orderId', '==', order));
  const deadline = Date.now() + 20000;
  while (Date.now() < deadline) {
    const notices = (await getDocs(source)).docs.map(doc => doc.data().type);
    if (types.every(type => notices.includes(type))) {
      assert.deepEqual(notices.sort(), [...types].sort());
      return;
    }
    await delay(200);
  }
  assert.fail('Missing inspection notifications: ' + types.join(', '));
}

test('5 and 10 items are created atomically and preserve green, red and orange states', {timeout: 60000}, async () => {
  for (const length of [5, 10]) {
    const order = 'size-' + length;
    await seedOrder(order);
    const parts = Array.from({length}, (_, n) => part(n, ['green', 'red', 'orange'][n % 3]));
    const {reportId} = await create(workshop, order, parts);
    const header = (await read(customer, reportPath(order, reportId))).data();
    assert.equal(header.schemaVersion, 2);
    assert.equal(header.itemCount, length);
    assert.equal(header.items, undefined);
    assert.equal(header.pendingCount, parts.filter(x => x.condition !== 'green').length);
    assert.equal((await read(workshop, orderPath(order))).data().inspectionReportId, reportId);
    const items = await getDocs(query(collection(customer.db, reportPath(order, reportId) + '/items'), orderBy('ordinal')));
    assert.deepEqual(items.docs.map(x => x.data().condition), parts.map(x => x.condition));
    await assert.rejects(create(workshop, order, parts), denied('already-exists'));
    await assertFails(getDocs(collection(other.db, reportPath(order, reportId) + '/items')));
  }
});

test('20 items support mixed decisions, immutable prices and a concurrent maintenance gate', {timeout: 120000}, async () => {
  const order = 'twenty';
  await seedOrder(order);
  const parts = Array.from({length: 20}, (_, n) => part(n, n === 19 ? 'green' : n % 2 ? 'orange' : 'red'));
  const {reportId} = await create(workshop, order, parts);
  const item = itemPath(order, reportId, parts[0].id);
  await assertFails(updateDoc(doc(customer.db, item), {partPrice: 1, approvalStatus: 'approved'}));
  await assertFails(updateDoc(doc(customer.db, item), {laborCost: 1, condition: 'green', notes: 'Changed'}));
  await assertFails(updateDoc(doc(workshop.db, item), {approvalStatus: 'approved'}));
  await assertFails(updateDoc(doc(workshop.db, reportPath(order, reportId)), {pendingCount: 0}));
  await assertFails(setDoc(doc(workshop.db, itemPath(order, reportId, 'forged')), part(50)));
  await assertFails(updateDoc(doc(workshop.db, orderPath(order)), {status: 'fixing'}));
  await assert.rejects(decide(workshop, order, reportId, parts[0].id, 'approved'), denied('permission-denied'));
  await assert.rejects(decide(other, order, reportId, parts[0].id, 'approved'), denied('permission-denied'));
  await assert.rejects(decide(customer, order, reportId, parts[19].id, 'approved'), denied('failed-precondition'));
  await assert.rejects(move(workshop, order, 'fixing'), denied('failed-precondition'));

  const first = await Promise.allSettled([
    decide(customer, order, reportId, parts[0].id, 'approved'),
    decide(customer, order, reportId, parts[0].id, 'approved'),
  ]);
  assert.equal(first.filter(x => x.status === 'fulfilled').length, 1);
  const mid = await Promise.allSettled([
    decide(customer, order, reportId, parts[1].id, 'rejected'),
    move(workshop, order, 'fixing'),
  ]);
  assert.equal(mid[0].status, 'fulfilled');
  assert.equal(mid[1].status, 'rejected');
  assert.equal((await read(workshop, orderPath(order))).data().status, 'inspecting');
  for (let n = 2; n < 18; n += 4) {
    await Promise.all(parts.slice(n, n + 4).map((item, i) =>
      decide(customer, order, reportId, item.id, (n + i) % 2 ? 'rejected' : 'approved')));
  }
  const [finalDecision, maintenance] = await Promise.allSettled([
    decide(customer, order, reportId, parts[18].id, 'approved'),
    move(workshop, order, 'fixing'),
  ]);
  assert.equal(finalDecision.status, 'fulfilled');
  const header = (await read(workshop, reportPath(order, reportId))).data();
  assert.equal(header.approvedCount, 10);
  assert.equal(header.pendingCount, 0);
  assert.equal(header.revision, 19);
  assert.equal((await read(customer, orderPath(order))).data().inspectionStatus, 'reviewed');
  if (maintenance.status === 'rejected') await move(workshop, order, 'fixing');
  assert.equal((await read(workshop, orderPath(order))).data().status, 'fixing');
  await assertFails(updateDoc(doc(workshop.db, item), {partPrice: 1000}));
  assert.equal((await read(customer, item)).data().partPrice, 10);
  await move(workshop, order, 'completed');
  assert.ok((await read(customer, orderPath(order))).data().completedAt);
  await assertNotices(customer, 'f3Customer', order,
    ['inspectionReady', 'maintenanceStarted', 'vehicleReady']);
  await assertNotices(workshop, 'f3Workshop', order, ['inspectionDecided']);
});

test('legacy reports larger than four keep their array and remote pickup stays gated', {timeout: 60000}, async () => {
  await seedOrder('before-delivery', {remotePickup: true, pickupStatus: 'approved'});
  await assert.rejects(create(workshop, 'before-delivery', [part(0)]), denied('failed-precondition'));
  await seedOrder('pending-shop', {workshopId: 'f3Pending'});
  await assert.rejects(create(pending, 'pending-shop', [part(0)]), denied('permission-denied'));
  await seedOrder('too-many');
  await assert.rejects(create(workshop, 'too-many', Array.from({length: 51}, (_, n) => part(n))), denied('invalid-argument'));
  await seedOrder('legacy', {status: 'pending_approval', inspectionReportId: 'legacy-report', inspectionStatus: 'awaitingApproval'});
  const items = Array.from({length: 10}, (_, n) => ({...part(n, n < 9 ? 'green' : 'orange'), originalField: n}));
  const path = reportPath('legacy', 'legacy-report');
  await adminFirestore(admin).doc(path).set({orderId: 'legacy', workshopId: 'f3Workshop',
    status: 'awaitingApproval', createdAt: Timestamp.now(), items});
  await decide(customer, 'legacy', 'legacy-report', 'part-9', 'rejected');
  const reviewed = (await read(customer, path)).data();
  assert.equal(reviewed.items.length, 10);
  assert.deepEqual(reviewed.items[9], {...items[9], approvalStatus: 'rejected'});
  await move(workshop, 'legacy', 'completed');
  assert.equal((await read(customer, orderPath('legacy'))).data().status, 'completed');
});
