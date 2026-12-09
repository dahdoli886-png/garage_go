# GarageGo (جراج جو)

GarageGo connects customers, workshops, and drivers for vehicle maintenance. The Flutter app supports Arabic and English and uses Firebase Authentication, Cloud Firestore, Cloud Functions, and Cloudinary.

## How an order works

1. **Customer.** Add a vehicle, select an approved workshop from the public directory, and submit a maintenance request. Choose drop-off or request remote pickup with an address and vehicle photos. A pending request can be cancelled.
2. **Workshop.** Review the request and accept or refuse it. For remote pickup, assign a driver from the workshop's own accounts.
3. **Driver.** Open the assigned task, report arrival, and compare the vehicle with the submitted photos. A mismatch requires new evidence. The workshop makes the final pickup decision in either case. When approved, the driver delivers the vehicle and marks it delivered. Rejection cancels the pickup.
4. **Workshop and customer.** Begin inspection after drop-off or confirmed remote delivery. The workshop records item conditions and repair charges. The customer approves or rejects individual repairs. Once all required decisions are recorded, the workshop can carry out approved repairs and complete the order.
5. **Customer.** Confirm receipt and optionally leave one review. Workshop and customer analytics use finalized inspection data. The public directory shows aggregate ratings published by trusted backend code.

## سير العمل

يختار العميل مركبته وورشة معتمدة، ثم يرسل طلب الصيانة ويحدد طريقة التسليم. في الاستلام عن بُعد، تعيّن الورشة سائقاً للتحقق من السيارة، ثم توافق على الاستلام أو ترفضه. يبدأ الفحص بعد وصول المركبة، ويقرر العميل الموافقة على كل إصلاح مقترح أو رفضه. بعد إكمال الطلب وتأكيد الاستلام، يستطيع العميل تقييم الخدمة.

## Build and verify from a fresh checkout

For Android, install Git, Flutter stable with Dart 3.11.5 or newer in the 3.x series, and the Android SDK and platform tools. Use the JDK configured by Flutter/Android Studio (`flutter doctor -v`); the app targets Java 17. Accept the Android SDK licenses. For backend checks use Node.js 22, npm, and JDK 21 for the Firestore emulator. First-time dependency and emulator downloads need internet access.

```sh
flutter doctor -v
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
npm --prefix functions ci
npm --prefix security-tests ci
npm --prefix functions test
npm --prefix security-tests test
npm --prefix security-tests run test:e2e
npm --prefix security-tests run test:f3
```

The debug APK is at `build/app/outputs/flutter-apk/app-debug.apk`. The tracked Android `google-services.json` and `lib/firebase_options.dart` contain client configuration. They are sufficient to build Android, and point the default runtime at the existing Firebase project. Keep service account keys, signing keys, provider secrets, and real data exports out of Git. A teammate using another project must supply matching Firebase client configuration for their app ID. [Firebase client API keys](https://firebase.google.com/docs/projects/api-keys)

## Graduation demonstration and teammate handoff

The tests use the isolated `demo-garage-go` project. See the [Spark handoff](SPARK_HANDOFF.md) for the hosted no-cost configuration and operator steps. A complete app-to-emulator demonstration needs a separate approved change to connect the app and provision synthetic fixtures. See the [previous backend comparison](GRADUATION_HANDOFF.md), [Admin contract](ADMIN_INTEGRATION.md), and [chatbot contract](CHATBOT_INTEGRATION.md).

See the [security test instructions](security-tests/README.md), [directory publisher guide](WORKSHOP_DIRECTORY_DEPLOYMENT.md), and [F3 deployment guide](F3_INSPECTION_DEPLOYMENT.md) for release dependencies. Local source and emulator results establish candidate behavior. Live deployment status still needs authorized verification.

## Account and media security

- **Deletion.** Settings directs customers to Support for a deletion request. There is no automated deletion job. A verified account owner must be matched to the request before taking action. Agree on which orders, inspection decisions, and charges must be retained and which identifying data must be removed. Inventory the Auth account, Firestore profile and subcollections, directory entries if applicable, and provider media. A trusted operator needs a resumable process and should verify each result independently. Removing a Firestore profile does not remove its subcollections. Removing the Settings write also cannot prevent direct Firebase Auth self-deletion, so a reconciliation process is still required. [Firebase Auth user management](https://firebase.google.com/docs/auth/flutter/manage-users) · [Firestore deletion](https://firebase.google.com/docs/firestore/manage-data/delete-data)
- **Drivers.** Existing verified drivers continue to use tasks tied to their current workshop. The app no longer creates driver Auth accounts from a workshop device. Until there is an approved onboarding flow, provisioning requires a trusted operator to verify the workshop association and establish credentials the driver controls. An invitation flow with driver-owned credentials and verified email could use existing Firebase Auth and Firestore without Cloud Functions, subject to a separate design and approval.
- **Media.** The current client uses an unsigned Cloudinary preset and receives delivery URLs. Firestore protects the documents that reference those URLs. It does not control the CDN. Treat licenses, vehicle photos, discrepancy evidence, and other private images as potentially accessible to anyone who obtains their delivery URL until the provider configuration and representative assets have been verified. Client-side HTTPS, redirect, size, and Cloudinary response checks do not limit direct use of an unsigned preset. [Cloudinary upload presets](https://cloudinary.com/documentation/upload_presets) · [Cloudinary media access](https://cloudinary.com/documentation/control_access_to_media)
- **Provider migration.** Under separate authorization, inventory the preset and existing assets, restrict public upload presets to media intended to be public, and verify format restrictions, overwrite settings, abuse monitoring, and quotas. For private content, approve a trusted upload and delivery path that checks order, assigned driver, or authorized license reviewer access. Keep service credentials server-side. Migrate existing private assets, update references, invalidate old public copies and CDN URLs, and test access for each role before disabling the old preset. Confirm Cloudinary feature and plan availability first, as token-based delivery requires an eligible plan. [Cloudinary upload options](https://cloudinary.com/documentation/upload_images) · [Cloudinary access control](https://cloudinary.com/documentation/control_access_to_media)

The Phase C5 client and Firestore rule changes add no billed service or Cloud Function. A future managed deletion or media-signing service would need separate authorization and cost review. Deploying it as Cloud Functions for Firebase would require Blaze. [Firebase Functions deployment](https://firebase.google.com/docs/functions/get-started)
