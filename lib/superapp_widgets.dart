import 'package:flutter/material.dart';

import 'app_localization.dart';
import 'app_theme.dart';

class SuperAppHeader extends StatelessWidget {
  const SuperAppHeader({
    required this.searchController,
    required this.searchHint,
    required this.onSearchChanged,
    required this.modeLabel,
    required this.avatarText,
    required this.onAvatarTap,
    required this.onSignOut,
    required this.onInfo,
    this.onSettings,
    this.onNotifications,
    this.notificationCount = 0,
    this.onToggleTheme,
    this.gradient = AppColors.magentaGradient,
    super.key,
  });

  final TextEditingController searchController;
  final String searchHint;
  final ValueChanged<String> onSearchChanged;
  final String modeLabel;
  final String avatarText;
  final VoidCallback onAvatarTap;
  final VoidCallback onSignOut;
  final VoidCallback onInfo;
  final VoidCallback? onSettings;
  final VoidCallback? onNotifications;
  final int notificationCount;
  final VoidCallback? onToggleTheme;
  final LinearGradient gradient;

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top;
    final dark = isDarkMode(context);

    return Container(
      decoration: BoxDecoration(
        gradient: dark
            ? const LinearGradient(
                colors: [Color(0xFF83113B), Color(0xFFB51652)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : gradient,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(18, topPad + 8, 10, 12),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .2),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.swap_horiz_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              context.tr('Sıra Kimde?'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -0.4,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: .22),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              context.tr(modeLabel),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (onNotifications != null)
                      IconButton(
                        key: const Key('notifications-button'),
                        tooltip: context.tr('Bildirimler'),
                        onPressed: onNotifications,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 34,
                          minHeight: 34,
                        ),
                        icon: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            const Icon(
                              Icons.notifications_none_rounded,
                              color: Colors.white,
                              size: 21,
                            ),
                            if (notificationCount > 0)
                              Positioned(
                                right: -2,
                                top: -2,
                                child: Container(
                                  width: 8,
                                  height: 8,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFFACC15),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                    IconButton(
                      key: const Key('settings-button'),
                      tooltip: context.tr('Ayarlar'),
                      onPressed: onSettings,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 34,
                        minHeight: 34,
                      ),
                      icon: const Icon(
                        Icons.settings_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    IconButton(
                      key: const Key('theme-toggle-button'),
                      tooltip: context.tr(dark ? 'Aydınlık Mod' : 'Koyu Mod'),
                      onPressed: onToggleTheme ?? toggleAppThemeMode,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 34,
                        minHeight: 34,
                      ),
                      icon: Icon(
                        dark
                            ? Icons.light_mode_rounded
                            : Icons.dark_mode_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    IconButton(
                      tooltip: context.tr('Bilgi'),
                      onPressed: onInfo,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 34,
                        minHeight: 34,
                      ),
                      icon: const Icon(
                        Icons.info_outline_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    IconButton(
                      tooltip: context.tr('Çıkış yap'),
                      onPressed: onSignOut,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 34,
                        minHeight: 34,
                      ),
                      icon: const Icon(
                        Icons.logout_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  height: 46,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: dark ? AppColors.darkSurface : Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: dark
                        ? Border.all(color: AppColors.darkBorder)
                        : null,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: dark ? .28 : .12),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.search_rounded,
                        color: AppColors.inkMuted(context),
                        size: 21,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          key: const Key('superapp-search-field'),
                          controller: searchController,
                          onChanged: onSearchChanged,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.ink(context),
                          ),
                          decoration: InputDecoration(
                            hintText: context.tr(searchHint),
                            hintStyle: TextStyle(
                              fontSize: 13.5,
                              color: AppColors.inkMuted(context),
                              fontWeight: FontWeight.w500,
                            ),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            filled: false,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                      ValueListenableBuilder<TextEditingValue>(
                        valueListenable: searchController,
                        builder: (context, value, _) {
                          if (value.text.isEmpty) {
                            return const SizedBox.shrink();
                          }
                          return GestureDetector(
                            key: const Key('superapp-search-clear'),
                            onTap: () {
                              searchController.clear();
                              onSearchChanged('');
                            },
                            child: Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: AppColors.inkMuted(context),
                              ),
                            ),
                          );
                        },
                      ),
                      GestureDetector(
                        onTap: onAvatarTap,
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: const BoxDecoration(
                            gradient: AppColors.magentaGradient,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            avatarText,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(
            height: 22,
            decoration: BoxDecoration(
              color: AppColors.bg(context),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(26),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class SuperAppPromoSlide {
  const SuperAppPromoSlide({
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.ctaLabel,
    required this.icon,
    required this.gradient,
    required this.onTap,
  });

  final String badge;
  final String title;
  final String subtitle;
  final String ctaLabel;
  final IconData icon;
  final LinearGradient gradient;
  final VoidCallback onTap;
}

class SuperAppPromoCarousel extends StatefulWidget {
  const SuperAppPromoCarousel({required this.slides, super.key});

  final List<SuperAppPromoSlide> slides;

  @override
  State<SuperAppPromoCarousel> createState() => _SuperAppPromoCarouselState();
}

class _SuperAppPromoCarouselState extends State<SuperAppPromoCarousel> {
  late final PageController _controller = PageController(
    viewportFraction: 0.90,
  );
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.slides.isEmpty) return const SizedBox.shrink();
    final dark = isDarkMode(context);

    return Column(
      children: [
        SizedBox(
          height: 162,
          child: PageView.builder(
            controller: _controller,
            padEnds: false,
            itemCount: widget.slides.length,
            onPageChanged: (index) => setState(() => _page = index),
            itemBuilder: (context, index) {
              final slide = widget.slides[index];
              return Padding(
                padding: EdgeInsets.only(
                  left: index == 0 ? 18 : 6,
                  right: index == widget.slides.length - 1 ? 18 : 6,
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(22),
                  onTap: slide.onTap,
                  child: Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: slide.gradient,
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: [
                        BoxShadow(
                          color: slide.gradient.colors.first.withValues(
                            alpha: dark ? .35 : .28,
                          ),
                          blurRadius: 16,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Stack(
                      children: [
                        Positioned(
                          right: -18,
                          bottom: -18,
                          child: Icon(
                            slide.icon,
                            size: 112,
                            color: Colors.white.withValues(alpha: .14),
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: .22),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                context.tr(slide.badge),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  context.tr(slide.title),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 19,
                                    fontWeight: FontWeight.w900,
                                    height: 1.15,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        context.tr(slide.subtitle),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: Colors.white.withValues(
                                            alpha: .9,
                                          ),
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: Text(
                                        context.tr(slide.ctaLabel),
                                        style: TextStyle(
                                          color: slide.gradient.colors.first,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (int i = 0; i < widget.slides.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: _page == i ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: _page == i
                      ? AppColors.magenta
                      : (dark ? AppColors.darkBorder : const Color(0xFFD1D5DB)),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class SuperAppQuickAction {
  const SuperAppQuickAction({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
    this.badgeCount,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final int? badgeCount;
}

class SuperAppQuickGrid extends StatelessWidget {
  const SuperAppQuickGrid({
    required this.title,
    required this.actions,
    super.key,
  });

  final String title;
  final List<SuperAppQuickAction> actions;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr(title),
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w900,
              color: AppColors.ink(context),
              letterSpacing: -0.35,
            ),
          ),
          const SizedBox(height: 14),
          for (int rowStart = 0; rowStart < actions.length; rowStart += 4) ...[
            if (rowStart > 0) const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (int i = 0; i < 4; i++)
                  Expanded(
                    child: rowStart + i < actions.length
                        ? _buildTile(context, actions[rowStart + i])
                        : const SizedBox.shrink(),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTile(BuildContext context, SuperAppQuickAction item) {
    final dark = isDarkMode(context);
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: item.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: AppColors.card(context),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.stroke(context)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: dark ? .24 : .06),
                        blurRadius: 14,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: item.color.withValues(alpha: dark ? .22 : .14),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(item.icon, color: item.color, size: 23),
                    ),
                  ),
                ),
                if (item.badgeCount != null && item.badgeCount! > 0)
                  Positioned(
                    right: -4,
                    top: -4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.magenta,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppColors.card(context),
                          width: 1.5,
                        ),
                      ),
                      child: Text(
                        '${item.badgeCount}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              context.tr(item.label),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.15,
                fontWeight: FontWeight.w800,
                color: AppColors.ink(context),
                letterSpacing: -0.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SuperAppBottomNav extends StatelessWidget {
  const SuperAppBottomNav({
    required this.currentTab,
    required this.thirdTabLabel,
    required this.thirdTabIcon,
    required this.onSelectTab,
    required this.onCenterAction,
    this.centerTooltip = 'Yeni Görev Ekle',
    super.key,
  });

  final int currentTab;
  final String thirdTabLabel;
  final IconData thirdTabIcon;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onCenterAction;
  final String centerTooltip;

  @override
  Widget build(BuildContext context) {
    final bottomPad = MediaQuery.of(context).padding.bottom;
    final dark = isDarkMode(context);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.card(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: AppColors.stroke(context))),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? .35 : .08),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      padding: EdgeInsets.fromLTRB(8, 8, 8, bottomPad > 0 ? bottomPad : 10),
      child: SizedBox(
        height: 54,
        child: Row(
          children: [
            _navItem(
              context: context,
              icon: Icons.home_rounded,
              label: 'Ana Sayfa',
              selected: currentTab == 0,
              onTap: () => onSelectTab(0),
            ),
            _navItem(
              context: context,
              icon: Icons.groups_rounded,
              label: 'Ekip',
              selected: currentTab == 2,
              onTap: () => onSelectTab(2),
            ),
            Expanded(
              child: Center(
                heightFactor: 1,
                child: Transform.translate(
                  offset: const Offset(0, -14),
                  child: Tooltip(
                    message: centerTooltip,
                    child: GestureDetector(
                      onTap: onCenterAction,
                      child: Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          gradient: AppColors.magentaGradient,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.card(context),
                            width: 3.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.magenta.withValues(alpha: .36),
                              blurRadius: 14,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.add_rounded,
                          color: Colors.white,
                          size: 31,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            _navItem(
              context: context,
              icon: thirdTabIcon,
              label: thirdTabLabel,
              selected: currentTab == 3,
              onTap: () => onSelectTab(3),
            ),
            _navItem(
              context: context,
              icon: Icons.explore_rounded,
              label: 'Gruplar',
              selected: currentTab == 4,
              onTap: () => onSelectTab(4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _navItem({
    required BuildContext context,
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 24,
                color: selected
                    ? AppColors.turquoise
                    : AppColors.inkMuted(context),
              ),
              const SizedBox(height: 3),
              Text(
                context.tr(label),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
                  color: selected
                      ? AppColors.ink(context)
                      : AppColors.inkMuted(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
