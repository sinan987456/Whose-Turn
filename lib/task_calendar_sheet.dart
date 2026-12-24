import 'package:flutter/material.dart';

import 'app_localization.dart';
import 'app_theme.dart';
import 'models/chore_models.dart';

Future<void> showTaskCalendarSheet(
  BuildContext context, {
  required List<Task> tasks,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.card(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _TaskCalendarSheet(tasks: tasks),
  );
}

class _TaskCalendarSheet extends StatefulWidget {
  const _TaskCalendarSheet({required this.tasks});

  final List<Task> tasks;

  @override
  State<_TaskCalendarSheet> createState() => _TaskCalendarSheetState();
}

class _TaskCalendarSheetState extends State<_TaskCalendarSheet> {
  late DateTime _focusedMonth;
  late DateTime _selectedDay;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _focusedMonth = DateTime(now.year, now.month, 1);
    _selectedDay = DateTime(now.year, now.month, now.day);
  }

  List<Task> _tasksForDay(DateTime day) {
    return widget.tasks.where((t) {
      if (t.dueDate != null) {
        final d = t.dueDate!;
        if (d.year == day.year && d.month == day.month && d.day == day.day) {
          return true;
        }
        if (t.recurrence == 'weekly' &&
            !day.isBefore(DateTime(d.year, d.month, d.day)) &&
            d.weekday == day.weekday) {
          return true;
        }
        if (t.recurrence == 'daily' &&
            !day.isBefore(DateTime(d.year, d.month, d.day))) {
          return true;
        }
      }
      return false;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    const months = [
      'Ocak',
      'Şubat',
      'Mart',
      'Nisan',
      'Mayıs',
      'Haziran',
      'Temmuz',
      'Ağustos',
      'Eylül',
      'Ekim',
      'Kasım',
      'Aralık',
    ];
    const weekdays = ['Pt', 'Sa', 'Ça', 'Pe', 'Cu', 'Ct', 'Pa'];

    final daysInMonth =
        DateTime(_focusedMonth.year, _focusedMonth.month + 1, 0).day;
    final leadingBlanks = _focusedMonth.weekday - 1;
    final selectedTasks = _tasksForDay(_selectedDay);
    final unscheduled = widget.tasks.where((t) => t.dueDate == null).toList();

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(
                    Icons.calendar_month_outlined,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.tr('Görev Takvimi'),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: AppColors.ink(context),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => setState(() {
                      _focusedMonth = DateTime(
                        _focusedMonth.year,
                        _focusedMonth.month - 1,
                        1,
                      );
                    }),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Text(
                    '${months[_focusedMonth.month - 1]} ${_focusedMonth.year}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink(context),
                    ),
                  ),
                  IconButton(
                    onPressed: () => setState(() {
                      _focusedMonth = DateTime(
                        _focusedMonth.year,
                        _focusedMonth.month + 1,
                        1,
                      );
                    }),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: weekdays
                    .map(
                      (w) => Expanded(
                        child: Center(
                          child: Text(
                            w,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.inkMuted(context),
                            ),
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 6),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: leadingBlanks + daysInMonth,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: 4,
                  crossAxisSpacing: 4,
                  childAspectRatio: 1.05,
                ),
                itemBuilder: (_, index) {
                  if (index < leadingBlanks) return const SizedBox.shrink();
                  final dayNum = index - leadingBlanks + 1;
                  final date = DateTime(
                    _focusedMonth.year,
                    _focusedMonth.month,
                    dayNum,
                  );
                  final isSelected =
                      date.year == _selectedDay.year &&
                      date.month == _selectedDay.month &&
                      date.day == _selectedDay.day;
                  final hasTasks = _tasksForDay(date).isNotEmpty;

                  return InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => setState(() => _selectedDay = date),
                    child: Container(
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppColors.primary
                            : (hasTasks
                                  ? AppColors.primarySurface(context)
                                  : Colors.transparent),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '$dayNum',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: isSelected || hasTasks
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: isSelected
                                  ? Colors.white
                                  : AppColors.ink(context),
                            ),
                          ),
                          if (hasTasks)
                            Container(
                              margin: const EdgeInsets.only(top: 2),
                              width: 5,
                              height: 5,
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? Colors.white
                                    : AppColors.primary,
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 14),
              Text(
                '${_selectedDay.day}.${_selectedDay.month}.${_selectedDay.year} · ${selectedTasks.length} görev',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink(context),
                ),
              ),
              const SizedBox(height: 8),
              if (selectedTasks.isEmpty)
                Text(
                  context.tr('Bu tarihte planlanmış görev yok.'),
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.inkSecondary(context),
                  ),
                )
              else
                ...selectedTasks.map(
                  (t) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      dense: true,
                      leading: const Icon(
                        Icons.event_note_outlined,
                        color: AppColors.primary,
                      ),
                      title: Text(
                        t.title,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        'Sıra: ${t.currentMember} · ${t.effortPoints}/5 efor',
                      ),
                    ),
                  ),
                ),
              if (unscheduled.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Tarihsiz Aktif Görevler (${unscheduled.length})',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.inkMuted(context),
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: unscheduled
                      .take(6)
                      .map(
                        (t) => Chip(
                          label: Text(
                            '${t.title} (${t.currentMember})',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
