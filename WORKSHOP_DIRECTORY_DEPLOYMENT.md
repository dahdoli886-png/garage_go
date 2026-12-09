# Trusted workshop directory publisher deployment guide

Phase B3 adds local Cloud Functions source, Firestore conditions and tests. No Firebase resources, rules, functions, records, service accounts, or Cloudinary settings were provisioned by this phase.

## Approval contract and data boundary

- Confirm the Admin teammate's real approval and withdrawal workflow before enabling anything. The implemented adapter is explicitly named `users-status-v1`. It requires the private workshop to have `role: 'workshop'` and `status: 'approved'`. A different contract needs an adapter and rules revision followed by emulator and staging verification.
- The project gate is the private document `directoryPublisherConfig/active`. Require `enabled: true`, `contractVersion: 'users-status-v1'`, and a Firestore Timestamp `reviewsTrustedFrom`. Leave the gate absent or disabled until approval semantics, publisher permissions, and the strict review-rule cutover are independently confirmed. The local rules deny directory reads and new directory-based orders while the gate is closed. Before first activation, inventory and remove any stale or unsanitized public projections while the gate is closed.
- A second private document `workshopPublication/{workshopId}` must have the same contract version and `approved: true`. Only trusted Admin SDK code can write the two private collections. The owner cannot approve the workshop by editing profile fields. Set `publicStorefrontUrl` only after confirming the asset is intended for public use. It must be an HTTPS URL matching the private workshop storefront URL. A changed storefront is hidden until the new URL is confirmed. A missing or unreviewed storefront produces a null public image.
- `functions/publisher.js` exports `setPublicationApproval(db, id, options)` for trusted integration. It refuses approval before both the project gate and the private workshop status qualify. It writes the private publication consent and lets the trigger publish. Its withdrawal operation atomically sets consent false and deletes the public projection. Use that operation before updating other Admin approval state, or put equivalent writes in the Admin teammate's existing status-change transaction. Direct private status edits also trigger eventual reconciliation. Use atomic withdrawal for immediate removal because Firestore triggers run asynchronously.
- All projections are full replacements containing exactly the directory allowlist. The publisher never copies emails, phones, licenses, customer details, order IDs, and review text. It leaves missing specializations empty and drops unknown or duplicate IDs. It does not accept a rating or review count from a client or a workshop profile.

## Events, trust in reviews, and retries

Profile, publication consent, private review, and relevant reviewed-order changes trigger reconciliation. The handler treats an event as a hint about which workshop to reconcile. One Firestore transaction reloads current approval, the current private profile, the current projection and the applicable reviews before deciding whether to replace or delete the projection. Identical projections skip writes. Duplicate, delayed, and out-of-order events cannot reapply old payloads. Firestore conflicts are retried and a failed calculation does not commit a partial aggregate. A private order event relevant to receipt or attribution rechecks the review if one exists.

Count only canonical post-cutover private reviews with trustworthy server document creation metadata, an unchanged matching star pair from the same commit, and a matching completed and received order. The review's request timestamp and Firestore document creation metadata must both be on or after the trust cutoff. The review and its paired star share commit metadata. Request and commit timestamps can differ. The source customer and workshop IDs must match, and stars must be integers from 1 to 5. Pre-cutover, malformed and unverifiable reviews stay out of the public aggregate. Do not backdate the cutoff to admit existing reviews. Historical review recovery requires a separate provenance review and an approved import design. Review corrections via Admin SDK will exclude the changed record until its provenance policy is explicitly updated. For out-of-band maintenance on the legacy star pair, run trusted reconciliation for the affected workshop after the repair.

The global gate is an immediate public-read and new-order kill switch. Trigger handlers also remove existing projections they encounter while the gate is closed. Before re-enabling it, inventory projections and clear anything obsolete while still closed. The migration CLI has no production write mode.

## Local validation

Install Node 22 and Java 21, then run from the repository root:

```powershell
npm.cmd ci --prefix functions
npm.cmd ci --prefix security-tests
npm.cmd test --prefix functions
npm.cmd test --prefix security-tests
npm.cmd run test:e2e --prefix security-tests
flutter analyze
flutter test
flutter build apk --debug
```

The end-to-end suite runs both Functions and Firestore emulators on loopback using `demo-garage-go`. It exercises actual Firestore trigger delivery and the same customer transactions used for discovery, order creation, receipt and review. All test data is synthetic. An inventory against a running loopback demo emulator is read-only:

```powershell
$env:FIRESTORE_EMULATOR_HOST = '127.0.0.1:8087'
npm.cmd run migrate --prefix functions -- --project demo-garage-go
```

## Separately authorized staging verification

1. Obtain separate staging authorization. Confirm the exact dedicated Firebase staging project ID, database region, and Admin approval contract. The CLI requires a staging-designated project ID containing the token `staging` and an exact operator-configured allowlist. Use staging-only credentials. Do not supply production credentials or reuse the production project. Use read-only IAM credentials for the initial report.
2. Export the existing staging rule and index configuration. Stage the candidate indexes and wait for readiness. Configure a least-privilege runtime service account and the Functions region appropriate for the Firestore database. Stage the matching candidate rules and Functions bundle during the approved staging window with the publication gate disabled. The rules must enforce the private review pair before recording the trust cutoff.
3. Set the confirmed staging gate and a cutover timestamp from the strict rules activation. Provision the private per-workshop approvals through the agreed Admin path. Use synthetic or cleared-for-staging storefront assets. Confirm accepted specializations are preserved and unknown ones remain absent.
4. Remove the emulator host override. Set the dedicated staging allowlist and run a report-only inventory. Review action counts and excluded reviews with the Admin and release owners. The inventory covers workshop profiles, consent records and public records so orphaned public documents are visible in the report. It prints summary counts only.

```powershell
Remove-Item Env:FIRESTORE_EMULATOR_HOST -ErrorAction SilentlyContinue
$env:GARAGEGO_STAGING_PROJECT_ID = 'garage-go-staging-example'
npm.cmd run migrate --prefix functions -- --project $env:GARAGEGO_STAGING_PROJECT_ID
```

5. With separate backfill approval and staging write credentials, rerun with both explicit write flags. The tool checks the confirmed project gate and rejects a missing or mismatched project confirmation. This command can write and delete public staging projections. It leaves source profiles, orders, reviews and approval records intact.

```powershell
npm.cmd run migrate --prefix functions -- --project $env:GARAGEGO_STAGING_PROJECT_ID --staging-backfill --confirm-staging $env:GARAGEGO_STAGING_PROJECT_ID
```

6. Use the staging app with two customers and two workshops. Check approved discovery, withdrawal during order selection, private profile isolation, edits in both languages, an eligible review and updated aggregate, forged review denial, replay, and immediate withdrawal. Confirm the public collection never carries private fields and verify the expected behavior for existing reviews before any release decision. Staging and production remain separate approvals.

## Runtime and costs

Deploying Cloud Functions for Firebase requires the Blaze pay-as-you-go plan. The Node.js 22 Gen 2 runtime uses Cloud Run functions and Firestore event delivery. Confirm required Cloud Build, Artifact Registry and Eventarc permissions and regional compatibility in staging. Local emulator runs do not deploy functions or require a cloud billing upgrade. [Firebase runtime and deployment](https://firebase.google.com/docs/functions/manage-functions) · [Cloud Functions quotas and costs](https://firebase.google.com/docs/functions/quotas)

For a published workshop with `R` valid-ID review documents, one successful reconciliation reads approximately `4 + 3R` documents before query minimums, rules reads, duplicate events and retries. It writes at most one projection. An ineligible workshop stops after the four base reads. A complete recomputation intentionally favors correctness for this release candidate. Repeated reviews can make cumulative scanning quadratic for a busy workshop. Measure staging reads and latency before rollout and set billing alerts and artifact cleanup. High-volume workloads should use a vetted incremental or queued aggregation design before enabling production. Exact bills depend on region, traffic, retention, and the project's other usage. [Cloud Firestore billing](https://firebase.google.com/docs/firestore/pricing)
