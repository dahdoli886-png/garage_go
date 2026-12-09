import { after, before, beforeEach, test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { initializeTestEnvironment, assertFails } from '@firebase/rules-unit-testing';
import {
  collection, doc, getDoc, getDocs, query, where, orderBy, deleteDoc, runTransaction,
  serverTimestamp, setDoc, setLogLevel, Timestamp, updateDoc, writeBatch,
} from 'firebase/firestore';

setLogLevel('silent');
async function assertSucceeds(promise) {
  const call = new Error('Expected Firestore operation to succeed');
  try {
    return await promise;
  } catch (error) {
    throw new Error(error.message + '\n' + call.stack, {cause: error});
  }
}
const projectId = 'demo-garage-go';
const endpoint = process.env.FIRESTORE_EMULATOR_HOST;
assert.match(endpoint ?? '', /^127\.0\.0\.1:\d+$/, 'Run against the loopback Firestore emulator');
let env;
const now = Timestamp.fromMillis(1000);
const address = { cityArea: 'Amman', street: 'Street' };
const photos = ['https://example.test/one.jpg', 'https://example.test/two.jpg'];
const order = (overrides = {}) => ({
  customerId: 'c1', workshopId: 'w1', customerName: 'Customer',
  carBrand: 'Brand', carModel: 'Model', faultType: 'Fault', description: 'Description',
  issueImageUrl: '', status: 'pending', remotePickup: false, createdAt: now, ...overrides,
});
const part = (id, condition = 'red', approvalStatus = 'pending') => ({
  id, condition, approvalStatus, name: id, partPrice: condition === 'green' ? 0 : 20,
  laborCost: condition === 'green' ? 0 : 10, notes: '', imageUrl: null,
});
const profiles = {
  c1: {role: 'customer'}, c2: {role: 'customer'},
  w1: {role: 'workshop', status: 'approved'}, w2: {role: 'workshop', status: 'approved'},
  waiting: {role: 'workshop', status: 'pending'},
  d1: {role: 'driver', workshopId: 'w1', name: 'Driver One'},
  d2: {role: 'driver', workshopId: 'w1', name: 'Driver Two'},
  d3: {role: 'driver', workshopId: 'w2', name: 'Driver Three'},
};
const actor = id => env.authenticatedContext(id, {email: id + '@example.test', email_verified: true}).firestore();
const ref = (db, path) => doc(db, path);
const get = (db, path) => getDoc(ref(db, path));
const set = (db, path, value) => setDoc(ref(db, path), value);
const update = (db, path, value) => updateDoc(ref(db, path), value);
const stamp = () => serverTimestamp();
const taskPath = (id, key = 'remote') => 'users/' + id + '/pickupTasks/' + key;
const notice = (id, key) => 'users/' + id + '/pickupNotifications/' + key;
const event = (recipientId, type) => ({
  recipientId, type, orderId: 'remote', vehicle: 'Brand Model', createdAt: stamp(),
});
const sparkNotice = (recipientId, orderId, type) => [
  notice(recipientId, orderId + '_' + type), 'set',
  {recipientId, orderId, type, createdAt: stamp()},
];
const partial = (db, writes) => {
  const batch = writeBatch(db);
  for (const [path, kind, value] of writes) batch[kind](ref(db, path), value);
  return batch.commit();
};

before(async () => {
  env = await initializeTestEnvironment({
    projectId,
    firestore: {rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8')},
  });
});
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async context => {
    const db = context.firestore();
    for (const [id, data] of Object.entries(profiles)) await set(db, 'users/' + id, {uid: id, ...data});
    await set(db, 'directoryPublisherConfig/active', {
      enabled: true, contractVersion: 'users-status-v1', reviewsTrustedFrom: now,
    });
  for (const [id, approved] of [['w1', true], ['w2', true], ['waiting', false]]) {
    await set(db, 'workshopPublication/' + id, {approved, contractVersion: 'users-status-v1'});
    await set(db, 'workshopDirectory/' + id, {
      workshopId: id, displayName: 'Workshop ' + id, imageUrl: photos[0], approved,
      specializationIds: [], averageRating: null, reviewCount: 0,
    });
  }
  await set(db, 'users/c1/vehicles/v1', {brand: 'Brand'});
    await set(db, 'orders/drop', order());
    await set(db, 'orders/other', order({customerId: 'c2', workshopId: 'w2'}));
    await set(db, 'orders/remote', order({remotePickup: true, pickupAddress: address, vehiclePhotoUrls: photos}));
  });
});
after(async () => { await env?.cleanup(); });

test('a trusted operator can publish, refresh verified ratings, and withdraw with Firestore alone', async () => {
  const require = createRequire(new URL('../functions/package.json', import.meta.url));
  const {initializeApp, deleteApp} = require('firebase-admin/app');
  const {getFirestore} = require('firebase-admin/firestore');
  const {reconcileWorkshop, setPublicationApproval} = require('./publisher');
  const app = initializeApp({projectId}, 'spark-operator');
  try {
    const db = getFirestore(app);
    await db.doc('users/w1').update({name: 'Approved Workshop', licenseImageUrl: photos[0]});
    await db.doc('workshopDirectory/w1').delete();
    await setPublicationApproval(db, 'w1', {approved: true});
    const projection = 'workshopDirectory/w1';
    const customer = actor('c1');
    assert.equal((await reconcileWorkshop(db, 'w1', {reportOnly: true})).action, 'write');
    assert.equal((await db.doc(projection).get()).exists, false);
    await reconcileWorkshop(db, 'w1');
    assert.equal((await get(customer, projection)).data().displayName, 'Approved Workshop');
    assert.equal((await get(customer, projection)).data().licenseImageUrl, undefined);
    await assertFails(get(customer, 'users/w1'));

    await db.doc('orders/drop').update({
      status: 'completed', completedAt: now.toDate(), customerReceivedAt: now.toDate(),
    });
    await assertSucceeds(partial(customer, [
      ['serviceReviews/drop', 'set', {
        orderId: 'drop', customerId: 'c1', workshopId: 'w1',
        rating: 5, feedbackCategories: [], comment: '', createdAt: stamp(),
      }],
      ['workshopRatings/w1/stars/drop', 'set', {rating: 5}],
      sparkNotice('w1', 'drop', 'reviewReceived'),
    ]));
    await reconcileWorkshop(db, 'w1');
    const rating = (await get(customer, projection)).data();
    assert.equal(rating.averageRating, 5);
    assert.equal(rating.reviewCount, 1);
    await setPublicationApproval(db, 'w1', {approved: false});
    assert.equal((await db.doc(projection).get()).exists, false);
    await assertFails(set(customer, 'orders/withdrawn', order({createdAt: stamp()})));
  } finally {
    await deleteApp(app);
  }
});

test('profiles, signup and workshop approval do not permit client privilege escalation', async () => {
  const stranger = actor('new');
  const customer = {
    uid: 'new', name: 'New', email: 'new@example.test', phone: '', role: 'customer',
    profileImageUrl: '', preferredLang: 'en', createdAt: stamp(),
  };
  await assertFails(set(stranger, 'users/new', {...customer, role: 'admin'}));
  await assertFails(set(stranger, 'users/new', {...customer, role: 'driver', workshopId: 'w1'}));
  await assertSucceeds(set(stranger, 'users/new', customer));
  await assertSucceeds(update(stranger, 'users/new', {name: 'Edited'}));
  await assertFails(update(stranger, 'users/new', {role: 'workshop'}));
  await assertFails(deleteDoc(ref(stranger, 'users/new')));
  await assertFails(update(actor('waiting'), 'users/waiting', {status: 'approved'}));
  await assertFails(update(actor('d1'), 'users/d1', {workshopId: 'w2'}));
  await assertFails(set(actor('w1'), 'users/arbitrary', {uid: 'arbitrary', ...profiles.d1}));
  await assertFails(get(actor('c1'), 'users/w1'));
  await assertFails(getDocs(query(collection(actor('c1'), 'users'), where('role', '==', 'workshop'))));
});

test('vehicle, order, driver, analytics queries are isolated by identity', async () => {
  const c = actor('c1'), w = actor('w1');
  await assertSucceeds(get(c, 'users/c1/vehicles/v1'));
  await assertFails(get(actor('c2'), 'users/c1/vehicles/v1'));
  await assertFails(get(w, 'users/c1/vehicles/v1'));
  await assertFails(get(c, 'orders/other'));
  await assertFails(get(env.authenticatedContext('c1', {email_verified: false}).firestore(), 'orders/drop'));
  await assertFails(get(w, 'orders/other'));
  await assertFails(get(actor('d1'), 'orders/remote'));
  await assertFails(get(env.unauthenticatedContext().firestore(), 'orders/drop'));
  await assertSucceeds(getDocs(query(collection(c, 'orders'), where('customerId', '==', 'c1'),
    where('status', '==', 'completed'))));
  await assertSucceeds(getDocs(query(collection(w, 'orders'), where('workshopId', '==', 'w1'),
    orderBy('createdAt', 'desc'))));
  await assertFails(getDocs(collection(w, 'orders')));
  await assertFails(getDocs(query(collection(c, 'orders'), where('customerId', '==', 'c2'))));
  await assertSucceeds(getDocs(query(collection(w, 'users'), where('role', '==', 'driver'),
    where('workshopId', '==', 'w1'))));
  await assertFails(get(w, 'users/d3'));
  await assertFails(getDocs(query(collection(w, 'users'), where('role', '==', 'driver'))));
});

test('a driver loses access to a former workshop task after a trusted profile change', async () => {
  await assign();
  const driver = actor('d1'), previousWorkshop = actor('w1');
  const tasks = collection(driver, 'users/d1/pickupTasks');
  const list = workshopId => getDocs(query(tasks,
    where('assignedDriverId', '==', 'd1'), where('workshopId', '==', workshopId)));
  await assertSucceeds(get(driver, taskPath('d1')));
  await assertSucceeds(list('w1'));
  await assertFails(update(driver, 'users/d1', {workshopId: 'w2'}));
  await assertFails(update(previousWorkshop, 'users/d1', {workshopId: 'w2'}));
  await env.withSecurityRulesDisabled(context => update(context.firestore(), 'users/d1', {workshopId: 'w2'}));
  await assertFails(get(driver, taskPath('d1')));
  await assertFails(list('w1'));
  assert.equal((await assertSucceeds(list('w2'))).empty, true);
  await assertSucceeds(get(previousWorkshop, taskPath('d1')));
});

test('vehicle edits preserve identity, legacy metadata and historical order details', async () => {
  const customer = actor('c1');
  const path = 'users/c1/vehicles/legacy';
  const original = {brand: 'Brand', model: 'Model', year: 2020, plateNumber: 'A1',
    createdAt: now, legacyField: true};
  const historical = order({vehicleId: 'legacy'});
  await env.withSecurityRulesDisabled(async context => {
    await set(context.firestore(), path, original);
    await set(context.firestore(), 'orders/vehicleHistory', historical);
  });
  const changes = {brand: 'New brand', model: 'New model', year: '٢٠٢١', plateNumber: 'B2'};
  await assertFails(update(actor('c2'), path, changes));
  await assertFails(update(actor('w1'), path, changes));
  await assertFails(update(customer, path, {...changes, createdAt: stamp()}));
  await assertFails(update(customer, path, {...changes, legacyField: false}));
  await assertFails(update(customer, path, {...changes, brand: '   '}));
  await assertFails(update(customer, path, {...changes, year: '20AB'}));
  await assertSucceeds(update(customer, path, changes));
  assert.deepEqual((await get(customer, path)).data(), {...original, ...changes});
  assert.deepEqual((await get(customer, 'orders/vehicleHistory')).data(), historical);
});

test('workshop history isolates terminal orders and linked reports without reopening them', async () => {
  const statuses = ['completed', 'cancelled'];
  const paths = ['orders/previous', 'orders/cancelled'];
  const report = paths[0] + '/inspectionReports/final';
  await env.withSecurityRulesDisabled(async context => {
    const db = context.firestore();
    await set(db, paths[0], order({status: 'completed', completedAt: now,
      inspectionReportId: 'final', inspectionStatus: 'reviewed'}));
    const {createdAt, ...undated} = order({status: 'cancelled'});
    await set(db, paths[1], undated);
    await set(db, 'orders/otherHistory', order({workshopId: 'w2', status: 'completed'}));
    await set(db, report, {orderId: 'previous', workshopId: 'w1', status: 'reviewed',
      items: [part('repair', 'red', 'approved')], createdAt: now});
  });
  const workshop = actor('w1');
  const history = (db, id) => getDocs(query(collection(db, 'orders'),
    where('workshopId', '==', id), where('status', 'in', statuses)));
  const result = await assertSucceeds(history(workshop, 'w1'));
  assert.deepEqual(result.docs.map(document => document.id).sort(), ['cancelled', 'previous']);
  await assertFails(history(workshop, 'w2'));
  await assertFails(get(actor('w2'), paths[0]));
  await assertSucceeds(get(workshop, report));
  await assertFails(get(actor('w2'), report));
  for (const path of paths) {
    await assertFails(update(workshop, path, {status: 'accepted'}));
    await assertFails(update(workshop, path, {description: 'Rewritten'}));
  }
  await assertFails(update(workshop, report, {items: [part('repair', 'red', 'rejected')]}));
});

test('inbox recipients can change read state only and cannot forge trusted events', async () => {
  const customer = actor('c1'), other = actor('c2'), workshop = actor('w1');
  const path = notice('c1', 'accepted');
  await env.withSecurityRulesDisabled(context => set(context.firestore(), path, {
    recipientId: 'c1', orderId: 'drop', type: 'orderAccepted', createdAt: now,
  }));
  await assertSucceeds(getDocs(collection(customer, 'users/c1/pickupNotifications')));
  await assertFails(get(other, path));
  await assertFails(get(workshop, path));
  await assertFails(update(other, path, {readAt: stamp()}));
  await assertFails(update(customer, path, {type: 'vehicleReady', readAt: stamp()}));
  await assertFails(update(customer, path, {orderId: 'other'}));
  await assertFails(update(customer, path, {readAt: now}));
  await assertFails(deleteDoc(ref(customer, path)));
  await assertFails(set(customer, notice('c1', 'forged'), event('c1', 'ratingReminder')));
  await assertFails(set(workshop, notice('c1', 'forged'), event('c1', 'orderAccepted')));
  await assertSucceeds(update(customer, path, {readAt: stamp()}));
  assert.ok((await get(customer, path)).data().readAt instanceof Timestamp);
  await assertSucceeds(update(customer, path, {readAt: null}));
  assert.equal((await get(customer, path)).data().readAt, null);
});

test('order creation validates ownership, approved destination, original photos and initial state', async () => {
  const c = actor('c1');
  const input = order({createdAt: stamp(), vehicleId: 'v1'});
  await assertFails(partial(c, [sparkNotice('w1', 'valid', 'newRequest')]));
  await assertFails(partial(c, [['orders/valid', 'set', input], sparkNotice('w2', 'valid', 'newRequest')]));
  await assertSucceeds(partial(c, [['orders/valid', 'set', input], sparkNotice('w1', 'valid', 'newRequest')]));
  await assertSucceeds(get(actor('w1'), notice('w1', 'valid_newRequest')));
  await assertFails(partial(c, [sparkNotice('w1', 'valid', 'newRequest')]));
  await assertSucceeds(set(c, 'orders/validRemote', {...input, remotePickup: true,
    pickupAddress: address, vehiclePhotoUrls: photos}));
  await assertFails(set(actor('c2'), 'orders/wrongCustomer', input));
  await assertFails(set(c, 'orders/wrongVehicle', {...input, vehicleId: 'unknown'}));
  await assertFails(set(c, 'orders/pendingShop', {...input, workshopId: 'waiting'}));
  await assertFails(set(c, 'orders/preforged', {...input, pickupStatus: 'delivered'}));
  await assertFails(set(c, 'orders/noPhotos', {...input, remotePickup: true,
    pickupAddress: address, vehiclePhotoUrls: [photos[0]]}));
});

test('acceptance and cancellation race commits one legal result', async () => {
  const contenders = [['c1', 'cancelled'], ['w1', 'accepted']];
  await assertFails(update(actor('c2'), 'orders/drop', {status: 'cancelled'}));
  await assertFails(update(actor('w2'), 'orders/drop', {status: 'accepted'}));
  for (let attempt = 0; attempt < 3; attempt++) {
    const key = 'orders/race' + attempt;
    await env.withSecurityRulesDisabled(context => set(context.firestore(), key, order()));
    const outcomes = await Promise.allSettled(contenders.map(([id, status]) => {
      const db = actor(id);
      return runTransaction(db, async tx => {
        const item = await tx.get(ref(db, key));
        if (item.data().status !== 'pending') throw Error('Order is no longer pending');
        tx.update(item.ref, {status});
        return status;
      });
    }));
    const winners = outcomes.filter(result => result.status === 'fulfilled');
    assert.equal(winners.length, 1);
    assert.equal((await get(actor('c1'), key)).data().status, winners[0].value);
    await assertFails(update(actor('w1'), key, {status: 'accepted'}));
    await assertFails(update(actor('c1'), key, {status: 'cancelled'}));
  }
});

async function assign() {
  const w = actor('w1');
  await assertSucceeds(update(w, 'orders/remote', {status: 'accepted', pickupStatus: 'awaitingDriver'}));
  await assertFails(update(w, 'orders/remote', {status: 'inspecting'}));
  await assertFails(update(actor('c1'), 'orders/remote', {status: 'cancelled'}));
  const pair = driver => [
    ['orders/remote', 'update', {assignedDriverId: driver, assignedDriverName: 'Driver One',
      pickupStatus: 'assigned', pickupAssignedAt: stamp()}],
    [taskPath(driver), 'set', {assignedDriverId: driver, workshopId: 'w1', pickupStatus: 'assigned',
      carBrand: 'Brand', carModel: 'Model', remotePickup: true, pickupAddress: address,
      vehiclePhotoUrls: photos, assignedAt: stamp()}],
  ];
  await assertFails(partial(w, pair('d1').slice(0, 1)));
  await assertFails(partial(w, pair('d3')));
  await assertSucceeds(partial(w, [...pair('d1'),
    sparkNotice('c1', 'remote', 'driverAssigned'), sparkNotice('d1', 'remote', 'taskAssigned')]));
  await assertFails(partial(w, pair('d1')));
}
const paired = (fields, extraOrder = {}, extraTask = {}) => [
  ['orders/remote', 'update', {...fields, ...extraOrder}],
  [taskPath('d1'), 'update', {...fields, ...extraTask}],
];
const verification = (condition, evidence) => [
  ...paired({pickupStatus: 'awaitingWorkshopApproval', pickupCondition: condition,
    discrepancyPhotoUrls: evidence, pickupVerificationNotes: '', pickupVerifiedAt: stamp()}),
  [notice('w1', 'remote_verification'), 'set', event('w1', 'verificationSubmitted')],
];
const decision = approve => {
  const result = approve ? 'approved' : 'rejected';
  return [...paired({pickupStatus: result, pickupDecision: result,
    pickupDecisionAt: stamp(), pickupDecidedBy: 'w1'}, approve ? {} : {status: 'cancelled'}),
    [notice('d1', 'remote_decision'), 'set', event('d1', approve ? 'pickupApproved' : 'pickupRejected')],
    sparkNotice('c1', 'remote', approve ? 'customerPickupApproved' : 'customerPickupRejected')];
};
const delivery = () => [
  ...paired({pickupStatus: 'delivered', deliveredAt: stamp()}, {}, {completed: true}),
  [notice('w1', 'remote_delivery'), 'set', event('w1', 'pickupDelivered')],
];

for (const approve of [true, false]) test('pickup pairs, photos, decision and recipient isolation: ' + approve, async () => {
  await assign();
  const d = actor('d1'), w = actor('w1');
  await assertSucceeds(get(d, taskPath('d1')));
  await assertSucceeds(get(w, taskPath('d1')));
  await assertFails(get(actor('w2'), taskPath('d1')));
  await assertFails(get(actor('d2'), taskPath('d1')));
  await assertFails(get(d, 'orders/remote'));
  await assertSucceeds(getDocs(query(collection(d, 'users/d1/pickupTasks'),
    where('assignedDriverId', '==', 'd1'), where('workshopId', '==', 'w1'))));
  await assertFails(partial(d, delivery()));
  const arrival = paired({pickupStatus: 'arrived', pickupArrivedAt: stamp()});
  await assertFails(partial(d, arrival.slice(0, 1)));
  await assertFails(partial(d, arrival.slice(1)));
  await assertFails(partial(actor('d2'), arrival));
  await assertSucceeds(partial(d, arrival));
  await assertFails(partial(d, verification('nonMatching', [])));
  await assertFails(partial(d, verification('nonMatching', [photos[0]])));
  const evidence = Array.from({length: 6}, (_, n) => 'https://example.test/new-' + n + '.jpg');
  await assertFails(partial(d, verification('nonMatching', [...evidence, 'https://example.test/extra.jpg'])));
  const work = verification(approve ? 'matching' : 'nonMatching', approve ? [] : evidence);
  const forgedEvent = [...work.slice(0, 2), [work[2][0], 'set', {...work[2][2], vehicle: 'Forged'}]];
  await assertFails(partial(d, forgedEvent));
  await assertFails(partial(d, work.slice(0, 2)));
  await assertFails(partial(d, work.map(([p, k, v], i) => [p, k, i === 0 ? {...v, vehiclePhotoUrls: []} : v])));
  await assertSucceeds(partial(d, work));
  await assertSucceeds(get(w, notice('w1', 'remote_verification')));
  await assertFails(get(d, notice('w1', 'remote_verification')));
  await assertFails(partial(d, delivery()));
  await assertFails(partial(actor('w2'), decision(approve)));
  await assertFails(partial(w, decision(approve).slice(0, 2)));
  await assertSucceeds(partial(w, decision(approve)));
  await assertFails(partial(w, decision(approve)));
  await assertSucceeds(get(d, notice('d1', 'remote_decision')));
  await assertFails(get(actor('d2'), notice('d1', 'remote_decision')));
  await assertFails(set(d, notice('w1', 'invented'), event('w1', 'pickupDelivered')));
  await assertFails(update(w, 'orders/remote', {status: 'inspecting'}));
  if (!approve) {
    assert.equal((await get(w, 'orders/remote')).data().status, 'cancelled');
    await assertFails(partial(d, delivery()));
    return;
  }
  await assertFails(partial(actor('d2'), delivery()));
  await assertSucceeds(partial(d, delivery()));
  await assertFails(partial(d, delivery()));
  await assertSucceeds(get(w, notice('w1', 'remote_delivery')));
  assert.equal((await get(w, 'orders/remote')).data().status, 'accepted');
  assert.equal((await get(d, taskPath('d1'))).data().completed, true);
  await assertSucceeds(update(w, 'orders/remote', {status: 'inspecting'}));
});

test('F3 permits one customer decision at a time and freezes financial data', async () => {
  const w = actor('w1'), c = actor('c1');
  const rid = 'orders/drop/inspectionReports/r';
  await assertSucceeds(partial(w, [
    ['orders/drop', 'update', {status: 'accepted'}],
    sparkNotice('c1', 'drop', 'orderAccepted'),
  ]));
  await assertSucceeds(update(w, 'orders/drop', {status: 'inspecting'}));
  const items = [part('first'), part('second', 'orange'), part('third', 'green', 'notRequired')];
  const report = {orderId: 'drop', workshopId: 'w1', status: 'awaitingApproval', createdAt: now, items};
  const link = ['orders/drop', 'update', {inspectionReportId: 'r', inspectionStatus: 'awaitingApproval'}];
  await assertFails(set(w, rid, report));
  await assertFails(partial(w, [link, [rid, 'set', {...report, items: [items[0], items[0]]}]]));
  await assertFails(partial(w, [link, [rid, 'set', {...report, items: [{...items[0], approvalStatus: 'approved'}]}]]));
  await assertSucceeds(partial(w, [link, [rid, 'set', report], sparkNotice('c1', 'drop', 'inspectionReady')]));
  await assertSucceeds(get(c, rid));
  await assertFails(get(actor('c2'), rid));
  await assertFails(get(actor('d1'), rid));
  await assertFails(update(w, 'orders/drop', {status: 'fixing'}));
  const vote = (parts, status) => [[rid, 'update', {items: parts, status}],
    ['orders/drop', 'update', {inspectionStatus: status}]];
  const approved = [{...items[0], approvalStatus: 'approved'}, ...items.slice(1)];
  const finished = [approved[0], {...items[1], approvalStatus: 'rejected'}, items[2]];
  await assertFails(partial(c, vote(finished, 'reviewed')));
  await assertFails(partial(w, vote(approved, 'awaitingApproval')));
  await assertFails(partial(c, vote([{...approved[0], laborCost: 1}, ...items.slice(1)], 'awaitingApproval')));
  await assertSucceeds(partial(c, vote(approved, 'awaitingApproval').slice(0, 1)));
  await assertFails(partial(c, vote(approved, 'awaitingApproval')));
  await assertFails(partial(c, vote(finished, 'reviewed').slice(0, 1)));
  await assertSucceeds(partial(c, [...vote(finished, 'reviewed'), sparkNotice('w1', 'drop', 'inspectionDecided')]));
  await assertFails(update(c, rid, {items: approved}));
  await assertFails(update(w, 'orders/drop', {status: 'completed', completedAt: stamp()}));
  await assertSucceeds(partial(w, [
    ['orders/drop', 'update', {status: 'fixing'}],
    sparkNotice('c1', 'drop', 'maintenanceStarted'),
  ]));
  await assertSucceeds(partial(w, [
    ['orders/drop', 'update', {status: 'completed', completedAt: stamp()}],
    sparkNotice('c1', 'drop', 'vehicleReady'),
  ]));
});

test('receipt and paired rating records enforce identity, integrity and public/private separation', async () => {
  const w = actor('w1'), c = actor('c1'), other = actor('c2');
  await env.withSecurityRulesDisabled(context => update(context.firestore(), 'orders/drop', {status: 'completed'}));
  const reviewPath = 'serviceReviews/drop', starPath = 'workshopRatings/w1/stars/drop';
  const review = {orderId: 'drop', customerId: 'c1', workshopId: 'w1', rating: 5, feedbackCategories: [],
    comment: '', createdAt: stamp()};
  const submit = (db, data = review, rating = 5) =>
    partial(db, [[reviewPath, 'set', data], [starPath, 'set', {rating}],
      sparkNotice('w1', 'drop', 'reviewReceived')]);
  await assertSucceeds(get(c, reviewPath)); // The app watches the initially absent document.
  await assertSucceeds(get(c, starPath));
  await assertFails(submit(c));
  await assertFails(update(w, 'orders/drop', {customerReceivedAt: stamp()}));
  await assertFails(update(other, 'orders/drop', {customerReceivedAt: stamp()}));
  await assertSucceeds(partial(c, [
    ['orders/drop', 'update', {customerReceivedAt: stamp()}],
    sparkNotice('c1', 'drop', 'ratingReminder'),
    sparkNotice('w1', 'drop', 'receiptConfirmed'),
  ]));
  await assertFails(partial(c, [sparkNotice('c1', 'drop', 'ratingReminder')]));
  await assertFails(update(c, 'orders/drop', {customerReceivedAt: stamp()}));
  await assertFails(submit(other));
  await assertFails(submit(c, {...review, rating: 8}, 8));
  await assertFails(submit(c, {...review, rating: 2}, 2));
  await assertFails(submit(c, {...review, feedbackCategories: ['pickupDelivery']}));
  await assertFails(submit(c, review, 4));
  await assertFails(set(c, starPath, {rating: 5}));
  await assertFails(set(c, reviewPath, review));
  await assertSucceeds(submit(c));
  await assertFails(submit(c));
  await assertFails(update(w, reviewPath, {rating: 1}));
  await assertSucceeds(get(c, reviewPath));
  await assertSucceeds(get(w, reviewPath));
  await assertFails(get(other, reviewPath));
  await assertFails(get(actor('d1'), reviewPath));
  await assertFails(get(other, starPath));
  await assertFails(getDocs(collection(other, 'workshopRatings/w1/stars')));
  assert.deepEqual((await get(c, starPath)).data(), {rating: 5});
  assert.equal((await get(other, 'workshopDirectory/w1')).data().reviewCount, 0);
  await assertSucceeds(getDocs(query(collection(w, 'serviceReviews'), where('workshopId', '==', 'w1'))));
  await assertFails(getDocs(query(collection(actor('w2'), 'serviceReviews'), where('workshopId', '==', 'w1'))));
});

test('F3 at the local item limit supports a final decision and no-repair completion', async () => {
  const w = actor('w1'), c = actor('c1');
  const rid = 'orders/drop/inspectionReports/r';
  const healthyItems = Array.from({length: 3}, (_, n) => part('healthy' + n, 'green', 'notRequired'));
  const items = [...healthyItems, part('last')];
  await assertSucceeds(update(w, 'orders/drop', {status: 'accepted'}));
  await assertSucceeds(update(w, 'orders/drop', {status: 'inspecting'}));
  const report = {orderId: 'drop', workshopId: 'w1', status: 'awaitingApproval', createdAt: now, items};
  const link = ['orders/drop', 'update', {inspectionReportId: 'r', inspectionStatus: 'awaitingApproval'}];
  await assertFails(partial(w, [link, [rid, 'set', {...report, items: [...items, part('extra')]}]]));
  await assertSucceeds(partial(w, [link, [rid, 'set', report]]));
  await assertSucceeds(partial(c, [
    [rid, 'update', {items: [...healthyItems, part('last', 'red', 'rejected')], status: 'reviewed'}],
    ['orders/drop', 'update', {inspectionStatus: 'reviewed'}],
  ]));
  await assertFails(update(w, 'orders/drop', {status: 'fixing'}));
  await assertSucceeds(update(w, 'orders/drop', {status: 'completed', completedAt: stamp()}));
});

test('trusted historical inspection summaries allow maintenance without allowing client edits', async () => {
  const workshop = actor('w1'), customer = actor('c1');
  const orderPath = 'orders/drop', reportPath = orderPath + '/inspectionReports/history';
  const start = {status: 'fixing'};
  await env.withSecurityRulesDisabled(async context => {
    const db = context.firestore();
    await update(db, orderPath, {
      status: 'pending_approval', inspectionReportId: 'history', inspectionStatus: 'awaitingApproval',
    });
    await set(db, reportPath, {
      orderId: 'drop', workshopId: 'w1', schemaVersion: 2, status: 'awaitingApproval',
      itemCount: 20, pendingCount: 1, approvedCount: 1, revision: 1,
    });
  });
  await assertFails(update(workshop, orderPath, start));
  await assertFails(update(customer, reportPath, {pendingCount: 0, status: 'reviewed'}));
  await env.withSecurityRulesDisabled(async context => {
    const db = context.firestore();
    await update(db, reportPath, {pendingCount: 0, status: 'reviewed'});
    await update(db, orderPath, {inspectionStatus: 'reviewed'});
  });
  await assertFails(update(actor('w2'), orderPath, start));
  await assertFails(update(workshop, orderPath, {status: 'completed', completedAt: stamp()}));
  await assertSucceeds(update(workshop, orderPath, start));
  await assertSucceeds(update(workshop, orderPath, {status: 'completed', completedAt: stamp()}));
});

test('pending workshop registration and authenticated support use constrained records', async () => {
  const shop = actor('newShop'), customer = actor('c1');
  const registration = {
    uid: 'newShop', name: 'Shop', email: 'newShop@example.test', phone: '',
    role: 'workshop', status: 'pending', licenseImageUrl: photos[0], shopImageUrl: photos[1],
    preferredLang: 'ar', createdAt: stamp(), specializationIds: ['brakes', 'tires'],
  };
  await assertFails(set(shop, 'users/newShop', {...registration, status: 'approved'}));
  await assertSucceeds(set(shop, 'users/newShop', registration));
  await assertSucceeds(get(shop, 'users/newShop'));
  const ticket = {userId: 'c1', email: 'c1@example.test', message: 'Help', status: 'pending', createdAt: stamp()};
  await assertFails(set(actor('c2'), 'support_tickets/support', ticket));
  await assertFails(set(env.unauthenticatedContext().firestore(), 'support_tickets/support', ticket));
  await assertSucceeds(set(customer, 'support_tickets/support', ticket));
  await assertFails(get(customer, 'support_tickets/support'));
});

test('public directory reveals only published projections and hides private profiles and reviews', async () => {
  const guest = env.unauthenticatedContext().firestore();
  const c = actor('c1');
  const visible = await assertSucceeds(getDocs(query(collection(guest, 'workshopDirectory'),
    where('approved', '==', true))));
  assert.deepEqual(visible.docs.map(x => x.id).sort(), ['w1', 'w2']);
  assert.deepEqual(Object.keys(visible.docs[0].data()).sort(),
    ['approved', 'averageRating', 'displayName', 'imageUrl', 'reviewCount', 'specializationIds', 'workshopId']);
  await assertSucceeds(getDocs(query(collection(c, 'workshopDirectory'), where('approved', '==', true),
    where('specializationIds', 'array-contains', 'brakes'),
    orderBy('averageRating', 'desc'), orderBy('reviewCount', 'desc'))));
  await assertFails(getDocs(collection(guest, 'workshopDirectory')));
  await assertFails(get(guest, 'workshopDirectory/waiting'));
  await assertFails(get(c, 'users/w1'));
  await assertFails(getDocs(collection(guest, 'workshopRatings/w1/stars')));
  await assertFails(get(c, 'serviceReviews/other'));
});

test('workshop owners can edit only their own private specialization list', async () => {
  const w = actor('w1');
  await assertSucceeds(update(w, 'users/w1', {specializationIds: ['brakes', 'engineAndTransmission']}));
  await assertSucceeds(update(w, 'users/w1', {specializationIds: []}));
  await assertSucceeds(update(actor('waiting'), 'users/waiting', {specializationIds: ['tires']}));
  await assertFails(update(w, 'users/w2', {specializationIds: ['brakes']}));
  await assertFails(update(w, 'users/w1', {specializationIds: ['brakes', 'brakes']}));
  await assertFails(update(w, 'users/w1', {specializationIds: ['unknown']}));
  await assertFails(update(w, 'users/w1', {specializationIds: 'brakes'}));
  await assertFails(update(actor('c1'), 'users/c1', {specializationIds: ['brakes']}));
  await assertFails(update(actor('waiting'), 'users/waiting', {status: 'approved', specializationIds: ['brakes']}));
});

test('clients cannot publish directory data or forge ratings, and only published destinations accept new orders', async () => {
  const c = actor('c1'), w = actor('w1');
  await assertFails(update(w, 'workshopDirectory/w1', {averageRating: 5, reviewCount: 100}));
  await assertFails(update(w, 'workshopDirectory/w2', {displayName: 'Forged'}));
  await assertFails(update(actor('waiting'), 'workshopDirectory/waiting', {approved: true}));
  await assertFails(set(w, 'workshopDirectory/spoof', {workshopId: 'w1', approved: true}));
  await assertFails(deleteDoc(ref(w, 'workshopDirectory/w1')));
  await assertFails(update(c, 'workshopDirectory/w1', {reviewCount: 100}));
  await assertSucceeds(set(c, 'orders/publicSelection', order({createdAt: stamp()})));
  await env.withSecurityRulesDisabled(async context => {
    const db = context.firestore();
    await update(db, 'workshopDirectory/w1', {averageRating: 4.5, reviewCount: 4});
  });
  assert.equal((await get(c, 'workshopDirectory/w1')).data().reviewCount, 4);
  await env.withSecurityRulesDisabled(context => update(context.firestore(), 'workshopDirectory/w1', {approved: false}));
  await assertFails(set(c, 'orders/withdrawn', order({createdAt: stamp()})));
  await assertSucceeds(get(c, 'orders/publicSelection'));
});
