# Data safety declaration

Derived from an audit of the actual source, not from a template. Every row cites
where in the code the collection happens, so you can verify each answer before
submitting — **you are legally responsible for its accuracy.**

Encrypted in transit: **Yes** — all traffic goes to `https://` (`AppConfig.baseUrl`).
Auth tokens are held in `flutter_secure_storage` (Keystore), never in plain prefs.

## Data collected and sent off-device

| Data type | Collected | Shared | Purpose | Optional? | Source |
| --- | --- | --- | --- | --- | --- |
| Name | Yes | No | Account management, App functionality | Required | `auth_requests.dart` signup, `student_model.dart` |
| Email address | Yes | No | Account management, App functionality | Required | `auth_requests.dart`, Google Sign-In |
| Phone number | Yes | No | App functionality (profile, manual payment) | Optional | Profile "Name, phone and bio"; `manual_payment_sheet.dart` |
| User IDs | Yes | No | Account management | Required | `AuthUser.id` |
| Photos | Yes | No | App functionality (payment receipt upload) | Optional | `manual_payment_sheet.dart` → `ImagePicker` (camera + gallery) |
| Purchase history | Yes | No | App functionality | Required | `PaymentTransactionModel`, My Transactions |
| App interactions | Yes | No | Analytics, App functionality | Required | Course progress, enrolments, wishlist |
| Other user-generated content | Yes | Yes¹ | App functionality | Optional | Forum posts, class chat, course reviews |
| Crash logs | Yes | No | Diagnostics | Required² | `CrashlyticsErrorReporter` → Firebase Crashlytics |
| Diagnostics | Yes | No | Diagnostics | Required² | Firebase Crashlytics |
| Device or other IDs | Yes | No | App functionality (push delivery) | Required | FCM registration token, `push_service.dart` |

¹ Forum posts, chat messages and reviews are visible to other users of the same
course. That counts as **shared** in Play's sense.

² Declare Crashlytics. It was added during production hardening and uploads only
in release builds. If you would rather declare it optional, you must add a
user-facing opt-out and call `setCrashlyticsCollectionEnabled(false)`.

## Not collected

- **Payment card / eSewa credentials.** The eSewa SDK collects these in its own
  native sheet; they never enter this app's process. Declare payment info as
  *not collected by your app* — but note eSewa's own handling in the privacy policy.
- **Precise or approximate location.** No location permission is requested.
- **Contacts, calendar, SMS, call logs, microphone.** Not requested.
- **Advertising ID.** No ads SDK is present.

## Permissions declared in the manifest

| Permission | Why |
| --- | --- |
| `INTERNET` | All API, auth and checkout traffic |
| `POST_NOTIFICATIONS` | Class reminders and order updates (Android 13+) |
| Camera / Photos (iOS strings; Android via picker) | Payment receipt upload only |

## Data deletion — ACTION REQUIRED

Play requires that any app offering account creation also offers:

1. **In-app account deletion**, and
2. **A publicly reachable web URL** where deletion can be requested without
   reinstalling the app.

Neither exists today — see `../BLOCKERS.md`. This form cannot be truthfully
submitted until they do.
