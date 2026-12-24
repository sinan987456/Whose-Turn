import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_localization.dart';
import 'app_theme.dart';

const String _dailyRemindersPrefKey = 'whose_turn_daily_reminders';

Future<bool> loadDailyRemindersEnabled() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_dailyRemindersPrefKey) ?? true;
  } catch (_) {
    return true;
  }
}

Future<void> setDailyRemindersEnabled(bool enabled) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_dailyRemindersPrefKey, enabled);
  } catch (_) {}
}

class AppNotificationItem {
  const AppNotificationItem({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final String? actionLabel;
  final VoidCallback? onAction;
}

Future<void> showNotificationsSheet(
  BuildContext context, {
  required List<AppNotificationItem> items,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.card(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.stroke(ctx),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Icon(
                  Icons.notifications_none_rounded,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    ctx.tr('Bildirimler (${items.length})'),
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                      color: AppColors.ink(ctx),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: Column(
                    children: [
                      Icon(
                        Icons.check_circle_outline_rounded,
                        size: 40,
                        color: AppColors.secondary,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        ctx.tr('Yeni bildirimin yok, her şey yolunda!'),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.inkSecondary(ctx),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 380),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, index) {
                    final item = items[index];
                    return Card(
                      margin: EdgeInsets.zero,
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: item.color.withValues(alpha: .14),
                          child: Icon(item.icon, color: item.color, size: 20),
                        ),
                        title: Text(
                          item.title,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                        subtitle: Text(
                          item.subtitle,
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: item.actionLabel != null &&
                                item.onAction != null
                            ? TextButton(
                                onPressed: () {
                                  Navigator.pop(ctx);
                                  item.onAction!();
                                },
                                child: Text(ctx.tr(item.actionLabel!)),
                              )
                            : null,
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
