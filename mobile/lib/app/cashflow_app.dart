import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'bootstrap.dart';
import '../core/database/database_providers.dart';
import '../core/routing/app_router.dart';
import '../core/theme/cashflow_colors.dart';
import '../core/theme/cashflow_theme.dart';
import '../features/auth/application/auth_controllers.dart';
import '../features/auth/domain/auth_models.dart';
import '../features/receipt_scan/application/receipt_scan_controller.dart';
import '../features/receipt_scan/data/receipt_ocr_channel.dart';
import '../features/receipt_scan/domain/receipt_scan_models.dart';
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
  StreamSubscription<ReceiptOcrResult>? _sharedReceiptSub;
  StreamSubscription<String>? _sharedReceiptErrSub;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onResume: _handleAppResumed,
      onPause: _handleAppPaused,
      onHide: _handleAppPaused,
    );
    _attachSharedReceiptListener();
  }

  void _attachSharedReceiptListener() {
    final gateway = ref.read(receiptOcrGatewayProvider);
    _sharedReceiptSub = gateway.sharedResults.listen(_onSharedReceiptReceived);
    _sharedReceiptErrSub = gateway.sharedErrors.listen((message) {
      if (!mounted) return;
      final gate = ref.read(appGateStateProvider).asData?.value;
      if (gate == BootstrapState.previewReady) {
        final navContext = ref
            .read(appRouterProvider)
            .routerDelegate
            .navigatorKey
            .currentContext;
        if (navContext != null && navContext.mounted) {
          showCashFlowFeedback(navContext, message);
        }
      }
    });
    unawaited(_consumeColdStartSharedReceipt(gateway));
  }

  Future<void> _consumeColdStartSharedReceipt(ReceiptOcrGateway gateway) async {
    try {
      final result = await gateway.consumePendingSharedImage();
      if (result != null && mounted) {
        _onSharedReceiptReceived(result);
      }
    } catch (_) {
      // Non-Android / widget-test hosts safely ignore missing channel plugin.
    }
  }

  void _onSharedReceiptReceived(ReceiptOcrResult result) {
    if (!mounted) return;
    ref.read(pendingSharedReceiptProvider.notifier).setPending(result);
    _tryOpenPendingSharedReceipt();
  }

  void _tryOpenPendingSharedReceipt() {
    if (!mounted) return;
    final gate = ref.read(appGateStateProvider).asData?.value;
    if (gate != BootstrapState.previewReady) return;
    final pending = ref
        .read(pendingSharedReceiptProvider.notifier)
        .takePending();
    if (pending == null) return;
    ref.read(appRouterProvider).push('/receipt-scan', extra: pending);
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
    _sharedReceiptSub?.cancel();
    _sharedReceiptErrSub?.cancel();
    _lifecycleListener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final owner = ref.watch(activeOwnerIdentityProvider);
    ref.listen<AsyncValue<BootstrapState>>(appGateStateProvider, (_, next) {
      if (next.asData?.value == BootstrapState.previewReady) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _tryOpenPendingSharedReceipt();
        });
      }
    });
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
