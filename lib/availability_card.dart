import 'package:flutter/material.dart';

import 'app_localization.dart';
import 'app_theme.dart';
import 'availability.dart';

class AvailabilityCard extends StatefulWidget {
  const AvailabilityCard({
    required this.availability,
    this.onChanged,
    this.isSaving = false,
    super.key,
  });

  final WeeklyAvailability availability;
  final Future<void> Function(WeeklyAvailability updated)? onChanged;
  final bool isSaving;

  @override
  State<AvailabilityCard> createState() => _AvailabilityCardState();
}

class _AvailabilityCardState extends State<AvailabilityCard> {
  Future<void> _toggleSlot(String day, String slot) async {
    setState(() => widget.availability.toggleSlot(day, slot));
    await widget.onChanged?.call(widget.availability);
  }

  IconData _slotIcon(String slot) {
    switch (slot) {
      case 'Sabah':
        return Icons.wb_twilight_rounded;
      case 'Öğle':
        return Icons.wb_sunny_outlined;
      default:
        return Icons.nights_stay_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final todayKey = WeeklyAvailability.dayKeyForDateTime(DateTime.now());
    final currentSlot = WeeklyAvailability.slotForDateTime(DateTime.now());

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.secondarySurface(context),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(
                    Icons.calendar_month_rounded,
                    color: AppColors.secondary,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr('Haftalık Müsaitlik'),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink(context),
                        ),
                      ),
                      Text(
                        context.tr(
                          'Sıra dağıtımı müsait dilimlerine göre yapılır.',
                        ),
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.inkSecondary(context),
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.isSaving)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primarySurface(context),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      context.tr('${widget.availability.totalSlots} dilim'),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const SizedBox(width: 46),
                for (final slot in WeeklyAvailability.timeSlots)
                  Expanded(
                    child: Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _slotIcon(slot),
                            size: 14,
                            color: AppColors.inkSecondary(context),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            context.tr(slot),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.inkSecondary(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            for (final day in WeeklyAvailability.days)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    SizedBox(
                      width: 46,
                      child: Text(
                        context.tr(day),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: day == todayKey
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: day == todayKey
                              ? AppColors.primary
                              : AppColors.ink(context),
                        ),
                      ),
                    ),
                    for (final slot in WeeklyAvailability.timeSlots)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: Builder(
                            builder: (context) {
                              final selected =
                                  widget.availability.hasSlot(day, slot);
                              final isNow =
                                  day == todayKey && slot == currentSlot;
                              return InkWell(
                                borderRadius: BorderRadius.circular(11),
                                onTap: widget.isSaving
                                    ? null
                                    : () => _toggleSlot(day, slot),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 160),
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? AppColors.primary
                                        : AppColors.muted(context),
                                    borderRadius: BorderRadius.circular(11),
                                    border: Border.all(
                                      color: isNow
                                          ? AppColors.secondary
                                          : (selected
                                                ? AppColors.primary
                                                : AppColors.stroke(context)),
                                      width: isNow ? 1.6 : 1,
                                    ),
                                  ),
                                  child: Icon(
                                    selected
                                        ? Icons.check_rounded
                                        : Icons.add_rounded,
                                    size: 16,
                                    color: selected
                                        ? Colors.white
                                        : AppColors.inkMuted(context),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
