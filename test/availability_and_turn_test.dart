import 'package:flutter_test/flutter_test.dart';
import 'package:sira_kimde/availability.dart';
import 'package:sira_kimde/group_service.dart';

void main() {
  group('WeeklyAvailability', () {
    test('toggles individual day/time slots and serializes to Firestore map', () {
      final availability = WeeklyAvailability();
      expect(availability.isEmpty, isTrue);

      availability.toggleSlot('Pzt', 'Sabah');
      availability.toggleSlot('Pzt', 'Akşam');
      availability.toggleSlot('Çar', 'Öğle');

      expect(availability.hasSlot('Pzt', 'Sabah'), isTrue);
      expect(availability.hasSlot('Pzt', 'Öğle'), isFalse);
      expect(availability.isAvailable('Pzt'), isTrue);
      expect(availability.totalSlots, 3);

      final restored = WeeklyAvailability.fromFirestoreData(
        availability.toFirestoreMap(),
      );
      expect(restored.hasSlot('Pzt', 'Sabah'), isTrue);
      expect(restored.hasSlot('Pzt', 'Akşam'), isTrue);
      expect(restored.hasSlot('Çar', 'Öğle'), isTrue);
      expect(restored.totalSlots, 3);
    });
  });

  group('Availability & effort-aware turn picking', () {
    test('filters available members for the target slot and balances effort', () {
      // Monday at 10:00 -> 'Pzt', 'Sabah'
      final mondayMorning = DateTime(2026, 12, 14, 10, 0);
      final profiles = <String, Map<String, dynamic>>{
        'u1': {
          'availability': {
            'Pzt': ['Akşam'],
          },
        },
        'u2': {
          'availability': {
            'Pzt': ['Sabah'],
          },
        },
        'u3': {
          'availability': {
            'Pzt': ['Sabah'],
          },
        },
      };

      final available = availableMemberUidsForSlot(
        memberProfiles: profiles,
        now: mondayMorning,
      );
      expect(available, {'u2', 'u3'});

      final picked = pickNextMemberUid(
        memberUids: const ['u1', 'u2', 'u3'],
        turn: 0,
        completedEffortByUid: const {'u1': 0, 'u2': 8, 'u3': 3},
        availableUids: available,
      );
      expect(picked, 'u3');
    });
  });
}
