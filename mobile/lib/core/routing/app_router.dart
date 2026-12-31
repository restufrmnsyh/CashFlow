import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/bootstrap.dart';
import '../../app/foundation_screens.dart';
import '../../app/navigation_shell.dart';
import '../../features/auth/presentation/forgot_password_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/register_screen.dart';
import '../../features/auth/presentation/reset_password_screen.dart';
import '../../features/auth/presentation/splash_boot_screen.dart';
import '../../features/auth/presentation/verify_email_screen.dart';
import '../../features/auth/presentation/welcome_screen.dart';
import '../../features/dashboard/presentation/home_screen.dart';
import '../../features/budgets/application/budget_controllers.dart';
import '../../features/budgets/presentation/budget_detail_screen.dart';
import '../../features/budgets/presentation/budget_form_screen.dart';
import '../../features/budgets/presentation/budget_manage_screen.dart';
import '../../features/budgets/presentation/budget_screen.dart';
import '../../features/activity/presentation/activity_screen.dart';
import '../../features/categories/presentation/category_form_screen.dart';
import '../../features/categories/presentation/category_list_screen.dart';
import '../../features/onboarding/presentation/onboarding_complete_screen.dart';
import '../../features/onboarding/presentation/onboarding_profile_screen.dart';
import '../../features/onboarding/presentation/onboarding_wallet_screen.dart';
import '../../features/onboarding/presentation/onboarding_welcome_screen.dart';
import '../../features/receipt_scan/domain/receipt_scan_models.dart';
import '../../features/receipt_scan/presentation/receipt_scan_screen.dart';
import '../../features/safe_to_spend/presentation/safe_to_spend_detail_screen.dart';
import '../../features/safe_to_spend/presentation/safe_to_spend_form_screen.dart';
import '../../features/settings/presentation/about_screen.dart';
import '../../features/settings/presentation/account_screen.dart';
import '../../features/settings/presentation/account_security_screen.dart';
import '../../features/settings/presentation/change_password_screen.dart';
import '../../features/settings/presentation/edit_profile_screen.dart';
import '../../features/synchronization/presentation/sync_center_screen.dart';
import '../../features/synchronization/presentation/sync_conflict_screen.dart';
import '../../features/transactions/presentation/transaction_detail_screen.dart';
import '../../features/transactions/presentation/transaction_form_screen.dart';
import '../../features/transfers/application/transfer_controllers.dart';
import '../../features/transfers/presentation/transfer_detail_screen.dart';
import '../../features/transfers/presentation/transfer_form_screen.dart';
import '../../features/transfers/presentation/transfer_review_screen.dart';
import '../../features/wallets/presentation/wallet_detail_screen.dart';
import '../../features/wallets/presentation/wallet_form_screen.dart';
import '../../features/wallets/presentation/wallet_list_screen.dart';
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
    '/budget/new',
    '/activity',
    '/account',
    '/account/about',
    '/wallets',
    '/wallets/new',
    '/categories',
    '/categories/new',
    '/safe-to-spend',
    '/safe-to-spend/edit',
    '/account/profile',
    '/account/security',
    '/account/security/password',
    '/account/sync',
    '/receipt-scan',
    '/transactions/new',
    '/transfers/new',
  };
  final router = GoRouter(
    navigatorKey: root,
    initialLocation: '/home',
    redirect: (context, state) {
      final bootstrap = ref.read(appGateStateProvider);
      final path = state.uri.path;
      // Remember only implemented, allowlisted paths; never persist URI payloads.
      if (bootstrap.isLoading && availablePaths.contains(path)) {
        if (path == '/transactions/new' ||
            path == '/categories' ||
            path == '/categories/new') {
          final kind = state.uri.queryParameters['kind'] == 'income'
              ? 'income'
              : 'expense';
          deferredPath = '$path?kind=$kind';
        } else if (path == '/budget' || path == '/budget/new') {
          final parsedMonth = tryParseMonthQuery(
            state.uri.queryParameters['month'],
          );
          deferredPath = parsedMonth != null
              ? '$path?month=${parsedMonth.toYearMonth()}'
              : path;
        } else {
          deferredPath = path;
        }
      }
      final resolved = bootstrap.asData?.value;
      if (resolved == BootstrapState.previewReady && path == '/boot') {
        final destination = deferredPath ?? '/home';
        deferredPath = null;
        return destination;
      }
      if (resolved != null &&
          resolved != BootstrapState.previewReady &&
          resolved != BootstrapState.ownerStoreLoading) {
        // Never replay one owner's deferred route after sign-out, revocation,
        // email verification, password recovery, or onboarding block.
        deferredPath = null;
      }
      return navigationRedirect(bootstrap, path);
    },
    errorBuilder: (context, state) => const UnavailableRouteScreen(),
    routes: [
      GoRoute(
        path: '/boot',
        builder: (context, state) => const SplashBootScreen(),
      ),
      GoRoute(
        path: '/auth/welcome',
        builder: (context, state) => const WelcomeScreen(),
      ),
      GoRoute(
        path: '/auth/login',
        pageBuilder: (context, state) =>
            cashFlowPage(context, state, const LoginScreen()),
      ),
      GoRoute(
        path: '/auth/register',
        pageBuilder: (context, state) =>
            cashFlowPage(context, state, const RegisterScreen()),
      ),
      GoRoute(
        path: '/auth/verify',
        pageBuilder: (context, state) =>
            cashFlowPage(context, state, const VerifyEmailScreen()),
      ),
      GoRoute(
        path: '/auth/forgot',
        pageBuilder: (context, state) =>
            cashFlowPage(context, state, const ForgotPasswordScreen()),
      ),
      GoRoute(
        path: '/auth/reset',
        pageBuilder: (context, state) =>
            cashFlowPage(context, state, const ResetPasswordScreen()),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingEntryScreen(),
      ),
      GoRoute(
        path: '/onboarding/profile',
        pageBuilder: (context, state) =>
            cashFlowPage(context, state, const OnboardingProfileScreen()),
      ),
      GoRoute(
        path: '/onboarding/wallet',
        pageBuilder: (context, state) =>
            cashFlowPage(context, state, const OnboardingWalletScreen()),
      ),
      GoRoute(
        path: '/onboarding/complete',
        builder: (context, state) => const OnboardingCompleteScreen(),
      ),
      GoRoute(
        path: '/receipt-scan',
        pageBuilder: (context, state) => cashFlowPage(
          context,
          state,
          ReceiptScanScreen(
            origin: state.extra is QuickAddOrigin
                ? state.extra as QuickAddOrigin
                : null,
            initialOcrResult: state.extra is ReceiptOcrResult
                ? state.extra as ReceiptOcrResult
                : null,
            autoLaunchCamera: state.extra is! ReceiptOcrResult,
          ),
        ),
      ),
      GoRoute(
        path: '/transactions/new',
        pageBuilder: (context, state) {
          final prefill = state.extra is TransactionPrefillDraft
              ? state.extra as TransactionPrefillDraft
              : null;
          final origin = state.extra is QuickAddOrigin
              ? state.extra as QuickAddOrigin
              : prefill?.origin;
          return cashFlowPage(
            context,
            state,
            const [
                  'expense',
                  'income',
                ].contains(state.uri.queryParameters['kind'])
                ? TransactionFormScreen(
                    initialKind: state.uri.queryParameters['kind'],
                    origin: origin,
                    prefill: prefill,
                  )
                : const UnavailableRouteScreen(),
          );
        },
      ),
      GoRoute(
        path: '/transactions/:id/edit',
        pageBuilder: (context, state) => cashFlowPage(
          context,
          state,
          TransactionFormScreen(transactionId: state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/transactions/:id',
        pageBuilder: (context, state) => cashFlowPage(
          context,
          state,
          TransactionDetailScreen(transactionId: state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/transfers/new',
        pageBuilder: (context, state) {
          final prefill = state.extra is TransferPrefillDraft
              ? state.extra as TransferPrefillDraft
              : null;
          final origin = state.extra is QuickAddOrigin
              ? state.extra as QuickAddOrigin
              : prefill?.origin;
          return cashFlowPage(
            context,
            state,
            TransferFormScreen(origin: origin, prefill: prefill),
          );
        },
      ),
      GoRoute(
        path: '/transfers/review',
        pageBuilder: (context, state) => cashFlowPage(
          context,
          state,
          TransferReviewScreen(
            draft: state.extra is TransferDraft
                ? state.extra as TransferDraft
                : null,
          ),
        ),
      ),
      GoRoute(
        path: '/transfers/:id',
        pageBuilder: (context, state) => cashFlowPage(
          context,
          state,
          TransferDetailScreen(
            transferId: state.pathParameters['id']!,
            justSaved: state.extra == true,
          ),
        ),
      ),
      GoRoute(
        path: '/wallets',
        pageBuilder: (context, state) =>
            cashFlowPage(context, state, const WalletListScreen()),
      ),
      GoRoute(
        path: '/wallets/new',
        pageBuilder: (context, state) =>
            cashFlowPage(context, state, const WalletFormScreen()),
      ),
      GoRoute(
        path: '/wallets/:id/edit',
        pageBuilder: (context, state) => cashFlowPage(
          context,
          state,
          WalletFormScreen(walletId: state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/wallets/:id',
        pageBuilder: (context, state) => cashFlowPage(
          context,
          state,
          WalletDetailScreen(walletId: state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/categories',
        pageBuilder: (context, state) => cashFlowPage(
          context,
          state,
          CategoryListScreen(initialKind: state.uri.queryParameters['kind']),
        ),
      ),
      GoRoute(
        path: '/categories/new',
        pageBuilder: (context, state) => cashFlowPage(
          context,
          state,
          CategoryFormScreen(initialKind: state.uri.queryParameters['kind']),
        ),
      ),
      GoRoute(
        path: '/categories/:id/edit',
        pageBuilder: (context, state) => cashFlowPage(
          context,
          state,
          CategoryFormScreen(categoryId: state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/safe-to-spend',
        pageBuilder: (context, state) =>
            cashFlowPage(context, state, const SafeToSpendDetailScreen()),
      ),
      GoRoute(
        path: '/safe-to-spend/edit',
        pageBuilder: (context, state) =>
            cashFlowPage(context, state, const SafeToSpendFormScreen()),
      ),
      GoRoute(
        path: '/account/profile',
        pageBuilder: (context, state) =>
            cashFlowPage(context, state, const EditProfileScreen()),
      ),
      GoRoute(
        path: '/account/security',
        pageBuilder: (context, state) =>
            cashFlowPage(context, state, const AccountSecurityScreen()),
      ),
      GoRoute(
        path: '/account/security/password',
        pageBuilder: (context, state) =>
            cashFlowPage(context, state, const ChangePasswordScreen()),
      ),
      GoRoute(
        path: '/account/sync',
        pageBuilder: (context, state) =>
            cashFlowPage(context, state, const SyncCenterScreen()),
      ),
      GoRoute(
        path: '/account/sync/conflicts/:id',
        pageBuilder: (context, state) => cashFlowPage(
          context,
          state,
          SyncConflictScreen(conflictId: state.pathParameters['id']!),
        ),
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
                builder: (context, state) => BudgetScreen(
                  initialMonthParam: state.uri.queryParameters['month'],
                ),
                routes: [
                  GoRoute(
                    path: 'manage',
                    pageBuilder: (context, state) => cashFlowPage(
                      context,
                      state,
                      const BudgetManageScreen(),
                    ),
                  ),
                  GoRoute(
                    path: 'new',
                    pageBuilder: (context, state) => cashFlowPage(
                      context,
                      state,
                      BudgetFormScreen(
                        initialMonthParam: state.uri.queryParameters['month'],
                      ),
                    ),
                  ),
                  GoRoute(
                    path: ':id/edit',
                    pageBuilder: (context, state) => cashFlowPage(
                      context,
                      state,
                      BudgetFormScreen(budgetId: state.pathParameters['id']!),
                    ),
                  ),
                  GoRoute(
                    path: ':id',
                    pageBuilder: (context, state) => cashFlowPage(
                      context,
                      state,
                      BudgetDetailScreen(budgetId: state.pathParameters['id']!),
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
                    pageBuilder: (context, state) =>
                        cashFlowPage(context, state, const AboutScreen()),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
  ref.listen(appGateStateProvider, (previous, next) => router.refresh());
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
