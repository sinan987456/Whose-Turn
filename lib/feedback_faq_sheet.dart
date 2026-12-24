import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_localization.dart';
import 'app_theme.dart';

Future<void> showFeedbackFaqSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.card(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => const _FeedbackFaqSheet(),
  );
}

class _FeedbackFaqSheet extends StatefulWidget {
  const _FeedbackFaqSheet();

  @override
  State<_FeedbackFaqSheet> createState() => _FeedbackFaqSheetState();
}

class _FeedbackFaqSheetState extends State<_FeedbackFaqSheet> {
  String _category = 'Öneri';
  String _message = '';

  static const _faqs = <({String q, String a})>[
    (
      q: 'Sıra nasıl adil belirleniyor?',
      a: 'Görev zorluğu (1–5 efor) ve üyelerin geçmiş toplam efor yükü hesaplanır; en hafif yükteki aktif üye öncelikli önerilir.',
    ),
    (
      q: 'Kullanıcı ID (WT-XXXXXX) ne işe yarar?',
      a: 'Her hesabın benzersiz kodudur. Arkadaşının kodunu girerek onu doğrudan ekibine ekleyebilirsin.',
    ),
    (
      q: 'İzinli Modu açarsam ne olur?',
      a: 'Mevcut bekleyen görev sıraları otomatik olarak diğer aktif üyelere dengelenir ve izindeyken sana yeni sıra düşmez.',
    ),
    (
      q: 'Verilerim güvende mi?',
      a: 'Kişisel alanın sadece sana, özel gruplar sadece üyelere açıktır. Asistan çağrılarında gerçek isim ve e-posta maskelenir.',
    ),
  ];

  void _submitFeedback() {
    final text = _message.trim();
    if (text.isEmpty) return;
    final formatted = '[Whose Turn $_category] $text';
    Clipboard.setData(ClipboardData(text: formatted));
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.tr('Geri bildirimin alındı ve panoya kopyalandı. Teşekkürler!'),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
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
                    const Icon(Icons.help_outline_rounded, color: AppColors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        context.tr('Yardım & Geri Bildirim'),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: AppColors.ink(context),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  context.tr('Sık Sorulan Sorular'),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink(context),
                  ),
                ),
                const SizedBox(height: 6),
                ..._faqs.map(
                  (f) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ExpansionTile(
                      tilePadding: const EdgeInsets.symmetric(horizontal: 14),
                      title: Text(
                        f.q,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink(context),
                        ),
                      ),
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              f.a,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AppColors.inkSecondary(context),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  context.tr('Hata Bildir veya Öneri Gönder'),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink(context),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: ['Öneri', 'Hata', 'Genel']
                      .map(
                        (cat) => ChoiceChip(
                          label: Text(cat),
                          selected: _category == cat,
                          onSelected: (_) => setState(() => _category = cat),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  maxLines: 3,
                  onChanged: (v) => _message = v,
                  decoration: InputDecoration(
                    hintText: context.tr('Kısaca yazabilirsin...'),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _submitFeedback,
                    icon: const Icon(Icons.send_rounded, size: 17),
                    label: Text(context.tr('Geri Bildirim Gönder')),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
