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

    test('parses Mie Gacoan two-column thermal slip with parking footer choosing Grand Total 28.500 over Rp. 3.000', () {
      const slip = '''
ME
GACOAN
CILACAP - PARMAN
Jl. S. Parman No.31 Cilacap Sidanegara
IG: @mie.gacoan
: 30-12-2026 20:17
: RESTU
: 02.TAKE AWAY
: BAYU
MIE GACOAN 10.910
1 LEVEL 2 0
1 UDANG RAMBUTAN 10.000
1 TEA 5.000
1 ICED 0
---------------------------
3 items
Subtotal : 25.910
PB1 : 2.591
Total : 28.501
Rounding : -1
Grand Total : 28.500
CASH - QR-APP1087CFNOOOBC : 50.000
Change : 21.500
---------------------------
Terima Kasih atas Kunjungan Anda.
Selamat Datang Kembali.
Kritik dan Keluhan, Hubungi:
WA: 0896-3934-5020
Survey Kepuasan Pelanggan,
Silahkan Scan QR-Code di Bawah:
Tarif Parkir
Mobil : Rp. 3.000 Motor : Rp. 2.000
Ojol Free Parking
''';
      final parsed = parser.parse(
        ocr: ocr(slip),
        todayJakarta: JakartaDate(2026, 12, 31),
      );

      expect(parsed.kind, ReceiptDetectedKind.expense);
      expect(parsed.amount, 28500);
      expect(parsed.occurredOn, JakartaDate(2026, 12, 30));
      expect(parsed.hour, 20);
      expect(parsed.minute, 17);
      expect(parsed.merchantOrTitle, 'GACOAN');
      expect(parsed.confidence, ReceiptConfidence.high);
    });

    test('recovers Grand Total 28.500 even when OCR splits summary labels and amounts into separate column blocks', () {
      const columnSplitSlip = '''
ME
GACOAN
CILACAP - PARMAN
: 30-12-2026 20:17
MIE GACOAN
UDANG RAMBUTAN
TEA
10.910
10.000
5.000
Subtotal :
PB1 :
Total :
Rounding :
Grand Total :
CASH - QR-APP1087CFNOOOBC :
Change :
25.910
2.591
28.501
-1
28.500
50.000
21.500
Tarif Parkir
Mobil : Rp. 3.000 Motor : Rp. 2.000
Ojol Free Parking
''';
      final parsed = parser.parse(
        ocr: ocr(columnSplitSlip),
        todayJakarta: JakartaDate(2026, 12, 31),
      );

      expect(parsed.kind, ReceiptDetectedKind.expense);
      expect(parsed.amount, 28500);
      expect(parsed.occurredOn, JakartaDate(2026, 12, 30));
    });

    test('prefers Total over Subtotal when Grand Total is absent and keeps real parking receipts working', () {
      const noGrandTotal = '''
WARUNG SEDERHANA
30/12/2026 12:10
Subtotal : 25.910
PB1 : 2.591
Total : 28.501
''';
      final parsedFood = parser.parse(
        ocr: ocr(noGrandTotal),
        todayJakarta: JakartaDate(2026, 12, 31),
      );
      expect(parsedFood.amount, 28501);

      const parkingTicket = '''
SECURE PARKING
MALL CILACAP
30/12/2026 15:00
TOTAL Rp 5.000
''';
      final parsedParking = parser.parse(
        ocr: ocr(parkingTicket),
        todayJakarta: JakartaDate(2026, 12, 31),
      );
      expect(parsedParking.amount, 5000);
    });

    test('reconciles Total + Rounding to Grand Total 28.500 even when tall condensed Grand Total digits are OCR-garbled', () {
      const letterOInGrandTotal = '''
ME
GACOAN
30-12-2026 20:17
Subtotal : 25.910
PB1 : 2.591
Total : 28.501
Rounding : -1
Grand Total : 28.50O
CASH : 50.000
Change : 21.500
''';
      final parsedLetterO = parser.parse(
        ocr: ocr(letterOInGrandTotal),
        todayJakarta: JakartaDate(2026, 12, 31),
      );
      expect(parsedLetterO.amount, 28500);

      const garbledGrandTotal = '''
ME
GACOAN
30-12-2026 20:17
Subtotal : 25.910
PB1 : 2.591
Total : 28.501
Rounding : -1
Grand Total : 28.5##
CASH : 50.000
Change : 21.500
''';
      final parsedGarbled = parser.parse(
        ocr: ocr(garbledGrandTotal),
        todayJakarta: JakartaDate(2026, 12, 31),
      );
      expect(parsedGarbled.amount, 28500);
    });
  });
}
