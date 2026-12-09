# F3 inspection storage and rollout

## Android Spark inspection path

The Flutter app creates reports with one to four items directly in Firestore and uses transactions for customer decisions and maintenance. The Cloud Functions implementation below remains available as an optional backend. The candidate Firestore rules allow already-reviewed version 2 reports to continue through maintenance using their trusted summaries. Pending version 2 reports and older arrays with more than four items remain readable and require a separate trusted resolution. Verify or deploy compatible rules only with separate approval.

## Optional Cloud Functions backend

Phase B4 introduces local Gen 2 callable functions for new inspections and maintenance transitions. No deployed configuration or data has changed.

## Data and authority

- The report header remains at `orders/{orderId}/inspectionReports/{reportId}`. New headers have `schemaVersion: 2`, the same order and workshop references, `createdAt`, `status`, `itemCount`, `pendingCount`, `approvedCount`, and a `revision` incremented on each customer decision. The order retains `inspectionReportId` and `inspectionStatus`.
- Each `items/{itemId}` document contains its stable report-local ID, display ordinal, name, red/orange/green condition, optional HTTPS photo URL, notes, prices, and decision. Rules allow order participants to read linked items and deny all client writes to them and to V2 headers. Drivers cannot read them.
- The callable functions authenticate the verified Firebase session and read the actual role, assignment, order status, linked report, and delivery status inside Firestore transactions. Newly created red and orange items start pending. Green items have zero charges and require no decision. The workshop submits one atomic transaction creating the order link, header, and all item documents. A customer decision changes exactly one pending item, updates the header counters and revision, and marks the order reviewed on the last decision. The callable accepts only an item ID and an approved/rejected decision. Prices, descriptions and conditions are immutable after report creation.
- A maintenance transaction checks the latest order and report in the same transaction. Repairs start only when the report is reviewed, every required decision is complete, and at least one repair was approved. An all-rejected or all-green report can complete without repair. The existing ready-to-completed route remains available for legacy records. Remote inspections and subsequent maintenance require delivered pickup status.
- New reports permit 1 to 50 items. This bounds the creation transaction to 52 writes and caps the maximum work per report. Item names are limited to 200 characters, notes to 4,000, and optional HTTPS URLs to 2,048. New component and labor prices must be finite, nonnegative, and at most 1 trillion JOD each. Limits leave room below Firestore document and request limits. The Flutter UI shows Arabic and English validation messages. The driver picker and service both enforce the existing six-image discrepancy limit.

## Legacy compatibility and migration

The new client reads both formats. The shared report reader reconstructs the item array for V2 displays and analytics and verifies item count, order, and aggregate consistency before use. The analytics calculators continue to sum approved parts and labor and use the original per-part data for recurring repairs. Incomplete report data stays unavailable.

Legacy array reports stay in place, including arrays above four items and previously recorded costs. New callable decisions validate the full historical array and preserve every item and existing field. Valid reviewed legacy reports can advance through the callable maintenance path without conversion. The four-item direct-write rule remains only for the bounded legacy client path. No V2 write goes through it. Keep legacy rules until supported older clients are retired.

Use a dual-format rollout. In authorized staging, inventory report layouts and verify order/report links, malformed values and existing reports above four items. Exercise one in-progress legacy report and one finalized historical report, then deploy the matching callables and rules together and test the compatible app before adopting V2 writes. Older clients that only understand array reports cannot display newly created V2 reports. Coordinate the client upgrade before enabling V2 authoring for a shared audience. Malformed legacy documents need manual review by authorized operators. Do not rewrite, discard, or silently truncate them. Any future offline conversion should validate the full record, preserve exact item fields and order, compare totals and decisions before/after, and use an authorized atomic cutover or explicit rollback plan. A bulk conversion is unnecessary for this rollout.

## Local verification and staging dependencies

From the repository root with Node 22 and Java 21:

```powershell
npm.cmd ci --prefix functions
npm.cmd ci --prefix security-tests
npm.cmd test --prefix functions
npm.cmd test --prefix security-tests
npm.cmd run test:e2e --prefix security-tests
npm.cmd run test:f3 --prefix security-tests
flutter analyze
flutter test
flutter build apk --debug
```

The new end-to-end suite uses the loopback Auth, Functions, and Firestore emulators with synthetic users and real callable authentication. It verifies large reports, isolation, immutable charges, legacy reports, remote pickup and racing decisions. On staging devices, verify report authoring and both decision paths in Arabic and English, price and note display, the six-photo picker and removal/re-capture, analytics, and existing workflows.

F3 V2 authoring, decisions, and maintenance transitions require the three callable functions and matching Firestore rules. Confirm the trusted workshop approval status contract and callable region before staging. The current Flutter client uses the default Functions region, matching the local function definitions. Deploying Functions requires the Blaze plan in the authorized target. The emulator requires no subscription change. Item documents add reads for report/analytics hydration and writes for initial item creation. A V2 decision touches a constant number of documents as the report grows, and Flutter refreshes the item list when the header revision changes. A one-field ordinal query uses the existing single-field indexing policy. No new composite index is needed.

The separate Phase B deployment work is tracked in the [security release notes](security-tests/README.md) and the [directory publisher guide](WORKSHOP_DIRECTORY_DEPLOYMENT.md).
