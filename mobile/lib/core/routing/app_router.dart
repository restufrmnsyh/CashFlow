import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/bootstrap.dart';
import '../../app/foundation_screens.dart';
import '../../app/navigation_shell.dart';
import '../theme/foundations.dart';
import 'navigation_guard.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final root = GlobalKey<NavigatorState>(debugLabel: 'root');
  String? deferredPath;
  const availablePaths = {
    '/home',
    '/budget',
    '/budget/manage',
    '/activity',
    '/account',
    '/account/about',
  };
  final router = GoRouter(
    navigatorKey: root,
    initialLocation: '/home',
    redirect: (context, state) {
      final bootstrap = ref.read(applicationBootstrapProvider);
      final path = state.uri.path;
      // Remember only implemented, allowlisted paths; never persist URI payloads.
      if (bootstrap.isLoading && availablePaths.contains(path)) {
        deferredPath = path;
      }
      if (bootstrap.asData?.value == BootstrapState.previewReady &&
          path == '/boot') {
        final destination = deferredPath ?? '/home';
        deferredPath = null;
        return destination;
      }
      if (bootstrap.asData?.value == BootstrapState.signedOut) {
        deferredPath = null;
      }
      return navigationRedirect(bootstrap, path);
    },
    errorBuilder: (context, state) => const UnavailableRouteScreen(),
    routes: [
      GoRoute(
        path: '/boot',
        builder: (context, state) => const BootstrapScreen(),
      ),
      GoRoute(
        path: '/auth/welcome',
        builder: (context, state) => const AccessPlaceholderScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) =>
            const AccessPlaceholderScreen(onboarding: true),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) =>
            CashFlowNavigationShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(
            navigatorKey: GlobalKey<NavigatorState>(debugLabel: 'home'),
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) => const BranchPlaceholderScreen(
                  title: 'Beranda',
                  path: '/home',
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: GlobalKey<NavigatorState>(debugLabel: 'budget'),
            routes: [
              GoRoute(
                path: '/budget',
                builder: (context, state) => const BranchPlaceholderScreen(
                  title: 'Anggaran',
                  path: '/budget',
                ),
                routes: [
                  GoRoute(
                    path: 'manage',
                    pageBuilder: (context, state) => cashFlowPage(
                      context,
                      state,
                      const DetailPlaceholderScreen(title: 'Kelola anggaran'),
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: GlobalKey<NavigatorState>(debugLabel: 'activity'),
            routes: [
              GoRoute(
                path: '/activity',
                builder: (context, state) => const BranchPlaceholderScreen(
                  title: 'Aktivitas',
                  path: '/activity',
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: GlobalKey<NavigatorState>(debugLabel: 'account'),
            routes: [
              GoRoute(
                path: '/account',
                builder: (context, state) => const BranchPlaceholderScreen(
                  title: 'Akun',
                  path: '/account',
                ),
                routes: [
                  GoRoute(
                    path: 'about',
                    pageBuilder: (context, state) => cashFlowPage(
                      context,
                      state,
                      const DetailPlaceholderScreen(title: 'Tentang CashFlow'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
  ref.listen(
    applicationBootstrapProvider,
    (previous, next) => router.refresh(),
  );
  ref.onDispose(router.dispose);
  return router;
});

CustomTransitionPage<void> cashFlowPage(
  BuildContext context,
  GoRouterState state,
  Widget child,
) => CustomTransitionPage<void>(
  key: state.pageKey,
  child: child,
  transitionDuration: CashFlowMotion.resolve(context, CashFlowMotion.forward),
  reverseTransitionDuration: CashFlowMotion.resolve(
    context,
    CashFlowMotion.back,
  ),
  transitionsBuilder: (context, animation, secondaryAnimation, child) =>
      CashFlowMotion.reduced(context)
      ? child
      : SlideTransition(
          position: Tween(
            begin: const Offset(1, 0),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOut)),
          child: child,
        ),
);
