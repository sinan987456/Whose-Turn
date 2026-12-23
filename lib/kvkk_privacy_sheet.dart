import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_localization.dart';
import 'app_theme.dart';

const String _kvkkConsentTimestampPref = 'whose_turn_kvkk_consent_at';

Future<void> recordKvkkConsentAccepted() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kvkkConsentTimestampPref,
      DateTime.now().toIso8601String(),
    );
  } catch (_) {}
}

Future<String?> loadKvkkConsentTimestamp() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kvkkConsentTimestampPref);
  } catch (_) {
    return null;
  }
}

/// Builds a KVKK Article 11 portable JSON export of the user's workspace data.
String buildKvkkDataExportJson({
  required String displayName,
  required String email,
  required String userCode,
  required int completedTasks,
  required int totalEffort,
  required List<String> activeTaskTitles,
  String? consentTimestamp,
}) {
  final payload = <String, dynamic>{
    'schema': 'whose_turn_kvkk_export_v1',
    'exportedAt': DateTime.now().toIso8601String(),
    'law': '6698 Sayılı KVKK (Madde 11 - Veri Taşınabilirliği)',
    'user': {
      'displayName': displayName,
      'email': email,
      'userCode': userCode,
      'kvkkConsentAt': consentTimestamp ?? 'Kayıt sırasında onaylandı',
    },
    'aiPrivacyGuarantee': {
      'outboundAlias': 'Member_1',
      'realNameSentToAiApi': false,
      'emailSentToAiApi': false,
      'proofPhotoRetentionDays': 7,
      'firestoreIsolation': 'owner-based personal_workspace + member-scoped groups',
    },
    'activitySummary': {
      'completedTasks': completedTasks,
      'totalEffortPoints': totalEffort,
      'activeTasks': activeTaskTitles,
    },
  };
  return const JsonEncoder.withIndent('  ').convert(payload);
}

Future<void> showKvkkNoticeDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.verified_user_outlined, color: AppColors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              ctx.tr('KVKK Aydınlatma Metni'),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: const [
              _KvkkSection(
                title: '1. Veri Sorumlusu ve Amaç',
                body:
                    'Whose Turn (Sıra Kimde?), 6698 sayılı Kişisel Verilerin Korunması Kanunu (KVKK) kapsamında ad/rumuz, e-posta, kullanıcı ID (WT-XXXXXX), görev geçmişi ve haftalık müsaitlik verilerini yalnızca adil görev paylaşımı amacıyla işler.',
              ),
              _KvkkSection(
                title: '2. Yapay Zeka Anonimleştirme',
                body:
                    'Gemini AI analiz ve sohbet çağrılarında gerçek adınız veya e-posta adresiniz asla dış API\'ye gönderilmez. Üyeler Member_1, Member_2 şeklinde maskelenir; yanıt yalnızca cihazınızda gerçek isimlerle eşleştirilir.',
              ),
              _KvkkSection(
                title: '3. Kanıt Fotoğrafları ve Güvenlik',
                body:
                    'Görev tamamlarken isteğe bağlı yüklenen kanıt fotoğrafları 7 gün sonra otomatik temizlenir. Kişisel alanınız yalnızca size, özel gruplar yalnızca grup üyelerine açıktır.',
              ),
              _KvkkSection(
                title: '4. KVKK Madde 11 Haklarınız',
                body:
                    'Ayarlar → KVKK & Veri Gizliliği menüsünden verilerinizi JSON olarak dışa aktarabilir, şifrenizi güncelleyebilir veya Hesabımı Kalıcı Sil ile tüm verilerinizi kalıcı olarak silebilirsiniz.',
              ),
            ],
          ),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(ctx.tr('Anladım')),
        ),
      ],
    ),
  );
}

Future<void> showKvkkPrivacySheet(
  BuildContext context, {
  required String displayName,
  required String email,
  required String userCode,
  required int completedTasks,
  required int totalEffort,
  required List<String> activeTaskTitles,
  required VoidCallback onDeleteAccount,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.card(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _KvkkPrivacySheet(
      displayName: displayName,
      email: email,
      userCode: userCode,
      completedTasks: completedTasks,
      totalEffort: totalEffort,
      activeTaskTitles: activeTaskTitles,
      onDeleteAccount: onDeleteAccount,
    ),
  );
}

class _KvkkPrivacySheet extends StatefulWidget {
  const _KvkkPrivacySheet({
    required this.displayName,
    required this.email,
    required this.userCode,
    required this.completedTasks,
    required this.totalEffort,
    required this.activeTaskTitles,
    required this.onDeleteAccount,
  });

  final String displayName;
  final String email;
  final String userCode;
  final int completedTasks;
  final int totalEffort;
  final List<String> activeTaskTitles;
  final VoidCallback onDeleteAccount;

  @override
  State<_KvkkPrivacySheet> createState() => _KvkkPrivacySheetState();
}

class _KvkkPrivacySheetState extends State<_KvkkPrivacySheet> {
  String? _consentAt;

  @override
  void initState() {
    super.initState();
    _loadConsent();
  }

  Future<void> _loadConsent() async {
    final ts = await loadKvkkConsentTimestamp();
    if (!mounted) return;
    setState(() => _consentAt = ts);
  }

  Future<void> _exportJson() async {
    final jsonText = buildKvkkDataExportJson(
      displayName: widget.displayName,
      email: widget.email,
      userCode: widget.userCode,
      completedTasks: widget.completedTasks,
      totalEffort: widget.totalEffort,
      activeTaskTitles: widget.activeTaskTitles,
      consentTimestamp: _consentAt,
    );
    await Clipboard.setData(ClipboardData(text: jsonText));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.tr('KVKK veri dışa aktarımı (JSON) panoya kopyalandı.'),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final safeName = widget.displayName.trim().isEmpty
        ? 'Kullanıcı'
        : widget.displayName.trim();
    final safeEmail = widget.email.trim().isEmpty
        ? 'kayitli-degil'
        : widget.email.trim();

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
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
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.primarySurface(context),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.privacy_tip_outlined,
                    color: AppColors.primary,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr('KVKK & Veri Gizliliği'),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: AppColors.ink(context),
                        ),
                      ),
                      Text(
                        context.tr('6698 Sayılı Kanun · Anonim AI & Veri Hakları'),
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.inkSecondary(context),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.muted(context),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.stroke(context)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.shield_outlined,
                        size: 18,
                        color: AppColors.secondary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        context.tr('Canlı AI Anonimleştirme Önizlemesi'),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink(context),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Cihazında: $safeName ($safeEmail · ${widget.userCode})',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.inkSecondary(context),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'AI API\'ye Giden: Member_1 · ${widget.completedTasks} görev · ${widget.totalEffort} efor (isim & e-posta gizli)',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.secondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _KvkkPolicyTile(
              icon: Icons.auto_delete_outlined,
              title: context.tr('7 Günlük Fotoğraf Kanıtı Temizliği'),
              subtitle: context.tr(
                'Yüklenen görev kanıt fotoğrafları 7 gün sonra otomatik temizlenir.',
              ),
            ),
            _KvkkPolicyTile(
              icon: Icons.lock_outline_rounded,
              title: context.tr('Owner-Based Firestore İzolasyonu'),
              subtitle: context.tr(
                'Kişisel çalışma alanın sadece sana, özel gruplar sadece üyelere açıktır.',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => showKvkkNoticeDialog(context),
                    icon: const Icon(Icons.description_outlined, size: 18),
                    label: Text(context.tr('Aydınlatma Metni')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    key: const Key('kvkk-export-btn'),
                    onPressed: _exportJson,
                    icon: const Icon(Icons.download_outlined, size: 18),
                    label: Text(context.tr('Verimi İndir (JSON)')),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: AppColors.danger),
                onPressed: () {
                  Navigator.pop(context);
                  widget.onDeleteAccount();
                },
                icon: const Icon(Icons.delete_forever_outlined, size: 18),
                label: Text(context.tr('KVKK Madde 11: Hesabımı ve Verilerimi Sil')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KvkkSection extends StatelessWidget {
  const _KvkkSection({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: AppColors.ink(context),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            body,
            style: TextStyle(
              fontSize: 12,
              height: 1.4,
              color: AppColors.inkSecondary(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _KvkkPolicyTile extends StatelessWidget {
  const _KvkkPolicyTile({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink(context),
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.inkSecondary(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
