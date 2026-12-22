import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_localization.dart';
import 'app_theme.dart';

const String _onboardingSeenKey = 'whose_turn_onboarding_seen';

Future<bool> hasSeenOnboarding() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_onboardingSeenKey) ?? false;
  } catch (_) {
    return true;
  }
}

Future<void> markOnboardingSeen() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_onboardingSeenKey, true);
  } catch (_) {}
}

Future<void> showOnboardingModal(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.card(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (ctx) => const _OnboardingSheet(),
  );
}

class _OnboardingSheet extends StatefulWidget {
  const _OnboardingSheet();

  @override
  State<_OnboardingSheet> createState() => _OnboardingSheetState();
}

class _OnboardingSheetState extends State<_OnboardingSheet> {
  final PageController _controller = PageController();
  int _page = 0;

  static const List<({
    IconData icon,
    Color color,
    String title,
    String body,
  })> _slides = [
    (
      icon: Icons.swap_horiz_rounded,
      color: AppColors.magenta,
      title: 'Adil Görev & Proje Sırası',
      body:
          'Ev işlerini veya proje görevlerini 1-5 efor puanıyla sıraya koy, son tarih ve tekrarlama ekle, kimsenin yükü ağırlaşmasın.',
    ),
    (
      icon: Icons.groups_rounded,
      color: AppColors.cobalt,
      title: 'Kullanıcı ID ile Anında Ekip Kur',
      body:
          'Herkesin kendine özel WT-... ID\'si vardır. Arkadaşının ID\'sini aratıp ekibine ekle, performans puanlarıyla en uyumlu projeleri keşfet.',
    ),
    (
      icon: Icons.forum_rounded,
      color: AppColors.secondary,
      title: 'Akıllı Asistan & Şeffaf Adalet',
      body:
          'Sağ alt köşedeki asistanla haftalık plan çıkar, efor dengesini kontrol et ve KVKK uyumlu gizlilikle güvenle çalış.',
    ),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    await markOnboardingSeen();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _page == _slides.length - 1;
    return SizedBox(
      height: 440,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 22),
        child: Column(
          children: [
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.stroke(context),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _finish,
                child: Text(context.tr('Atla')),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _slides.length,
                onPageChanged: (idx) => setState(() => _page = idx),
                itemBuilder: (context, index) {
                  final slide = _slides[index];
                  return Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 78,
                        height: 78,
                        decoration: BoxDecoration(
                          color: slide.color.withValues(alpha: .14),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Icon(slide.icon, size: 38, color: slide.color),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        context.tr(slide.title),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: AppColors.ink(context),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        context.tr(slide.body),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.45,
                          color: AppColors.inkSecondary(context),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (int i = 0; i < _slides.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: _page == i ? 22 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: _page == i
                          ? AppColors.primary
                          : AppColors.stroke(context),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                onPressed: isLast
                    ? _finish
                    : () => _controller.nextPage(
                          duration: const Duration(milliseconds: 240),
                          curve: Curves.easeOut,
                        ),
                child: Text(context.tr(isLast ? 'Başlayalım' : 'Devam Et')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
