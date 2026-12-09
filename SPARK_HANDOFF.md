# GarageGo Spark handoff

## Directory and ratings

An authorized operator can publish approved workshops and refresh their rating summaries without deploying triggers or leaving a laptop connected. Use the existing publisher helper with the Firebase Admin SDK in a short-lived operator session. Approve access and any live writes separately. Keep Admin credentials outside the mobile app and repository.

In that session, load `firebase-admin/app` and `firebase-admin/firestore` from the `functions` workspace. Initialize the Admin app with the explicitly authorized project ID and approved Application Default Credentials, then pass `getFirestore(app)` as `db`. For local verification, use `demo-garage-go` with `FIRESTORE_EMULATOR_HOST=127.0.0.1:8087` and no live credentials. Start Firestore alone to verify behavior without triggers.

1. Confirm the [Admin approval contract](ADMIN_INTEGRATION.md) and enable its directory gate only after confirming the review provenance cutoff. In the selected project's trusted SDK session, record the workshop's existing private approval and confirmed public image, if any, using `setPublicationApproval(db, workshopUid, {approved: true, publicStorefrontUrl})` from `functions/publisher.js`.
2. Run `reconcileWorkshop(db, workshopUid, {reportOnly: true})` and review the result. With separate authorization, run `reconcileWorkshop(db, workshopUid)` to publish the allowlisted entry. Re-run it after approved public listing changes or to refresh rating summaries. It computes ratings from eligible private review records and validates the matching order and star; ratings remain snapshots between refreshes.
3. For immediate withdrawal call `setPublicationApproval(db, workshopUid, {approved: false})` before changing the private approval, or revoke both in the same trusted transaction. A private status edit alone will leave a stale listing when triggers are absent. The order rules also independently require current private approval and consent.

## Driver onboarding

An authorized operator confirms the workshop association, creates the Firebase Auth email/password identity or accepts an existing dedicated verified identity, and checks that the driver owns the email and controls the password. For a new account, use Firebase Admin Auth `generateEmailVerificationLink(email)` and `generatePasswordResetLink(email)` and deliver the links privately to the driver's address through the approved process. Confirm Auth reports `emailVerified: true` before linking the role. Never store a password in Firestore or ask the workshop to share it.

Use the Auth UID as the private profile ID `users/{driverUid}`. Set `uid`, `name`, `email`, `role: "driver"`, and `workshopId` equal to the approved workshop's Auth UID. Set `preferredLang` to `ar` or `en` as appropriate. Do not overwrite an existing customer, workshop, or other workshop's driver profile. Confirm the driver appears only in their workshop's assignment list and can read only assigned tasks. A one-time operator session is sufficient. Assignment and pickup use the existing Firestore flow.

## Historical inspection review

The repository contains synthetic fixtures only. Live report IDs were not inspected. An authorized operator can run a read-only inventory by querying active orders in `inspecting`, `pending_approval`, or `fixing` and reading each linked `orders/{orderId}/inspectionReports/{inspectionReportId}`. Record only the order/report IDs and reason, and keep the output private:

- Version 2 with required decisions still pending.
- Array-based report with more than four items on an active order.
- Missing or inconsistent linked report, report/order status, or ownership fields.

Reviewed version 2 summaries can proceed through maintenance under the candidate rules. Leave completed historical data intact.

## Rules, indexes, and APK

Review `firestore.rules` and `firestore.indexes.json` together. The current indexes already cover customer and workshop order queries and filtered directory ranking; the notification inbox uses its collection's single-field timestamp index. Check index readiness in the intended project before a later authorized rollout. Release the new APK together with compatible rules because its transactions include notification documents.

The APK writes validated in-app notices for requests and decisions, driver assignment, the customer's workshop pickup decision, inspection and maintenance milestones, receipt, a one-time rating reminder, and new reviews. Existing workshop and driver pickup notices remain. Customer arrival and customer delivery notices still use the optional trigger. The driver task does not disclose the customer's UID, and customer tracking already displays the actual order states. Notifications appear in the app inbox.
