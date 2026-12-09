'use strict';

const {parseArgs} = require('node:util');
const {applicationDefault, initializeApp} = require('firebase-admin/app');
const {getFirestore} = require('firebase-admin/firestore');
const {PATHS, enabled, reconcileWorkshop} = require('./publisher');

function migrationOptions(argv, env) {
  const {values} = parseArgs({args: argv, options: {
    project: {type: 'string'},
    'staging-backfill': {type: 'boolean'},
    'confirm-staging': {type: 'string'},
  }});
  const projectId = values.project;
  if (!projectId || !/^[a-z][a-z0-9-]+$/.test(projectId)) throw new Error('An explicit project ID is required');
  const loopback = /^127\.0\.0\.1:\d+$/.test(env.FIRESTORE_EMULATOR_HOST || '');
  const emulator = projectId === 'demo-garage-go' && loopback;
  const staging = /(^|-)staging(-|$)/.test(projectId) &&
    projectId === env.GARAGEGO_STAGING_PROJECT_ID && !env.FIRESTORE_EMULATOR_HOST;
  const backfill = values['staging-backfill'] === true;
  if (!emulator && !staging) throw new Error('Use the demo emulator or the explicitly allowlisted staging project');
  if (backfill && (!staging || projectId !== values['confirm-staging'])) {
    throw new Error('Backfill requires separate staging authorization and matching project confirmation');
  }
  return {projectId, emulator, reportOnly: !backfill};
}

async function runMigration(db, reportOnly) {
  if (!reportOnly && !enabled((await db.doc(PATHS.config).get()).data())) {
    throw new Error('Staging approval contract is not confirmed');
  }
  const [shops, controls, publicDocs] = await Promise.all([
    db.collection('users').where('role', '==', 'workshop').select().get(),
    db.collection(PATHS.approval).select().get(),
    db.collection(PATHS.directory).select().get(),
  ]);
  const ids = new Set([...shops.docs, ...controls.docs, ...publicDocs.docs].map(doc => doc.id));
  const actions = {};
  const reasons = {};
  let eligibleReviews = 0;
  let excludedReviews = 0;
  for (const id of ids) {
    const result = await reconcileWorkshop(db, id, {reportOnly});
    actions[result.action] = (actions[result.action] || 0) + 1;
    if (result.reason) reasons[result.reason] = (reasons[result.reason] || 0) + 1;
    eligibleReviews += result.eligibleReviews || 0;
    excludedReviews += result.excludedReviews || 0;
  }
  return {mode: reportOnly ? 'report-only' : 'staging-backfill', workshops: ids.size,
    actions, reasons, eligibleReviews, excludedReviews};
}

async function main() {
  const {projectId, emulator, reportOnly} = migrationOptions(process.argv.slice(2), process.env);
  initializeApp({projectId, ...(emulator ? {} : {credential: applicationDefault()})});
  console.log(JSON.stringify(await runMigration(getFirestore(), reportOnly), null, 2));
}

if (require.main === module) main().catch(error => {
  console.error(error.message);
  process.exitCode = 1;
});

module.exports = {migrationOptions, runMigration};
