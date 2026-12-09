import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { setTimeout as delay } from 'node:timers/promises';
import { initializeTestEnvironment, assertFails } from '@firebase/rules-unit-testing';
import {
  collection, doc, getDoc, getDocs, query, where, runTransaction, serverTimestamp, setLogLevel,
  setDoc, updateDoc, writeBatch,
} from 'firebase/firestore';

const require = createRequire(new URL('../functions/package.json', import.meta.url));
const {initializeApp, deleteApp} = require('firebase-admin/app');
const {getFirestore, Timestamp, FieldValue} = require('firebase-admin/firestore');
const {eligibleReview, reconcileWorkshop, setPublicationApproval} = require('./publisher');
const {runMigration} = require('./migrate');
const {notifyOrder} = require('./notifications');
setLogLevel('silent');
const projectId = 'demo-garage-go';
assert.match(process.env.FIRESTORE_EMULATOR_HOST ?? '', /^127\.0\.0\.1:\d+$/);
assert.match(process.env.FUNCTIONS_EMULATOR_HOST ?? '127.0.0.1:5007', /^127\.0\.0\.1:\d+$/);
let env, app, admin;
const publicPath = 'workshopDirectory/workshop';
const controlPath = 'workshopPublication/workshop';
const configPath = 'directoryPublisherConfig/active';
const image = 'https://images.example.test/shop.jpg';
const visible = db => query(collection(db, 'workshopDirectory'), where('approved', '==', true));
const client = id => env.authenticatedContext(id, {email: id + '@example.test', email_verified: true}).firestore();

before(async () => {
  env = await initializeTestEnvironment({
    projectId,
    firestore: {rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8')},
  });
  await env.clearFirestore();
  app = initializeApp({projectId}, 'directory-e2e');
  admin = getFirestore(app);
});
after(async () => {
  await env?.cleanup();
  if (app) await deleteApp(app);
});

async function waitFor(predicate, message) {
  const deadline = Date.now() + 30000;
  while (Date.now() < deadline) {
    const data = (await admin.doc(publicPath).get()).data();
    if (predicate(data)) return data;
    await delay(250);
  }
  assert.fail(message);
}

async function inbox(db, recipient, order, expected) {
  const path = 'users/' + recipient + '/pickupNotifications';
  const deadline = Date.now() + 20000;
  while (Date.now() < deadline) {
    const ready = await admin.collection(path).where('orderId', '==', order).get();
    if (expected.every(type => ready.docs.some(event => event.data().type === type))) {
      const records = await getDocs(query(collection(db, path), where('orderId', '==', order)));
      assert.deepEqual(records.docs.map(event => event.data().type).sort(), [...expected].sort());
      return records.docs;
    }
    await delay(150);
  }
  assert.fail('Missing inbox events for ' + order + ': ' + expected.join(', '));
}

async function createOrder(db, key) {
  await runTransaction(db, async tx => {
    const selected = await tx.get(doc(db, publicPath));
    assert.equal(selected.data().approved, true);
    tx.set(doc(db, 'orders/' + key), {
      customerId: 'customer', workshopId: selected.id, customerName: 'Test customer',
      carBrand: 'Brand', carModel: 'Model', faultType: 'Check', description: '', issueImageUrl: '',
      status: 'pending', remotePickup: false, createdAt: serverTimestamp(),
    });
  });
}

async function completeOrder(db, key) {
  const orderRef = doc(db, 'orders/' + key);
  const reportRef = doc(db, 'orders/' + key + '/inspectionReports/report');
  await updateDoc(orderRef, {status: 'accepted'});
  await updateDoc(orderRef, {status: 'inspecting'});
  const batch = writeBatch(db);
  batch.set(reportRef, {workshopId: 'workshop', orderId: key, status: 'reviewed',
    createdAt: serverTimestamp(), items: [{id: 'brakes', name: 'Brakes', condition: 'green',
      partPrice: 0, laborCost: 0, approvalStatus: 'notRequired', notes: '', imageUrl: null}]});
  batch.update(orderRef, {inspectionReportId: 'report', inspectionStatus: 'reviewed'});
  await batch.commit();
  await updateDoc(orderRef, {status: 'completed', completedAt: serverTimestamp()});
}

async function submitReview(db, key, rating) {
  await runTransaction(db, async tx => {
    const order = await tx.get(doc(db, 'orders/' + key));
    const review = await tx.get(doc(db, 'serviceReviews/' + key));
    const star = await tx.get(doc(db, 'workshopRatings/workshop/stars/' + key));
    assert.ok(order.data().customerReceivedAt);
    assert.equal(review.exists(), false);
    assert.equal(star.exists(), false);
    tx.set(review.ref, {orderId: key, workshopId: 'workshop', customerId: 'customer',
      rating, feedbackCategories: [], comment: 'Private review text', createdAt: serverTimestamp()});
    tx.set(star.ref, {rating});
  });
}

test('Functions and Firestore publish, accept real client reviews, and revoke without stale re-publication', {timeout: 95000}, async () => {
  const customer = client('customer'), other = client('other'), workshop = client('workshop');
  const guest = env.unauthenticatedContext().firestore();
  await admin.doc('users/customer').set({role: 'customer'});
  await admin.doc('users/other').set({role: 'customer'});
  await admin.doc('users/workshop').set({
    role: 'workshop', status: 'pending', name: 'Approved Test Workshop',
    shopImageUrl: image, licenseImageUrl: 'https://images.example.test/private.jpg', email: 'private@example.test',
  });
  await assertFails(updateDoc(doc(workshop, 'users/workshop'), {status: 'approved'}));
  await assertFails(setDoc(doc(workshop, controlPath), {approved: true, contractVersion: 'users-status-v1'}));
  await assertFails(setDoc(doc(workshop, configPath), {enabled: true, contractVersion: 'users-status-v1'}));
  await assertFails(setDoc(doc(workshop, publicPath), {approved: true, averageRating: 5}));
  await assert.rejects(setPublicationApproval(admin, 'workshop', {approved: true}));

  // Model a review that existed before the trusted rules cutover.
  await admin.doc('orders/legacy').set({status: 'completed', workshopId: 'workshop',
    customerId: 'customer', completedAt: Timestamp.fromMillis(1), customerReceivedAt: Timestamp.fromMillis(2)});
  const legacy = admin.batch();
  legacy.set(admin.doc('serviceReviews/legacy'), {orderId: 'legacy', workshopId: 'workshop',
    customerId: 'customer', rating: 1, createdAt: FieldValue.serverTimestamp()});
  legacy.set(admin.doc('workshopRatings/workshop/stars/legacy'), {rating: 1});
  await legacy.commit();
  await delay(25);
  await admin.doc('users/workshop').update({status: 'approved'});
  assert.equal((await reconcileWorkshop(admin, 'workshop')).reason, 'contract-unconfirmed');
  assert.equal((await admin.doc(publicPath).get()).exists, false);
  await admin.doc(configPath).set({enabled: true, contractVersion: 'users-status-v1', reviewsTrustedFrom: Timestamp.now()});
  assert.equal((await reconcileWorkshop(admin, 'workshop')).reason, 'not-approved');
  await setPublicationApproval(admin, 'workshop', {approved: true, publicStorefrontUrl: image});

  const published = await waitFor(d => d?.approved, 'approval trigger did not publish the directory');
  assert.deepEqual(published, {workshopId: 'workshop', displayName: 'Approved Test Workshop', imageUrl: image,
    specializationIds: [], approved: true, averageRating: null, reviewCount: 0});
  assert.deepEqual((await getDocs(visible(guest))).docs.map(item => item.id), ['workshop']);
  await assertFails(getDoc(doc(customer, 'users/workshop')));

  await updateDoc(doc(workshop, 'users/workshop'), {specializationIds: ['computerDiagnostics', 'brakes']});
  await waitFor(d => d?.specializationIds.length === 2, 'profile trigger did not publish specializations');
  const replacement = 'https://images.example.test/shop-new.jpg';
  await admin.doc('users/workshop').update({name: 'Updated Workshop', shopImageUrl: replacement});
  await waitFor(d => d?.displayName === 'Updated Workshop' && d.imageUrl === null,
    'profile trigger exposed the unconfirmed replacement storefront');
  await setPublicationApproval(admin, 'workshop', {approved: true, publicStorefrontUrl: replacement});
  await waitFor(d => d?.imageUrl === replacement, 'approval trigger did not publish reviewed storefront');
  await Promise.all([createOrder(customer, 'one'), createOrder(customer, 'two')]);
  await completeOrder(workshop, 'one');
  await completeOrder(workshop, 'two');
  await createOrder(customer, 'withdrawn');
  await updateDoc(doc(customer, 'orders/withdrawn'), {status: 'cancelled'});
  await inbox(workshop, 'workshop', 'withdrawn', ['newRequest', 'orderCancelled']);
  await createOrder(customer, 'declined');
  await updateDoc(doc(workshop, 'orders/declined'), {status: 'refused'});
  await inbox(customer, 'customer', 'declined', ['orderRefused']);
  await assertFails(updateDoc(doc(other, 'orders/one'), {customerReceivedAt: serverTimestamp()}));
  const beforeReceipt = (await admin.doc('orders/one').get()).data();
  const receiptBatch = writeBatch(customer);
  receiptBatch.update(doc(customer, 'orders/one'), {customerReceivedAt: serverTimestamp()});
  receiptBatch.set(doc(customer, 'users/customer/pickupNotifications/one_ratingReminder'), {
    recipientId: 'customer', orderId: 'one', type: 'ratingReminder', createdAt: serverTimestamp(),
  });
  await receiptBatch.commit();
  const receipt = await admin.doc('orders/one').get();
  const notices = await inbox(customer, 'customer', 'one', ['orderAccepted', 'vehicleReady', 'ratingReminder']);
  const reminder = notices.find(event => event.data().type === 'ratingReminder');
  assert.equal(reminder.id, 'one_ratingReminder');
  await updateDoc(reminder.ref, {readAt: serverTimestamp()});
  const readAt = (await getDoc(reminder.ref)).data().readAt;
  await Promise.all([1, 2].map(() =>
    notifyOrder(admin, 'one', beforeReceipt, receipt.data(), receipt.updateTime)));
  await inbox(customer, 'customer', 'one', ['orderAccepted', 'vehicleReady', 'ratingReminder']);
  assert.equal((await getDoc(reminder.ref)).data().readAt.isEqual(readAt), true);
  await assertFails(getDoc(doc(other, reminder.ref.path)));
  await updateDoc(doc(customer, 'orders/two'), {customerReceivedAt: serverTimestamp()});
  await assertFails(setDoc(doc(customer, 'workshopRatings/workshop/stars/one'), {rating: 5}));
  await Promise.all([submitReview(customer, 'one', 4), submitReview(customer, 'two', 5)]);
  await inbox(workshop, 'workshop', 'one', ['newRequest', 'receiptConfirmed', 'reviewReceived']);
  for (const key of ['one', 'two']) {
    const records = await admin.getAll(admin.doc('serviceReviews/' + key),
      admin.doc('orders/' + key), admin.doc('workshopRatings/workshop/stars/' + key), admin.doc(configPath));
    const [r, o, s, cfg] = records;
    const precision = value => value ? [value.seconds, value.nanoseconds] : null;
    assert.ok(eligibleReview(r, o, s, 'workshop', cfg.data().reviewsTrustedFrom),
      JSON.stringify({review: precision(r.createTime), reviewUpdate: precision(r.updateTime),
        reviewField: precision(r.data().createdAt), star: precision(s.createTime), starUpdate: precision(s.updateTime),
        receipt: precision(o.data().customerReceivedAt), completed: precision(o.data().completedAt),
        cutoff: precision(cfg.data().reviewsTrustedFrom)}));
  }

  const rated = await waitFor(d => d?.reviewCount === 2, 'review triggers did not publish both eligible ratings');
  assert.equal(rated.averageRating, 4.5);
  const stable = await Promise.all([reconcileWorkshop(admin, 'workshop'), reconcileWorkshop(admin, 'workshop')]);
  assert.deepEqual(stable.map(result => result.action), ['unchanged', 'unchanged']);
  const report = await runMigration(admin, true);
  assert.equal(report.mode, 'report-only');
  assert.equal(report.eligibleReviews, 2);
  assert.equal(report.excludedReviews, 1);
  await assertFails(getDoc(doc(guest, 'serviceReviews/one')));
  await assertFails(getDoc(doc(guest, 'workshopRatings/workshop/stars/one')));

  // A revoked profile is also hidden if the global switch is turned off
  // before queued trigger events have finished.
  await admin.doc(configPath).update({enabled: false});
  await assertFails(getDocs(visible(guest)));
  await setPublicationApproval(admin, 'workshop', {approved: false});
  assert.equal((await admin.doc(publicPath).get()).exists, false);
  await admin.doc(configPath).update({enabled: true});
  await reconcileWorkshop(admin, 'workshop');
  await assertFails(getDoc(doc(customer, publicPath)));
  assert.equal((await getDocs(visible(guest))).empty, true);
  await assertFails(setDoc(doc(customer, 'orders/revoked'), {
    customerId: 'customer', workshopId: 'workshop', customerName: 'Test customer',
    carBrand: 'Brand', carModel: 'Model', faultType: 'Check', description: '', issueImageUrl: '',
    status: 'pending', remotePickup: false, createdAt: serverTimestamp(),
  }));
});

test('authorized pickup transitions feed both the existing and expanded inbox', {timeout: 90000}, async () => {
  const customer = client('customer'), workshop = client('workshop'), driver = client('driver');
  await admin.doc('users/customer').set({role: 'customer'});
  await admin.doc('users/workshop').set({role: 'workshop', status: 'approved'});
  await admin.doc('users/driver').set({role: 'driver', workshopId: 'workshop', name: 'Driver'});
  const pickup = {carBrand: 'Brand', carModel: 'Model', remotePickup: true,
    pickupAddress: {cityArea: 'Amman', street: 'Street'},
    vehiclePhotoUrls: ['https://example.test/one.jpg', 'https://example.test/two.jpg']};
  for (const approved of [true, false]) {
    const key = approved ? 'pickup-approved' : 'pickup-declined';
    const order = db => doc(db, 'orders/' + key);
    const task = db => doc(db, 'users/driver/pickupTasks/' + key);
    const notice = (db, uid, suffix) => doc(db, 'users/' + uid + '/pickupNotifications/' + key + '_' + suffix);
    const payload = (recipientId, type) => ({
      recipientId, type, orderId: key, vehicle: 'Brand Model', createdAt: serverTimestamp(),
    });
    await admin.doc(order(workshop).path).set({
      ...pickup, workshopId: 'workshop', customerId: 'customer', status: 'pending',
    });
    await updateDoc(order(workshop), {status: 'accepted', pickupStatus: 'awaitingDriver'});
    const assignment = writeBatch(workshop);
    assignment.update(order(workshop), {assignedDriverId: 'driver', assignedDriverName: 'Driver',
      pickupStatus: 'assigned', pickupAssignedAt: serverTimestamp()});
    assignment.set(task(workshop), {...pickup, workshopId: 'workshop', assignedDriverId: 'driver',
      pickupStatus: 'assigned', assignedAt: serverTimestamp()});
    await assignment.commit();
    const arrival = writeBatch(driver);
    const arrived = {pickupStatus: 'arrived', pickupArrivedAt: serverTimestamp()};
    arrival.update(order(driver), arrived).update(task(driver), arrived);
    await arrival.commit();
    const verification = writeBatch(driver);
    const verified = {pickupStatus: 'awaitingWorkshopApproval', pickupCondition: 'matching',
      discrepancyPhotoUrls: [], pickupVerificationNotes: '', pickupVerifiedAt: serverTimestamp()};
    verification.update(order(driver), verified).update(task(driver), verified);
    verification.set(notice(driver, 'workshop', 'verification'), payload('workshop', 'verificationSubmitted'));
    await verification.commit();
    const decision = writeBatch(workshop);
    const result = approved ? 'approved' : 'rejected';
    const decided = {pickupStatus: result, pickupDecision: result,
      pickupDecisionAt: serverTimestamp(), pickupDecidedBy: 'workshop'};
    decision.update(order(workshop), approved ? decided : {...decided, status: 'cancelled'});
    decision.update(task(workshop), decided);
    decision.set(notice(workshop, 'driver', 'decision'), payload('driver', approved ? 'pickupApproved' : 'pickupRejected'));
    await decision.commit();
    if (approved) {
      const delivery = writeBatch(driver);
      const delivered = {pickupStatus: 'delivered', deliveredAt: serverTimestamp()};
      delivery.update(order(driver), delivered).update(task(driver), {...delivered, completed: true});
      delivery.set(notice(driver, 'workshop', 'delivery'), payload('workshop', 'pickupDelivered'));
      await delivery.commit();
    }
    await inbox(customer, 'customer', key, ['orderAccepted', 'driverAssigned', 'driverArrived',
      ...(approved ? ['customerPickupApproved', 'customerPickupDelivered'] : ['customerPickupRejected'])]);
    await inbox(driver, 'driver', key, ['taskAssigned', approved ? 'pickupApproved' : 'pickupRejected']);
    await inbox(workshop, 'workshop', key, ['newRequest', 'verificationSubmitted',
      ...(approved ? ['pickupDelivered'] : [])]);
  }
});
