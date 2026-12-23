import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/database/database_providers.dart';
import '../core/routing/app_router.dart';
import '../core/theme/cashflow_colors.dart';
import '../core/theme/cashflow_theme.dart';
import '../features/auth/application/auth_controllers.dart';
import '../features/auth/domain/auth_models.dart';
import '../features/safe_to_spend/application/safe_to_spend_controllers.dart';
import '../features/settings/application/appearance.dart';
import '../features/synchronization/application/sync_auto_coordinator.dart';
import '../shared/widgets/feedback.dart';

class CashFlowApp extends ConsumerStatefulWidget {
  const CashFlowApp({super.key});

  @override
  ConsumerState<CashFlowApp> createState() => _CashFlowAppState();
}

class _CashFlowAppState extends ConsumerState<CashFlowApp> {
  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onResume: _handleAppResumed,
      onPause: _handleAppPaused,
      onHide: _handleAppPaused,
    );
  }

  void _handleAppResumed() {
    if (!mounted) return;
    ref.read(jakartaTodayProvider.notifier).refresh();
    final auth = ref.read(authControllerProvider);
    if (!auth.isDebugPreview &&
        auth.status == AuthStatus.offlineReturningOwner) {
      ref.read(authControllerProvider.notifier).refreshSession();
    }
    ref.read(syncAutoCoordinatorProvider.notifier).onAppResumed();
  }

  void _handleAppPaused() {
    if (!mounted) return;
    ref.read(syncAutoCoordinatorProvider.notifier).onAppPaused();
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final owner = ref.watch(activeOwnerIdentityProvider);
    // Keep foreground M6D auto-sync coordinator mounted with zero rebuild
    // churn on timer/progress ticks.
    ref.watch(syncAutoCoordinatorProvider.select((s) => s.enabled));
    return MaterialApp.router(
      title: 'CashFlow',
      debugShowCheckedModeBanner: false,
      locale: const Locale('id', 'ID'),
      supportedLocales: const [Locale('id', 'ID')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: CashFlowTheme.light,
      darkTheme: CashFlowTheme.dark,
      themeMode: ref.watch(themeModeProvider),
      themeAnimationDuration: Duration.zero,
      routerConfig: ref.watch(appRouterProvider),
      builder: (context, child) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
            systemStatusBarContrastEnforced: false,
            systemNavigationBarColor: CashFlowColors.of(context).surface,
            systemNavigationBarIconBrightness: dark
                ? Brightness.light
                : Brightness.dark,
          ),
          child: CashFlowFeedbackHost(owner: owner, child: child!),
        );
      },
    );
  }
}
