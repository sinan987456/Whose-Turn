import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sira_kimde/push_notification_service.dart';

void main() {
  test('PushNotificationService persists opt-in preference and syncs token', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    String? savedUid;
    String? savedToken;
    bool? savedEnabled;

    final service = PushNotificationService(
      tokenProvider: () async => 'fcm-test-token-123',
      tokenSaver: (uid, token, enabled) async {
        savedUid = uid;
        savedToken = token;
        savedEnabled = enabled;
      },
    );

    await service.loadPreference();
    expect(service.enabled.value, isTrue);

    final token = await service.syncForUser('user-abc');
    expect(token, 'fcm-test-token-123');
    expect(savedUid, 'user-abc');
    expect(savedToken, 'fcm-test-token-123');
    expect(savedEnabled, isTrue);

    await service.setEnabled(false, uid: 'user-abc');
    expect(service.enabled.value, isFalse);
    expect(savedToken, isNull);
    expect(savedEnabled, isFalse);
  });

  test('PushNotificationService formats turn alert FCM payload cleanly', () {
    final payload = PushNotificationService.buildTurnAlertPayload(
      taskTitle: 'Mutfak temizliği',
      assigneeName: 'Emre',
      effortPoints: 4,
    );

    expect(
      (payload['notification'] as Map<String, String>)['title'],
      contains('Mutfak temizliği'),
    );
    expect(
      (payload['data'] as Map<String, String>)['type'],
      'turn_reminder',
    );
    expect(
      ((payload['android'] as Map<String, dynamic>)['notification']
          as Map<String, String>)['channel_id'],
      PushNotificationService.defaultChannelId,
    );
  });
}
