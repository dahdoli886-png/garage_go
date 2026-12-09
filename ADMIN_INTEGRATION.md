# GarageGo Admin handoff

The Admin teammate owns reviewer authentication and authorization, license review, approval and withdrawal, and an audit record of those decisions. Use a trusted server or authorized operator tooling with Firebase Admin SDK access. Keep credentials server-side and verify the reviewer on every privileged operation. Mobile clients cannot write approval or driver role fields.

| Record | Contract |
| --- | --- |
| `users/{workshopUid}` | Use the Firebase Auth UID. Registration writes `role: "workshop"` and `status: "pending"`. Approved workshops must have `status: "approved"`. The publisher uses `name`, optional `specializationIds`, and optional `shopImageUrl`. Review `licenseImageUrl` privately. |
| `directoryPublisherConfig/active` | Trusted configuration requires `enabled: true`, `contractVersion: "users-status-v1"`, and Firestore Timestamp `reviewsTrustedFrom`. Confirm the status contract and strict review-write cutover before setting the timestamp or enabling the gate. |
| `workshopPublication/{workshopUid}` | Trusted publication consent requires `contractVersion: "users-status-v1"` and boolean `approved`. Optional `publicStorefrontUrl` must be a reviewed HTTPS URL matching `shopImageUrl`. Omit it when public use is unconfirmed. |
| `workshopDirectory/{workshopUid}` | The publisher owns writes and emits the allowlist in the [chatbot contract](CHATBOT_INTEGRATION.md). |

For approval, set the verified workshop's private status and call `setPublicationApproval` from `functions/publisher.js`. Check that the resulting public document exists. For withdrawal, use the helper's atomic withdrawal, or equivalent consent update plus projection deletion in the Admin status transaction. If using the helper, withdraw publication before changing private status. A status change alone relies on eventual trigger delivery. Keep license links, contact details, customer data, and credentials outside the directory and chatbot.

For the demo, an authorized local operator can create synthetic Auth users and matching Firestore profiles. Drivers need verified Auth email and `users/{driverUid}` with `role: "driver"` and `workshopId` set to their approved workshop's Auth UID. Create the association through trusted tooling. The operator can demonstrate approvals while the Admin teammate's application is pending.

Before integration, confirm the teammate's existing status values and UID mapping. In the emulator, check pending invisibility, approved visibility, withdrawal, public image consent, and a driver from a second workshop being excluded from assignment. See the [publisher guide](WORKSHOP_DIRECTORY_DEPLOYMENT.md) for migration and rollout details.
