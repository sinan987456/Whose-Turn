import 'package:flutter/material.dart';

import '../state/app_controller.dart';

@immutable
class AppRoute {
  const AppRoute._({
    required this.location,
    required this.isAuth,
    required this.tab,
  });

  const AppRoute.auth()
    : this._(location: '/auth', isAuth: true, tab: AppTab.tasks);

  AppRoute.tab(AppTab tab, {bool isGroupMode = false})
    : this._(
        location: tab == AppTab.profileOrFairness && isGroupMode
            ? '/fairness'
            : tab.routePath,
        isAuth: false,
        tab: tab,
      );

  final String location;
  final bool isAuth;
  final AppTab tab;

  @override
  bool operator ==(Object other) =>
      other is AppRoute &&
      other.location == location &&
      other.isAuth == isAuth &&
      other.tab == tab;

  @override
  int get hashCode => Object.hash(location, isAuth, tab);
}

class AppRouteParser extends RouteInformationParser<AppRoute> {
  @override
  Future<AppRoute> parseRouteInformation(
    RouteInformation routeInformation,
  ) async {
    final path = routeInformation.uri.path;
    if (path == '/auth') {
      return const AppRoute.auth();
    }
    return AppRoute.tab(AppTab.fromPath(path));
  }

  @override
  RouteInformation restoreRouteInformation(AppRoute configuration) {
    return RouteInformation(uri: Uri.parse(configuration.location));
  }
}

class AppRouterDelegate extends RouterDelegate<AppRoute>
    with ChangeNotifier, PopNavigatorRouterDelegateMixin<AppRoute> {
  AppRouterDelegate({
    required this.controller,
    required this.loadingBuilder,
    required this.errorBuilder,
    required this.authBuilder,
    required this.homeBuilder,
  }) {
    controller.addListener(notifyListeners);
  }

  final AppController controller;
  final WidgetBuilder loadingBuilder;
  final Widget Function(BuildContext context, Object error) errorBuilder;
  final WidgetBuilder authBuilder;
  final WidgetBuilder homeBuilder;

  @override
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  @override
  AppRoute get currentConfiguration {
    if (!controller.isSignedIn) {
      return const AppRoute.auth();
    }
    return AppRoute.tab(
      controller.currentTab,
      isGroupMode: controller.isGroupMode,
    );
  }

  @override
  Future<void> setNewRoutePath(AppRoute configuration) async {
    if (!controller.isSignedIn) return;
    if (!configuration.isAuth) {
      controller.setTab(configuration.tab);
    }
  }

  @override
  Future<bool> popRoute() async {
    if (controller.searchQuery.isNotEmpty) {
      controller.setSearchQuery('');
      return true;
    }
    if (controller.isSignedIn && controller.currentTab != AppTab.tasks) {
      controller.setTab(AppTab.tasks);
      return true;
    }
    return super.popRoute();
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Page<dynamic>>[];

    if (!controller.authReady) {
      pages.add(
        MaterialPage<void>(
          key: const ValueKey('loading-page'),
          child: Builder(builder: loadingBuilder),
        ),
      );
    } else if (controller.authError != null) {
      pages.add(
        MaterialPage<void>(
          key: const ValueKey('auth-error-page'),
          child: Builder(
            builder: (ctx) => errorBuilder(ctx, controller.authError!),
          ),
        ),
      );
    } else if (!controller.isSignedIn) {
      pages.add(
        MaterialPage<void>(
          key: const ValueKey('auth-page'),
          child: Builder(builder: authBuilder),
        ),
      );
    } else {
      pages.add(
        MaterialPage<void>(
          key: ValueKey('home-${controller.user!.uid}'),
          child: Builder(builder: homeBuilder),
        ),
      );
    }

    return Navigator(
      key: navigatorKey,
      pages: pages,
      onDidRemovePage: (page) {
        notifyListeners();
      },
    );
  }

  @override
  void dispose() {
    controller.removeListener(notifyListeners);
    super.dispose();
  }
}
