import 'dart:async';

import 'package:cashflow/core/theme/cashflow_theme.dart';
import 'package:cashflow/features/receipt_scan/data/receipt_ocr_channel.dart';
import 'package:cashflow/features/receipt_scan/domain/receipt_scan_models.dart';
import 'package:cashflow/features/receipt_scan/presentation/receipt_scan_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final class _FakeReceiptOcrGateway implements ReceiptOcrGateway {
  _FakeReceiptOcrGateway({
    this.cameraResult,
    this.galleryResult,
    this.cameraError,
  });

  final ReceiptOcrResult? cameraResult;
  final ReceiptOcrResult? galleryResult;
  final ReceiptOcrException? cameraError;
  int cameraLaunchCount = 0;

  @override
  Future<ReceiptOcrResult?> captureCamera() async {
    cameraLaunchCount += 1;
    if (cameraError != null) throw cameraError!;
    return cameraResult;
  }

  @override
  Future<ReceiptOcrResult?> pickGallery() async => galleryResult;

  @override
  Future<ReceiptOcrResult?> consumePendingSharedImage() async => null;

  @override
  Stream<ReceiptOcrResult> get sharedResults => const Stream.empty();

  @override
  Stream<String> get sharedErrors => const Stream.empty();

  @override
  void dispose() {}
}

void main() {
  Widget buildHarness({
    required ReceiptOcrGateway gateway,
    Brightness brightness = Brightness.light,
    double textScale = 1.0,
    ReceiptOcrResult? initialOcrResult,
    bool autoLaunchCamera = false,
  }) {
    return ProviderScope(
      overrides: [receiptOcrGatewayProvider.overrideWithValue(gateway)],
      child: MediaQuery(
        data: MediaQueryData(
          size: const Size(390, 844),
          textScaler: TextScaler.linear(textScale),
        ),
        child: MaterialApp(
          theme: CashFlowTheme.light,
          darkTheme: CashFlowTheme.dark,
          themeMode: brightness == Brightness.dark
              ? ThemeMode.dark
              : ThemeMode.light,
          home: ReceiptScanScreen(
            initialOcrResult: initialOcrResult,
            autoLaunchCamera: autoLaunchCamera,
          ),
        ),
      ),
    );
  }

  testWidgets(
    'renders capture choices cleanly in dark mode at 200% text scale without overflow',
    (tester) async {
      await tester.pumpWidget(
        buildHarness(
          gateway: _FakeReceiptOcrGateway(),
          brightness: Brightness.dark,
          textScale: 2.0,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pindai bukti bayar'), findsOneWidget);
      expect(find.text('Ambil foto struk'), findsOneWidget);
      expect(find.text('Pilih dari galeri / screenshot'), findsOneWidget);
      expect(find.text('Diproses langsung di perangkat'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'scans gallery receipt, displays parsed amount and raw text toggle, and allows kind override',
    (tester) async {
      final gateway = _FakeReceiptOcrGateway(
        galleryResult: const ReceiptOcrResult(
          rawText: 'Merchant: Kopi Kenangan\nTotal Bayar Rp35.000',
          lines: ['Merchant: Kopi Kenangan', 'Total Bayar Rp35.000'],
          source: ReceiptScanSource.gallery,
        ),
      );

      await tester.pumpWidget(buildHarness(gateway: gateway));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Pilih dari galeri / screenshot'));
      await tester.pumpAndSettle();

      expect(find.text('Rp35.000'), findsOneWidget);
      expect(find.text('Kopi Kenangan'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Lanjut ke formulir'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Lanjut ke formulir'), findsOneWidget);

      await tester.tap(find.text('Lihat teks hasil pindaian'));
      await tester.pumpAndSettle();
      expect(find.text('Sembunyikan teks hasil pindaian'), findsOneWidget);

      await tester.drag(find.byType(ListView), const Offset(0, 400));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Transfer'));
      await tester.pumpAndSettle();
      expect(find.text('Nominal pokok transfer'), findsOneWidget);
    },
  );

  testWidgets('displays honest Indonesian error when camera launch fails', (
    tester,
  ) async {
    final gateway = _FakeReceiptOcrGateway(
      cameraError: const ReceiptOcrException(
        'NO_CAMERA',
        'Aplikasi kamera tidak ditemukan di perangkat ini.',
      ),
    );

    await tester.pumpWidget(buildHarness(gateway: gateway));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ambil foto struk'));
    await tester.pumpAndSettle();

    expect(
      find.text('Aplikasi kamera tidak ditemukan di perangkat ini.'),
      findsOneWidget,
    );
    expect(find.text('Isi transaksi manual'), findsOneWidget);
  });

  testWidgets(
    'autoLaunchCamera immediately launches live camera scanner and renders parsed result directly',
    (tester) async {
      final gateway = _FakeReceiptOcrGateway(
        cameraResult: const ReceiptOcrResult(
          rawText:
              'GACOAN\nTotal : 28.501\nRounding : -1\nGrand Total : 28.500',
          lines: [
            'GACOAN',
            'Total : 28.501',
            'Rounding : -1',
            'Grand Total : 28.500',
          ],
          source: ReceiptScanSource.camera,
        ),
      );

      await tester.pumpWidget(
        buildHarness(gateway: gateway, autoLaunchCamera: true),
      );
      await tester.pumpAndSettle();

      expect(gateway.cameraLaunchCount, 1);
      expect(find.text('Rp28.500'), findsOneWidget);
      expect(find.text('GACOAN'), findsOneWidget);
    },
  );
}
