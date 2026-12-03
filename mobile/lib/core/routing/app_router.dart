import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/bootstrap.dart';
import '../../app/foundation_screens.dart';
import '../../app/navigation_shell.dart';
import '../../app/preview/development_destination.dart';
import '../../app/preview/financial_fixture.dart';
import '../../features/dashboard/presentation/home_screen.dart';
import '../../features/budgets/presentation/budget_screen.dart';
import '../../features/activity/presentation/activity_screen.dart';
import '../../features/settings/presentation/account_screen.dart';
import '../../features/transactions/presentation/draft_preview_screen.dart';
import '../../shared/widgets/quick_add.dart';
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
    '/wallets',
    '/categories',
    '/safe-to-spend',
    '/account/profile',
    '/account/security',
    '/account/sync',
    '/transactions/new',
    '/transfers/new',
  };
  final router = GoRouter(
    navigatorKey: root,
    initialLocation: '/home',
    redirect: (context, state) {
      final bootstrap = ref.read(applicationBootstrapProvider);
      final path = state.uri.path;
      // Remember only implemented, allowlisted paths; never persist URI payloads.
      if (bootstrap.isLoading && availablePaths.contains(path)) {
        deferredPath = path == '/transactions/new'
            ? '$path?kind=${state.uri.queryParameters['kind'] == 'income' ? 'income' : 'expense'}'
            : path;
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
      GoRoute(
        path: '/transactions/new',
        pageBuilder: (context, state) => cashFlowPage(
          context,
          state,
          const [
                'expense',
                'income',
              ].contains(state.uri.queryParameters['kind'])
              ? DraftPreviewScreen(
                  action: state.uri.queryParameters['kind'] == 'income'
                      ? QuickAddAction.income
                      : QuickAddAction.expense,
                  origin: state.extra is QuickAddOrigin
                      ? state.extra as QuickAddOrigin
                      : null,
                )
              : const UnavailableRouteScreen(),
        ),
      ),
      GoRoute(
        path: '/transfers/new',
        pageBuilder: (context, state) => cashFlowPage(
          context,
          state,
          DraftPreviewScreen(
            action: QuickAddAction.transfer,
            origin: state.extra is QuickAddOrigin
                ? state.extra as QuickAddOrigin
                : null,
          ),
        ),
      ),
      for (final item in const {
        '/wallets': 'Dompet saya',
        '/categories': 'Kategori',
        '/safe-to-spend': 'Aman dibelanjakan',
        '/account/profile': 'Edit profil',
        '/account/security': 'Keamanan dan privasi',
        '/account/sync': 'Pusat sinkronisasi',
      }.entries)
        GoRoute(
          path: item.key,
          pageBuilder: (context, state) => cashFlowPage(
            context,
            state,
            DevelopmentDestination(title: item.value),
          ),
        ),
      GoRoute(
        path: '/wallets/:id',
        pageBuilder: (context, state) {
          final data = ref.read(financialFixtureProvider);
          final known =
              data?.wallets.any(
                (wallet) => wallet.id == state.pathParameters['id'],
              ) ??
              false;
          return cashFlowPage(
            context,
            state,
            known
                ? DevelopmentDestination(
                    title:
                        'Dompet ${data!.walletName(state.pathParameters['id']!)}',
                  )
                : const UnavailableRouteScreen(),
          );
        },
      ),
      for (final kind in ['transactions', 'transfers'])
        GoRoute(
          path: '/$kind/:id',
          pageBuilder: (context, state) {
            final entries =
                ref.read(financialFixtureProvider)?.visibleEntries ?? [];
            final known = entries.any(
              (entry) =>
                  entry.id == state.pathParameters['id'] &&
                  (entry.kind == EntryKind.transfer) == (kind == 'transfers'),
            );
            return cashFlowPage(
              context,
              state,
              known
                  ? DevelopmentDestination(
                      title: kind == 'transfers'
                          ? 'Detail transfer'
                          : 'Detail transaksi',
                    )
                  : const UnavailableRouteScreen(),
            );
          },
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
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: GlobalKey<NavigatorState>(debugLabel: 'budget'),
            routes: [
              GoRoute(
                path: '/budget',
                builder: (context, state) => const BudgetScreen(),
                routes: [
                  GoRoute(
                    path: 'manage',
                    pageBuilder: (context, state) => cashFlowPage(
                      context,
                      state,
                      const DevelopmentDestination(title: 'Kelola anggaran'),
                    ),
                  ),
                  GoRoute(
                    path: ':id',
                    pageBuilder: (context, state) => cashFlowPage(
                      context,
                      state,
                      const [
                            'food',
                            'shopping',
                            'transport',
                          ].contains(state.pathParameters['id'])
                          ? const DevelopmentDestination(
                              title: 'Detail anggaran',
                            )
                          : const UnavailableRouteScreen(),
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
                builder: (context, state) => const ActivityScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: GlobalKey<NavigatorState>(debugLabel: 'account'),
            routes: [
              GoRoute(
                path: '/account',
                builder: (context, state) => const AccountScreen(),
                routes: [
                  GoRoute(
                    path: 'about',
                    pageBuilder: (context, state) => cashFlowPage(
                      context,
                      state,
                      const DevelopmentDestination(
                        title: 'Tentang CashFlow',
                        previewControls: true,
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
