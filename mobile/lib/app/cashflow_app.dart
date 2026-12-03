import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/routing/app_router.dart';
import '../core/theme/cashflow_theme.dart';
import '../features/settings/application/appearance.dart';

class CashFlowApp extends ConsumerWidget {
  const CashFlowApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
    );
  }
}
