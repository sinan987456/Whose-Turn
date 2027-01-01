# ADR-0008: Firebase Cloud Messaging (FCM) Push Notifications and Turn Alerts

- **Status:** Accepted (P3)
- **Date:** 2027-01-01
- **Commit:** [`bfe7207`](https://github.com/sinan987456/Whose-Turn/commit/bfe7207)

## Context
For P3, the app needed real push notification support (FCM) so teammates receive turn alerts when a task rotates to them, while keeping demo mode, web, and headless unit tests crash-free and respecting owner-only Firestore rules.

## Prompt Given to AI
> "Add Firebase Cloud Messaging (FCM) push notifications to Whose Turn: request permission, sync the device token to `users/{uid}`, add a Push Bildirimleri (FCM) toggle in Settings, update AndroidManifest, and write unit tests."

## Resulting Diff / Commit
- Commit [`bfe7207`](https://github.com/sinan987456/Whose-Turn/commit/bfe7207):
  - Added `firebase_messaging` in `pubspec.yaml`.
  - Created `lib/push_notification_service.dart` with `@pragma('vm:entry-point')` background handler, `SharedPreferences`-backed opt-in toggle, owner-scoped Firestore token sync (`users/{uid}`), and `buildTurnAlertPayload`.
  - Added `POST_NOTIFICATIONS` permission and `whose_turn_alerts` default notification channel in `android/app/src/main/AndroidManifest.xml`.
  - Wired `Push Bildirimleri (FCM)` `SwitchListTile` into Settings (`lib/main.dart`) and added `test/push_notification_service_test.dart`.

## Rejected AI Suggestion & Reason
- **Rejected suggestion:** Storing FCM tokens in a top-level shared `/device_tokens/{tokenId}` collection readable by any signed-in group member so clients could trigger FCM directly from the Flutter app using a bundled Server Key.
- **Reason for rejection:** Embedding an FCM Server Key in the mobile client violates our zero-secrets security rule and exposes all users to spoofed notifications, while a public `/device_tokens` collection violates KVKK data minimization. Instead, each user's token is stored strictly inside their own `users/{uid}` document (enforced by `request.auth.uid == userId` in `firestore.rules`) and formatted payloads are prepared for server-side dispatch.

## Decision & Consequences
- Users can toggle FCM push notifications in Settings with immediate persistence and token cleanup on opt-out.
- Injectable `tokenProvider` and `tokenSaver` callbacks keep `PushNotificationService` 100% unit-testable without requiring live Google Play Services in CI.
