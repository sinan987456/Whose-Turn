import 'package:flutter/material.dart';

enum GroupCategory {
  project('project', 'Proje Ekibi', Icons.rocket_launch_rounded),
  study('study', 'Okul / Ders', Icons.school_rounded),
  home('home', 'Ev / Oda', Icons.home_rounded),
  community('community', 'Etkinlik / Topluluk', Icons.celebration_rounded),
  general('general', 'Genel Ekip', Icons.workspaces_rounded);

  const GroupCategory(this.id, this.label, this.icon);

  final String id;
  final String label;
  final IconData icon;

  static GroupCategory fromId(String? raw) {
    for (final value in values) {
      if (value.id == raw) return value;
    }
    return GroupCategory.general;
  }

  List<String> get rolePresets {
    switch (this) {
      case GroupCategory.project:
        return const [
          'Proje Lideri',
          'Geliştirici',
          'Tasarımcı',
          'Araştırmacı',
          'Test / QA',
          'Üye',
        ];
      case GroupCategory.study:
        return const [
          'Ekip Lideri',
          'Araştırmacı',
          'Sunum',
          'Yazar',
          'Üye',
        ];
      case GroupCategory.home:
        return const ['Ev Sahibi', 'Üye', 'Misafir'];
      case GroupCategory.community:
        return const [
          'Organizatör',
          'İletişim',
          'Lojistik',
          'Gönüllü',
          'Üye',
        ];
      case GroupCategory.general:
        return const ['Ekip Lideri', 'Koordinatör', 'Üye'];
    }
  }

  List<({String title, int effort, String mode})> get starterTasks {
    switch (this) {
      case GroupCategory.project:
        return const [
          (title: 'Proje mimarisi ve görev dağılımı', effort: 5, mode: 'turn'),
          (title: 'Haftalık ilerleme raporu ve test', effort: 3, mode: 'turn'),
          (title: 'Toplantı notlarını özetle', effort: 1, mode: 'open'),
        ];
      case GroupCategory.study:
        return const [
          (title: 'Kaynak araştırması ve literatür özeti', effort: 4, mode: 'open'),
          (title: 'Sunum slaytlarını hazırla', effort: 3, mode: 'turn'),
          (title: 'Taslak yazım kontrolü', effort: 2, mode: 'open'),
        ];
      case GroupCategory.home:
        return const [
          (title: 'Bulaşıkları yıka', effort: 2, mode: 'turn'),
          (title: 'Çöpleri çıkar', effort: 1, mode: 'open'),
          (title: 'Mutfağı temizle', effort: 4, mode: 'turn'),
        ];
      case GroupCategory.community:
        return const [
          (title: 'Etkinlik mekanı ve takvim planı', effort: 4, mode: 'turn'),
          (title: 'Duyuru paylaşımı yap', effort: 1, mode: 'open'),
          (title: 'Katılımcı listesi kontrolü', effort: 2, mode: 'open'),
        ];
      case GroupCategory.general:
        return const [
          (title: 'Haftalık planlama toplantısı', effort: 2, mode: 'turn'),
          (title: 'Açık görevleri gözden geçir', effort: 1, mode: 'open'),
        ];
    }
  }
}
