import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Top-level background handler required by Firebase Cloud Messaging.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {
    // Ignore background initialization issues on unsupported platforms/tests.
  }
}

/// Manages Firebase Cloud Messaging (FCM) permissions, device tokens,
/// foreground alerts, and user opt-in preferences.
class PushNotificationService {
  PushNotificationService({
    this.tokenProvider,
    this.tokenSaver,
  });

  static final PushNotificationService instance = PushNotificationService();

  static const String _prefKey = 'fcm_notifications_enabled';
  static const String defaultChannelId = 'whose_turn_alerts';

  final Future<String?> Function()? tokenProvider;
  final Future<void> Function(String uid, String? token, bool enabled)?
  tokenSaver;

  final ValueNotifier<bool> enabled = ValueNotifier<bool>(true);
  final ValueNotifier<String?> lastForegroundMessage = ValueNotifier<String?>(
    null,
  );

  String? _currentToken;
  String? get currentToken => _currentToken;

  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<String>? _tokenRefreshSub;

  Future<void> loadPreference() async {
    final prefs = await SharedPreferences.getInstance();
    enabled.value = prefs.getBool(_prefKey) ?? true;
  }

  /// Requests FCM permission, fetches the device token, and stores it under
  /// `users/{uid}` when push notifications are enabled.
  Future<String?> syncForUser(String? uid) async {
    if (uid == null || uid.trim().isEmpty) return null;
    if (!enabled.value) {
      await _persistToken(uid, null, false);
      return null;
    }

    try {
      String? token;
      if (tokenProvider != null) {
        token = await tokenProvider!();
      } else {
        final messaging = FirebaseMessaging.instance;
        final settings = await messaging.requestPermission(
          alert: true,
          badge: true,
          sound: true,
        );
        final allowed =
            settings.authorizationStatus == AuthorizationStatus.authorized ||
            settings.authorizationStatus == AuthorizationStatus.provisional;
        if (!allowed) {
          await _persistToken(uid, null, false);
          return null;
        }
        // ignore: deprecated_member_use
        token = await messaging.getToken();
        _listenToStreams(uid, messaging);
      }
      _currentToken = token;
      await _persistToken(uid, token, true);
      return token;
    } catch (_) {
      // Graceful fallback in demo mode, emulators without Play Services, or tests.
      return null;
    }
  }

  Future<void> setEnabled(bool value, {String? uid}) async {
    enabled.value = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefKey, value);
    if (uid != null && uid.trim().isEmpty == false) {
      if (value) {
        await syncForUser(uid);
      } else {
        _currentToken = null;
        await _persistToken(uid, null, false);
      }
    }
  }

  void _listenToStreams(String uid, FirebaseMessaging messaging) {
    _foregroundSub?.cancel();
    _foregroundSub = FirebaseMessaging.onMessage.listen((message) {
      final title = message.notification?.title ?? 'Sıra Kimde?';
      final body = message.notification?.body ?? '';
      lastForegroundMessage.value = body.isEmpty ? title : '$title: $body';
    });

    _tokenRefreshSub?.cancel();
    // ignore: deprecated_member_use
    _tokenRefreshSub = messaging.onTokenRefresh.listen((newToken) {
      _currentToken = newToken;
      if (enabled.value) {
        unawaited(_persistToken(uid, newToken, true));
      }
    });
  }

  Future<void> _persistToken(String uid, String? token, bool isEnabled) async {
    if (tokenSaver != null) {
      await tokenSaver!(uid, token, isEnabled);
      return;
    }
    try {
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'uid': uid,
        'fcmToken': token,
        'pushEnabled': isEnabled,
        'fcmUpdatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {
      // Ignore Firestore write failures when offline or in demo mode.
    }
  }

  /// Formats a standardized FCM notification payload for turn reminders.
  static Map<String, dynamic> buildTurnAlertPayload({
    required String taskTitle,
    required String assigneeName,
    required int effortPoints,
    String channelId = defaultChannelId,
  }) {
    return <String, dynamic>{
      'notification': <String, String>{
        'title': 'Sıra sende: $taskTitle',
        'body': '$assigneeName · Efor $effortPoints/5 görevi seni bekliyor.',
      },
      'android': <String, dynamic>{
        'notification': <String, String>{'channel_id': channelId},
      },
      'data': <String, String>{
        'type': 'turn_reminder',
        'taskTitle': taskTitle,
        'effortPoints': '$effortPoints',
      },
    };
  }

  Future<void> dispose() async {
    await _foregroundSub?.cancel();
    await _tokenRefreshSub?.cancel();
  }
}
