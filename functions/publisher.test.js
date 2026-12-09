'use strict';

const assert = require('node:assert/strict');
const {test} = require('node:test');
const {Timestamp} = require('firebase-admin/firestore');
const {candidate, eligibleReview, reconcileWorkshop} = require('./publisher');
const {migrationOptions} = require('./migrate');

const start = new Timestamp(1, 0);
const at = new Timestamp(2, 0);
const config = {enabled: true, contractVersion: 'users-status-v1', reviewsTrustedFrom: start};
const profile = {
  role: 'workshop', status: 'approved', name: ' Trusted shop ',
  shopImageUrl: 'https://img.example.test/shop.jpg',
  email: 'private@example.test', licenseImageUrl: 'https://img.example.test/license.jpg',
  specializationIds: ['brakes', 'brakes', 'invented', 'tires'],
};
const approval = {contractVersion: 'users-status-v1', approved: true, publicStorefrontUrl: profile.shopImageUrl};
const snapshot = (data, id = 'order', date = at, updated = date) =>
  ({id, data: () => data, exists: data !== undefined, createTime: date, updateTime: updated});

test('publication requires confirmed config and two trusted approval signals', () => {
  for (const cfg of [undefined, {}, {...config, enabled: false}, {...config, contractVersion: 'unknown'},
    {...config, reviewsTrustedFrom: {seconds: 1, nanoseconds: 0}}]) {
    assert.equal(candidate('shop', cfg, profile, approval).reason, 'contract-unconfirmed');
  }
  assert.equal(candidate('shop', config, profile).reason, 'not-approved');
  assert.equal(candidate('shop', config, {...profile, status: 'pending'}, approval).reason, 'not-approved');
  assert.equal(candidate('shop', config, profile, {...approval, approved: false}).reason, 'not-approved');
  assert.equal(candidate('shop', config, {...profile, name: '  '}, approval).reason, 'invalid-display-name');
});

test('projection is allowlisted and missing or unreviewed fields stay absent', () => {
  assert.deepEqual(candidate('shop', config, profile, approval).entry, {
    workshopId: 'shop', displayName: 'Trusted shop', imageUrl: profile.shopImageUrl,
    specializationIds: ['tires', 'brakes'], approved: true,
  });
  const result = candidate('shop', config, {...profile, specializationIds: undefined},
    {...approval, publicStorefrontUrl: profile.licenseImageUrl}).entry;
  assert.deepEqual(result.specializationIds, []);
  assert.equal(result.imageUrl, null);
  const image = 'https://username:password@img.example.test/shop.jpg';
  assert.equal(candidate('shop', config, {...profile, shopImageUrl: image},
    {...approval, publicStorefrontUrl: image}).entry.imageUrl, null);
});

test('eligible reviews require canonical identity, receipt, provenance and paired stars', () => {
  const review = {orderId: 'order', workshopId: 'shop', customerId: 'customer', rating: 5, createdAt: at};
  const order = {workshopId: 'shop', customerId: 'customer', status: 'completed', completedAt: start, customerReceivedAt: start};
  const isEligible = (r = snapshot(review), o = snapshot(order), s = snapshot({rating: 5})) =>
    Boolean(eligibleReview(r, o, s, 'shop', start));
  assert.ok(isEligible());
  assert.ok(!isEligible(snapshot({...review, orderId: 'forged'})));
  assert.ok(!isEligible(snapshot({...review, rating: 9})));
  assert.ok(!isEligible(snapshot({...review, workshopId: 'other'})));
  assert.ok(isEligible(snapshot({...review, createdAt: new Timestamp(1, 500000000)})));
  assert.ok(!isEligible(snapshot({...review, createdAt: new Timestamp(0, 0)})));
  assert.ok(!isEligible(snapshot(review, 'order', new Timestamp(0, 0))));
  assert.ok(!isEligible(snapshot(review, 'order', at, new Timestamp(3, 0))));
  assert.ok(!isEligible(undefined, snapshot({...order, customerReceivedAt: null})));
  assert.ok(!isEligible(undefined, snapshot({...order, customerId: 'other'})));
  assert.ok(!isEligible(undefined, undefined, snapshot({rating: 4})));
  assert.ok(!isEligible(undefined, undefined, snapshot({rating: 5, private: 'field'})));
  assert.ok(!isEligible(undefined, undefined, snapshot({rating: 5}, 'order', new Timestamp(3, 0))));
});

test('migration rejects production and requires explicit staging backfill confirmation', () => {
  const emulator = {FIRESTORE_EMULATOR_HOST: '127.0.0.1:8087'};
  const staging = {GARAGEGO_STAGING_PROJECT_ID: 'garage-go-staging-01'};
  assert.deepEqual(migrationOptions(['--project', 'demo-garage-go'], emulator),
    {projectId: 'demo-garage-go', emulator: true, reportOnly: true});
  assert.throws(() => migrationOptions(['--project', 'demo-garage-go'], {}));
  assert.throws(() => migrationOptions(['--project', 'garage-go-production'], {GARAGEGO_STAGING_PROJECT_ID: 'garage-go-production'}));
  assert.throws(() => migrationOptions(['--project', 'garage-go-staging-01', '--staging-backfill'], staging));
  assert.throws(() => migrationOptions(['--project', 'demo-garage-go', '--staging-backfill', '--confirm-staging', 'demo-garage-go'], emulator));
  assert.equal(migrationOptions(['--project', 'garage-go-staging-01'], staging).reportOnly, true);
  assert.equal(migrationOptions(['--project', 'garage-go-staging-01', '--staging-backfill',
    '--confirm-staging', 'garage-go-staging-01'], staging).reportOnly, false);
});

test('report-only reconciliation never writes and an unchanged projection is idempotent', async () => {
  const writes = [];
  const publicDoc = {workshopId: 'shop', displayName: 'Trusted shop', approved: true,
    imageUrl: profile.shopImageUrl, specializationIds: ['tires', 'brakes'], averageRating: null, reviewCount: 0};
  let previous;
  const tx = {
    getAll: async () => [snapshot(config), snapshot(profile), snapshot(approval), snapshot(previous)],
    get: async () => ({docs: [], size: 0}),
    set: (_ref, data) => writes.push(data),
  };
  const db = {
    collection: () => ({doc: () => ({}), where: () => ({})}),
    doc: () => ({}),
    runTransaction: task => task(tx),
  };
  assert.equal((await reconcileWorkshop(db, 'shop', {reportOnly: true})).action, 'write');
  assert.deepEqual(writes, []);
  assert.equal((await reconcileWorkshop(db, 'shop')).action, 'write');
  assert.deepEqual(writes, [publicDoc]);
  previous = publicDoc;
  assert.equal((await reconcileWorkshop(db, 'shop')).action, 'unchanged');
  assert.equal(writes.length, 1);
});
