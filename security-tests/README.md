# Phase B Firestore security candidate

This configuration is for local verification. It has no production project alias. The test runner uses `demo-garage-go` and requires a loopback Firestore emulator. The repository already had Flutter Firebase app options and platform setup, but no local Firestore rules, Firebase CLI configuration, project alias, or index definitions. The app uses Cloudinary for image storage and has no Firebase Storage write path. The application and the deployed rules were outside this change.

## What the rules cover

| Path | Access and write policy |
| --- | --- |
| `users/{uid}` | Own profile read and limited profile edits, including the private specialization list of a workshop owner. Self-registration creates only a customer or a pending workshop. Clients cannot change role, workshop ownership, approval status, or delete the profile. An approved workshop can query its own drivers using both existing equality filters. Driver profile creation requires trusted provisioning. |
| `users/{customer}/vehicles/{id}` | Customer-only read, create, and delete. Optional order vehicle IDs reference a vehicle in that customer's collection. |
| `orders/{orderId}` | Customer and assigned approved workshop reads. Customer-scoped and workshop-scoped queries remain subject to the same ownership predicates. Only pending, unassigned orders can be cancelled. Workshop acceptance, refusal, inspection, repair, completion, and customer receipt use separate field allowlists and state gates. The existing legacy `ready` to `completed` transition is retained. |
| `users/{driver}/pickupTasks/{orderId}` | Only the assigned driver can query their own tasks. The owning workshop can read its assigned task for its decision transaction. Drivers never read source orders. Assignment, verification, final decision and delivery use paired writes. The source order and task share the signal and timestamps. The original address and photos cannot be rewritten. |
| `users/{recipient}/pickupNotifications/{eventId}` | Only the recipient can read. Immutable, deterministic events require the corresponding authorized pickup transition in the same commit. Rejection atomically cancels the order and leaves the driver's notification readable. |
| `orders/{orderId}/inspectionReports/{reportId}` | Customer and assigned workshop read. Workshop creates and links one report after the delivery gate. Only the customer can make a single pending-part decision. Item identity, position, prices, labor and all other fields stay immutable. Repair and completion check the finalized linked report. |
| `serviceReviews/{orderId}` | Only the customer and assigned workshop can read a specific review. Workshop analytics queries use the workshop ID. Customer creates one review after receipt and completion. Rating, association, categories and feedback are validated. |
| `workshopRatings/{workshopId}/stars/{orderId}` | Private integrity record with direct reads scoped to the order customer. Creates must pair with the private review in the same commit and have matching stars. Both records are immutable. |
| `support_tickets/{id}` | A verified sender can create an identity-bound pending ticket. Client reads and moderation remain closed. |
| `workshopDirectory/{id}` | Only approved documents from the trusted publisher are readable, including by guests. Client writes are denied. See the [publication contract](../CHATBOT_INTEGRATION.md). |

Operational access requires a verified email, matching the existing sign-in flow. Self-registration remains possible before email verification. All other paths and operations are denied. Approval uses the existing workshop `users.status` field with local fixtures set to `approved`. The Admin teammate must confirm that exact value and promotion path before release. No Admin role, bypass, or incompatible approval field was added.

## Indexes and local verification

`firestore.indexes.json` covers order ownership plus descending creation time for customer and workshop lists, ownership plus completed status for both analytics queries, the workshop-scoped driver query, and approved specialization recommendations ranked by public rating and count. Some all-equality combinations can also use index merging. Private reviews by workshop, task ownership and subcollection sort fields rely on standard single-field indexes. The emulator exercises queries and document authorization, but it does not establish that deployed compound indexes exist or are ready.

With Node 20+ and Java 21 installed, run from the repository root:

```powershell
npm.cmd ci --prefix security-tests
npm.cmd test --prefix security-tests
flutter analyze
flutter test
```

The tests seed synthetic documents through an emulator-only rules-disabled context. Normal test operations use distinct customers, workshops and drivers. The concurrency test runs real SDK transactions with acceptance and cancellation racing on the same order. The tests do not exercise production authentication, App Check, deployed settings, or legacy records.

## Cloudinary review

`lib/services/auth_service.dart:110` uses an on-device unsigned upload preset, posts directly to the image upload endpoint and persists the response's HTTPS delivery URL. This helper is used for profile images, workshop licenses and shop images, fault photos, customer pickup photos, and discrepancy evidence. The source contains the cloud identifier and unsigned preset name, which are client-readable. No Cloudinary API secret was found in the inspected source. Deployed preset restrictions, quotas, folder restrictions, and asset access modes were not inspected.

The vehicle and license URLs need explicit access controls at Cloudinary. Firestore can protect URL discovery, while a standard Cloudinary delivery URL may remain usable by anyone holding it. HTTPS alone says nothing about who may view a photo. Rules can verify new evidence differs from the existing URL strings, while camera provenance and uploaded asset ownership require a trusted service.

Introduce authenticated upload intents scoped to the customer, assigned driver, or workshop, purpose, order, and expiration. Keep the signing key in a backend secret store and enforce byte, format, and quota limits on the server. Store asset identifiers and serve private assets through short-lived, audience-checked delivery URLs or an authenticated proxy. Migrate new uploads in staging first, keep existing clients working during that rollout, then migrate or retire legacy public URLs after compatibility and retention checks. Use separate asset policies for deliberately public shop images and private licenses and vehicle evidence.

## Deployment blockers and order of operations

1. Export the current deployed rules and index definitions through authorized project access and compare them with this candidate. Inventory actual collection shapes, malformed and legacy records, existing public star payloads, status values, and the Admin teammate's read/write paths. The CLI was not used to read or deploy production rules.
2. Confirm the Admin workshop approval contract against `users.status`. Put promotions and driver provisioning behind a trusted backend using Admin SDK identity checks. Current driver registration creates a second Auth account and then attempts a client write at another UID. Rules cannot attest that this UID came from that flow. Provide the same workshop UI workflow via the backend and verify failure cleanup.
3. Confirm the Admin adapter and verify the Phase B3 publisher using the [deployment guide](../WORKSHOP_DIRECTORY_DEPLOYMENT.md). The Phase B2 client reads the directory for discovery and order creation, and uses the recorded order association for reviews. Populate approved projections and verify rollout compatibility before restricting legacy rating reads in production.
4. Route account deletion through a trusted, reauthenticated process with an explicit retention and cleanup policy for orders, vehicles, reports, tasks, notifications, reviews and Cloudinary assets. The current Settings flow deletes the profile before Auth deletion and does not cascade subcollections. The local candidate blocks profile deletion pending that backend. Signed-out support submission is also blocked pending an abuse-controlled endpoint if guest support is required.
5. Verify the [dual-format F3 rollout](../F3_INSPECTION_DEPLOYMENT.md). New authoring supports 50 independently stored items through trusted callables, and valid legacy reports can use the same backend without truncation. Only the old direct array writer retains the four-item rule. Discrepancy evidence stays limited to six images in both the client and rules. Phase B2 keeps legacy order-keyed stars private and publishes only trusted aggregates.

6. Create the candidate indexes in staging, wait for them to become ready, and verify the device workflows with at least two identities of every role. Include concurrent cancellation, negative verification, final rejection, successful delivery, inspection and repair, receipt and review, both analytics scopes, media access, and Admin operations. Validate affected existing records and repeat the rule suite against any final revisions.
7. After explicit release approval, use the staging-verified configuration and an explicitly selected project. Deploy indexes first with `firebase deploy --only firestore:indexes --project <approved-project-id>` and wait for readiness. Deploy rules using `firebase deploy --only firestore:rules --project <approved-project-id>` after the compatible backend and client rollout. Keep the prior rule version and rollback procedure available. Never pass a real project ID to the emulator test command.

## References

- [Firebase rule conditions and atomic writes](https://firebase.google.com/docs/firestore/security/rules-conditions)
- [Firebase query authorization](https://firebase.google.com/docs/firestore/security/rules-query)
- [Firestore Emulator differences from production](https://firebase.google.com/docs/emulator-suite/connect_firestore)
- [Cloudinary upload presets](https://cloudinary.com/documentation/upload_presets)
- [Cloudinary media access control](https://cloudinary.com/documentation/control_access_to_media)