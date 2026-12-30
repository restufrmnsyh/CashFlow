import 'package:cashflow/core/utils/jakarta_date.dart';
import 'package:cashflow/features/receipt_scan/domain/indonesian_receipt_parser.dart';
import 'package:cashflow/features/receipt_scan/domain/receipt_scan_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const parser = IndonesianReceiptParser();
  final today = JakartaDate(2026, 12, 29);

  ReceiptOcrResult ocr(
    String text, {
    ReceiptScanSource source = ReceiptScanSource.gallery,
  }) => ReceiptOcrResult(
    rawText: text,
    lines: text
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList(),
    source: source,
  );

  group('IndonesianReceiptParser', () {
    test('parses Indomaret thermal receipt choosing Grand Total over Tunai/Kembali', () {
      const slip = '''
INDOMARET SUDIRMAN
Jl. Jend Sudirman No 12
28/12/2026 19:42 WIB
TELP 081234567890
AIR MINERAL 600ML 4.500
ROTI COKLAT 12.000
SUBTOTAL 16.500
DISKON 1.500
GRAND TOTAL Rp 15.000
TUNAI Rp 50.000
KEMBALI Rp 35.000
''';
      final parsed = parser.parse(ocr: ocr(slip), todayJakarta: today);

      expect(parsed.kind, ReceiptDetectedKind.expense);
      expect(parsed.amount, 15000);
      expect(parsed.occurredOn, JakartaDate(2026, 12, 28));
      expect(parsed.hour, 19);
      expect(parsed.minute, 42);
      expect(parsed.merchantOrTitle, 'INDOMARET SUDIRMAN');
      expect(parsed.confidence, ReceiptConfidence.high);
    });

    test('parses two-line GoPay QRIS payment screenshot cleanly', () {
      const slip = '''
Pembayaran Berhasil
QRIS
Merchant
Kopi Kenangan Grand Indonesia
29 Des 2026 14:20 WIB
Metode Pembayaran
GoPay
Total Pembayaran
Rp38.000
No. Ref 9912345678901234
''';
      final parsed = parser.parse(
        ocr: ocr(slip, source: ReceiptScanSource.sharedImage),
        todayJakarta: today,
      );

      expect(parsed.kind, ReceiptDetectedKind.expense);
      expect(parsed.amount, 38000);
      expect(parsed.occurredOn, JakartaDate(2026, 12, 29));
      expect(parsed.hour, 14);
      expect(parsed.minute, 20);
      expect(parsed.merchantOrTitle, 'Kopi Kenangan Grand Indonesia');
      expect(parsed.detectedPaymentMethod, 'GoPay');
      expect(parsed.confidence, ReceiptConfidence.high);
    });

    test('parses BI-FAST transfer slip separating principal and admin fee without double counting', () {
      const slip = '''
Transfer Berhasil
BI-FAST
Sumber Dana: Bank Jago
Penerima: DANA Restu
29 Desember 2026 10:15 WIB
Nominal Transfer
Rp 500.000,00
Biaya Admin
Rp 2.500
Total Transaksi
Rp 502.500
''';
      final parsed = parser.parse(ocr: ocr(slip), todayJakarta: today);

      expect(parsed.kind, ReceiptDetectedKind.transfer);
      expect(parsed.amount, 500000);
      expect(parsed.fee, 2500);
      expect(parsed.occurredOn, JakartaDate(2026, 12, 29));
      expect(parsed.merchantOrTitle, 'DANA Restu');
      expect(parsed.detectedPaymentMethod, 'Jago');
    });

    test('subtracts admin fee when transfer slip only exposes Total and Biaya Admin', () {
      const slip = '''
Transfer Berhasil
m-Transfer BCA
Penerima: OVO Pribadi
Biaya Admin Rp 6.500
Total Bayar Rp 206.500
''';
      final parsed = parser.parse(ocr: ocr(slip), todayJakarta: today);

      expect(parsed.kind, ReceiptDetectedKind.transfer);
      expect(parsed.amount, 200000);
      expect(parsed.fee, 6500);
      expect(parsed.detectedPaymentMethod, 'BCA');
    });

    test('detects income receipt for salary or refund', () {
      const slip = '''
Dana Masuk
Gaji Bulanan PT Maju Jaya
25 Des 2026 08:00 WIB
Nominal
Rp8.500.000
''';
      final parsed = parser.parse(ocr: ocr(slip), todayJakarta: today);

      expect(parsed.kind, ReceiptDetectedKind.income);
      expect(parsed.amount, 8500000);
      expect(parsed.occurredOn, JakartaDate(2026, 12, 25));
    });

    test('rejects future dates and phone/reference numbers as amounts', () {
      const slip = '''
Toko Contoh
31/12/2026
Telp 081299887766
No. Ref 999888777666
''';
      final parsed = parser.parse(ocr: ocr(slip), todayJakarta: today);

      expect(parsed.occurredOn, isNull);
      expect(parsed.amount, isNull);
      expect(parsed.confidence, ReceiptConfidence.low);
      expect(parsed.warnings, isNotEmpty);
    });
  });
}
