class WeeklyAvailability {
  WeeklyAvailability({Map<String, Set<String>>? slotsByDay})
      : slotsByDay = {
          for (final day in days)
            day: {...(slotsByDay?[day] ?? const <String>{})},
        };

  factory WeeklyAvailability.fromFirestoreData(Object? raw) {
    final map = <String, Set<String>>{
      for (final day in days) day: <String>{},
    };
    if (raw is Map) {
      for (final day in days) {
        final value = raw[day];
        if (value is Iterable) {
          map[day] = value
              .map((e) => e.toString())
              .where((slot) => timeSlots.contains(slot))
              .toSet();
        }
      }
    }
    return WeeklyAvailability(slotsByDay: map);
  }

  static const List<String> days = [
    'Pzt',
    'Sal',
    'Çar',
    'Per',
    'Cum',
    'Cmt',
    'Paz',
  ];

  static const List<String> timeSlots = [
    'Sabah',
    'Öğle',
    'Akşam',
  ];

  final Map<String, Set<String>> slotsByDay;

  bool isAvailable(String day) => slotsByDay[day]?.isNotEmpty ?? false;

  bool hasSlot(String day, String slot) =>
      slotsByDay[day]?.contains(slot) ?? false;

  bool get isEmpty => slotsByDay.values.every((slots) => slots.isEmpty);

  int get totalSlots =>
      slotsByDay.values.fold(0, (total, slots) => total + slots.length);

  void toggle(String day) {
    final daySlots = slotsByDay.putIfAbsent(day, () => <String>{});
    if (daySlots.isNotEmpty) {
      daySlots.clear();
    } else {
      daySlots.addAll(timeSlots);
    }
  }

  void toggleSlot(String day, String slot) {
    final daySlots = slotsByDay.putIfAbsent(day, () => <String>{});
    if (daySlots.contains(slot)) {
      daySlots.remove(slot);
    } else {
      daySlots.add(slot);
    }
  }

  Map<String, List<String>> toFirestoreMap() {
    return {
      for (final day in days)
        day: timeSlots
            .where((slot) => slotsByDay[day]?.contains(slot) ?? false)
            .toList(),
    };
  }

  static String dayKeyForDateTime(DateTime time) {
    final index = (time.weekday - 1).clamp(0, days.length - 1);
    return days[index];
  }

  static String slotForDateTime(DateTime time) {
    if (time.hour < 12) return 'Sabah';
    if (time.hour < 18) return 'Öğle';
    return 'Akşam';
  }
}
