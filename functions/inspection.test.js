'use strict';

const {test} = require('node:test');
const assert = require('node:assert/strict');
const {actorUid, MAX_ITEMS, newItems, selectedDecision, summarize, validateExistingItems} = require('./inspection');
const part = (n, condition = 'red') => ({
  id: 'part-' + n, name: 'Part ' + n, notes: '', condition, imageUrl: null,
  partPrice: condition === 'green' ? 0 : n, laborCost: condition === 'green' ? 0 : 2,
  approvalStatus: condition === 'green' ? 'notRequired' : 'pending',
});

for (const count of [5, 10, 20, MAX_ITEMS]) test('independent item validation accepts ' + count + ' parts', () => {
  const items = newItems(Array.from({length: count}, (_, n) => part(n, n === 0 ? 'green' : 'red')));
  assert.equal(items.length, count);
  assert.equal(items.at(-1).ordinal, count - 1);
  assert.deepEqual(summarize(items), {itemCount: count, pendingCount: count - 1,
    approvedCount: 0, status: 'awaitingApproval'});
});

test('bounded creation rejects too many parts and workshop-forged decisions', () => {
  assert.throws(() => newItems(Array.from({length: MAX_ITEMS + 1}, (_, n) => part(n))),
    {details: 'f3_item_limit'});
  assert.throws(() => newItems([part(1), part(1)]), {details: 'f3_invalid_item'});
  for (const value of [{...part(1), approvalStatus: 'approved'}, {...part(1), partPrice: -1},
    {...part(1), imageUrl: 'file:///image.jpg'}, {...part(1, 'green'), laborCost: 100}]) {
    assert.throws(() => newItems([value]), {details: 'f3_invalid_item'});
  }
});

test('legacy arrays keep all items and fields, including reports above the new authoring limit', () => {
  const original = Array.from({length: 54}, (_, n) => ({...part(n), historicField: n}));
  assert.equal(validateExistingItems(original).pendingCount, 54);
  const approved = selectedDecision(original, 'part-53', 'approved');
  assert.equal(approved.length, 54);
  assert.equal(original.at(-1).approvalStatus, 'pending');
  assert.deepEqual(approved.at(-1), {...original.at(-1), approvalStatus: 'approved'});
  assert.throws(() => selectedDecision(approved, 'part-53', 'rejected'), {details: 'f3_decision_unavailable'});
});

test('callable operations require a verified token', () => {
  assert.throws(() => actorUid(undefined), {code: 'unauthenticated'});
  assert.throws(() => actorUid({uid: 'customer', token: {email_verified: false}}), {code: 'unauthenticated'});
  assert.equal(actorUid({uid: 'customer', token: {email_verified: true}}), 'customer');
});
