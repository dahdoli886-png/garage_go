# GarageGo chatbot integration contract

The Flutter directory consumer and trusted publisher are implemented locally. The chatbot teammate owns intent matching, recommendation presentation, and handing the selected workshop ID back to GarageGo. For the graduation demo, exercise the contract against synthetic approved entries in `demo-garage-go`. Live results depend on the [Admin approval contract](ADMIN_INTEGRATION.md), the publisher, rules, and indexes.

## Public workshop document

Read `workshopDirectory/{workshopId}`. The document ID is the workshop owner's stable UID. The trusted publisher builds a replacement document with exactly these fields.

| Field | Type | Meaning |
| --- | --- | --- |
| `workshopId` | string | Matches the document ID. |
| `displayName` | string | Reviewed workshop display name suitable for publication. |
| `imageUrl` | HTTPS string or null | Approved public storefront image. Null uses the app's fallback. |
| `specializationIds` | array of strings | Unique stable IDs selected by the owner and accepted for publication. An empty array means no listed specializations. |
| `approved` | boolean | Public visibility controlled by the trusted publisher. Only true is readable through public clients. |
| `averageRating` | number or null | Arithmetic mean of eligible verified stars. Null when there are zero verified reviews. |
| `reviewCount` | integer | Number of eligible distinct private reviews. Zero is a verified absence of reviews. |

Whitelist these fields when writing a projection. Keep emails, phone numbers, licenses, private images and documents, customer information, order IDs, and review comments out of the entire public collection. The Dart model tolerates display errors but cannot protect a malformed public document from direct reads. Firestore rules authorize whole documents. The trusted publishing layer is responsible for sanitizing every write.

## Stable specialization IDs

| ID | English | العربية |
| --- | --- | --- |
| `generalMechanics` | General mechanics | الميكانيكا العامة |
| `automotiveElectrical` | Automotive electrical | كهرباء السيارات |
| `computerDiagnostics` | Computer diagnostics | الفحص بالكمبيوتر |
| `oilAndFilters` | Oil and filter services | خدمات الزيت والفلاتر |
| `tires` | Tires | الإطارات |
| `brakes` | Brakes | الفرامل |
| `airConditioningAndCooling` | Air conditioning and cooling | التكييف والتبريد |
| `engineAndTransmission` | Engine and transmission | المحرك وناقل الحركة |
| `hybridAndElectric` | Hybrid and electric vehicles | السيارات الهجينة والكهربائية |
| `bodyworkAndPainting` | Bodywork and painting | السمكرة والدهان |

## Recommendation query and ordering

Use the public Firestore client or a backend endpoint restricted to this collection and the fields above. Include `where('approved', '==', true)` on every public query. To recommend for a specific service, add `where('specializationIds', 'array-contains', specializationId)`. Use only the IDs listed above. Empty or unknown service matches should prompt the customer to clarify or show an explicitly labeled no-match state. Display the published average together with its review count. For a bounded ranked result, order by `averageRating` descending and then `reviewCount` descending, apply a limit, and preserve zero-review entries as unrated. The local indexes include this compound query. Test its readiness in staging.

Use `workshopId` as the navigation handoff. In Flutter use `AddOrderScreen(initialWorkshopId: workshopId)`. It preselects the ID only if the approved directory stream contains it. The order transaction also revalidates the directory entry, and the rules independently require the approved private workshop and matching published entry. An external chat client would need an authenticated router or deep-link adapter that decodes the stable ID and opens the same screen. The existing code implements in-app navigation only. Recheck visibility at selection and at order creation since publication can change while the customer is choosing.

Map Arabic and English input to the stable IDs above. Distinguish no matches from unavailable or denied queries. Treat workshop IDs and availability as values returned by the directory, and never fetch private profiles or raw reviews to fill gaps. Verify an approved match, a zero-review match, an unknown service, a revoked match, and a denied query before handing off.

## Trusted publication and ratings

The local publisher in `functions/publisher.js` writes allowlisted directory documents. Firestore triggers reconcile private profile and consent changes plus eligible review and order changes. The app and chatbot consume only the public aggregate. See the [publisher deployment guide](WORKSHOP_DIRECTORY_DEPLOYMENT.md) for the provisional approval adapter, the strict review cutover, trusted publication, immediate withdrawal, billing, and staging procedures.

## Migration and rollout

- Export and inventory existing workshop profiles, approval statuses, storefront image provenance, and historical reviews through authorized tooling. Confirm the Admin contract before any writes. Run the publisher migration in report-only mode first. Leave private documents intact, and leave workshops without known specializations at an empty list. Only copy a storefront image confirmed safe for public use.
- In staging, publish approved records and validate the new app against production-like data, including pending workshops, revoked publication, and existing orders for withdrawn workshops. Existing reviews use the order's recorded workshop association rather than a private profile read or current directory visibility. Verify legacy review access and that no public endpoints enumerate order IDs.
- Coordinate the compatible app rollout with the rule change. Once the legacy star collection becomes private, older clients cannot load their public rating widgets. The new app does not fall back to private profiles or old ratings. Make sure approved entries are populated before switching customer discovery. Deploy the indexes and wait until ready, then stage rules and the publisher together before requesting production approval.
- Phase B's separate driver provisioning, deletion, media access, and list-size dependencies remain tracked in the [security release notes](security-tests/README.md).
