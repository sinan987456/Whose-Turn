import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'app_localization.dart';
import 'app_theme.dart';

class CompleteTaskResult {
  const CompleteTaskResult({
    required this.effortPoints,
    required this.rating,
    this.note = '',
    this.tags = const <String>[],
    this.photoBytes,
    this.photoExtension = 'jpg',
  });

  final int effortPoints;
  final int rating;
  final String note;
  final List<String> tags;
  final Uint8List? photoBytes;
  final String photoExtension;
}

const List<String> quickFeedbackTags = <String>[
  'Tertemiz',
  'Hızlı',
  'Özenli',
  'Yardımlaşma',
  'Eksik Kaldı',
];

Future<CompleteTaskResult?> showCompleteTaskSheet(
  BuildContext context, {
  required String taskTitle,
  required String memberName,
  int initialEffort = 1,
  bool showRating = true,
  bool showNoteAndPhoto = false,
}) {
  return showModalBottomSheet<CompleteTaskResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.card(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (context) => _CompleteTaskSheet(
      taskTitle: taskTitle,
      memberName: memberName,
      initialEffort: initialEffort,
      showRating: showRating,
      showNoteAndPhoto: showNoteAndPhoto,
    ),
  );
}

class _CompleteTaskSheet extends StatefulWidget {
  const _CompleteTaskSheet({
    required this.taskTitle,
    required this.memberName,
    required this.initialEffort,
    required this.showRating,
    required this.showNoteAndPhoto,
  });

  final String taskTitle;
  final String memberName;
  final int initialEffort;
  final bool showRating;
  final bool showNoteAndPhoto;

  @override
  State<_CompleteTaskSheet> createState() => _CompleteTaskSheetState();
}

class _CompleteTaskSheetState extends State<_CompleteTaskSheet> {
  final TextEditingController _noteCtrl = TextEditingController();
  final ImagePicker _picker = ImagePicker();
  late int _effort;
  int _rating = 5;
  final Set<String> _selectedTags = <String>{};
  Uint8List? _photoBytes;
  String _photoExt = 'jpg';
  bool _pickingPhoto = false;

  @override
  void initState() {
    super.initState();
    _effort = widget.initialEffort.clamp(1, 5);
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    if (_pickingPhoto) return;
    setState(() => _pickingPhoto = true);
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 720,
        maxHeight: 720,
        imageQuality: 58,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final nameParts = file.name.split('.');
      final ext = nameParts.length > 1 ? nameParts.last.toLowerCase() : 'jpg';
      if (!mounted) return;
      setState(() {
        _photoBytes = bytes;
        _photoExt = ext == 'png' ? 'png' : 'jpg';
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('Fotoğraf seçilemedi: $e'))),
      );
    } finally {
      if (mounted) setState(() => _pickingPhoto = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        22,
        12,
        22,
        MediaQuery.of(context).padding.bottom + bottomInset + 22,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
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
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.secondarySoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.task_alt_rounded,
                    color: AppColors.secondary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr(widget.taskTitle),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        context.tr('Tamamlayan: ${widget.memberName}'),
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.inkSecondary(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              context.tr('Efor Puanı'),
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.ink(context),
              ),
            ),
            const SizedBox(height: 8),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 1, label: Text('1')),
                ButtonSegment(value: 2, label: Text('2')),
                ButtonSegment(value: 3, label: Text('3')),
                ButtonSegment(value: 4, label: Text('4')),
                ButtonSegment(value: 5, label: Text('5')),
              ],
              selected: {_effort},
              onSelectionChanged: (s) => setState(() => _effort = s.first),
            ),
            if (widget.showRating) ...[
              const SizedBox(height: 16),
              Text(
                context.tr('Görev Puanı'),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink(context),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: List.generate(5, (index) {
                  final value = index + 1;
                  return IconButton(
                    onPressed: () => setState(() => _rating = value),
                    icon: Icon(
                      value <= _rating
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      color: AppColors.warning,
                      size: 32,
                    ),
                  );
                }),
              ),
              const SizedBox(height: 10),
              Text(
                context.tr('Hızlı Etiketler'),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.inkSecondary(context),
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: quickFeedbackTags.map((tag) {
                  final selected = _selectedTags.contains(tag);
                  return FilterChip(
                    label: Text(context.tr(tag)),
                    selected: selected,
                    onSelected: (val) => setState(() {
                      if (val) {
                        _selectedTags.add(tag);
                      } else {
                        _selectedTags.remove(tag);
                      }
                    }),
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 14),
            TextField(
              controller: _noteCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: context.tr('Tamamlama Notu (isteğe bağlı)'),
                hintText: context.tr('Örn. Tezgah ve ocak silindi.'),
              ),
            ),
            if (widget.showNoteAndPhoto) ...[
              const SizedBox(height: 14),
              Text(
                context.tr('Fotoğraf Kanıtı (isteğe bağlı)'),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink(context),
                ),
              ),
              const SizedBox(height: 8),
              if (_photoBytes != null) ...[
                Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.memory(
                        _photoBytes!,
                        height: 150,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      ),
                    ),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.black.withValues(alpha: .65),
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () => setState(() => _photoBytes = null),
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickingPhoto
                          ? null
                          : () => _pickPhoto(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined, size: 18),
                      label: Text(context.tr('Galeriden Seç')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickingPhoto
                          ? null
                          : () => _pickPhoto(ImageSource.camera),
                      icon: const Icon(Icons.camera_alt_outlined, size: 18),
                      label: Text(context.tr('Kamera')),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton.icon(
                onPressed: () => Navigator.pop(
                  context,
                  CompleteTaskResult(
                    effortPoints: _effort,
                    rating: _rating,
                    note: _noteCtrl.text.trim(),
                    tags: _selectedTags.toList(),
                    photoBytes: _photoBytes,
                    photoExtension: _photoExt,
                  ),
                ),
                icon: const Icon(Icons.check_rounded),
                label: Text(context.tr('Kaydet ve Tamamla')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
