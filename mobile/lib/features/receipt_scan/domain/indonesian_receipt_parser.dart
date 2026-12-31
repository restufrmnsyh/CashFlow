import '../../../core/constants/cashflow_constants.dart';
import '../../../core/utils/jakarta_date.dart';
import 'receipt_scan_models.dart';

/// Deterministic, integer-only IDR parser for Indonesian receipts, QRIS
/// payment proofs, e-wallet confirmations, and mobile-banking transfer slips.
///
/// Never uses floating-point arithmetic for monetary values and never produces
/// future Jakarta dates.
final class IndonesianReceiptParser {
  const IndonesianReceiptParser();

  static final RegExp _currencyTokenPattern = RegExp(
    r'(?:(?:rp\.?|idr)\s*)?(\d{1,3}(?:[.,]\d{3})+|\d{4,12})(?:([.,])(\d{2}))?(?:-|\b)',
    caseSensitive: false,
  );

  static final RegExp _dateYmdPattern = RegExp(
    r'\b(20\d{2})[-/.](0?[1-9]|1[0-2])[-/.](0?[1-9]|[12]\d|3[01])\b',
  );

  static final RegExp _dateDmyNumericPattern = RegExp(
    r'\b(0?[1-9]|[12]\d|3[01])[-/.](0?[1-9]|1[0-2])[-/.](20\d{2}|\d{2})\b',
  );

  static final RegExp _dateDmyTextPattern = RegExp(
    r'\b(0?[1-9]|[12]\d|3[01])\s+(jan(?:uari|uary)?|feb(?:ruari|ruary)?|mar(?:et|ch)?|apr(?:il)?|mei|may|jun(?:i|e)?|jul(?:i|y)?|agu(?:stus)?|agt|aug(?:ust)?|sep(?:tember|t)?|okt(?:ober)?|oct(?:ober)?|nov(?:ember)?|des(?:ember)?|dec(?:ember)?)\s+(20\d{2}|\d{2})\b',
    caseSensitive: false,
  );

  static final RegExp _timePattern = RegExp(
    r'\b([01]?\d|2[0-3])[:.]([0-5]\d)(?:[:.][0-5]\d)?(?:\s*(?:wib|wita|wit))?\b',
    caseSensitive: false,
  );

  static const Map<String, int> _monthMap = {
    'jan': 1,
    'januari': 1,
    'january': 1,
    'feb': 2,
    'februari': 2,
    'february': 2,
    'mar': 3,
    'maret': 3,
    'march': 3,
    'apr': 4,
    'april': 4,
    'mei': 5,
    'may': 5,
    'jun': 6,
    'juni': 6,
    'june': 6,
    'jul': 7,
    'juli': 7,
    'july': 7,
    'agu': 8,
    'agt': 8,
    'agustus': 8,
    'aug': 8,
    'august': 8,
    'sep': 9,
    'sept': 9,
    'september': 9,
    'okt': 10,
    'oktober': 10,
    'oct': 10,
    'october': 10,
    'nov': 11,
    'november': 11,
    'des': 12,
    'desember': 12,
    'dec': 12,
    'december': 12,
  };

  static const List<String> _paymentBrandOrder = [
    'BCA',
    'Mandiri',
    'BRI',
    'BNI',
    'BSI',
    'Jago',
    'SeaBank',
    'Blu',
    'Jenius',
    'CIMB',
    'Permata',
    'Danamon',
    'GoPay',
    'OVO',
    'DANA',
    'ShopeePay',
    'LinkAja',
    'QRIS',
    'Tunai',
  ];

  static const Map<String, List<String>> _paymentBrandAliases = {
    'BCA': ['bca', 'm-bca', 'mybca', 'flazz', 'bank central asia'],
    'Mandiri': ['mandiri', 'livin'],
    'BRI': ['bri', 'brimo', 'bank rakyat indonesia'],
    'BNI': ['bni', 'wondr', 'bank negara indonesia'],
    'BSI': ['bsi', 'bank syariah indonesia'],
    'Jago': ['jago', 'bank jago'],
    'SeaBank': ['seabank', 'sea bank'],
    'Blu': ['blu by bca', 'blubca'],
    'Jenius': ['jenius', 'btpn'],
    'CIMB': ['cimb', 'octo mobile'],
    'Permata': ['permata'],
    'Danamon': ['danamon'],
    'GoPay': ['gopay', 'go-pay'],
    'OVO': ['ovo'],
    'DANA': ['dana'],
    'ShopeePay': ['shopeepay', 'shopee pay'],
    'LinkAja': ['linkaja', 'link aja'],
    'QRIS': ['qris'],
    'Tunai': ['tunai', 'cash'],
  };

  ReceiptParsedDraft parse({
    required ReceiptOcrResult ocr,
    required JakartaDate todayJakarta,
  }) {
    final normalizedLines = _normalizeLines(ocr);
    final joinedLower = normalizedLines.join('\n').toLowerCase();

    final kind = _detectKind(joinedLower, normalizedLines);
    final fee = _extractFee(normalizedLines);
    final nominalTransfer = kind == ReceiptDetectedKind.transfer
        ? _extractLabeledAmount(normalizedLines, const [
            'nominal transfer',
            'jumlah transfer',
            'nominal kirim',
            'jumlah kirim',
            'nominal top up',
            'nominal',
          ])
        : null;
    final totalAmount = _extractPrimaryAmount(normalizedLines);

    int? resolvedAmount = totalAmount;
    int? resolvedFee = fee;

    if (kind == ReceiptDetectedKind.transfer) {
      if (nominalTransfer != null) {
        resolvedAmount = nominalTransfer;
        if (resolvedFee == null &&
            totalAmount != null &&
            totalAmount > nominalTransfer &&
            (totalAmount - nominalTransfer) <= 100000) {
          resolvedFee = totalAmount - nominalTransfer;
        }
      } else if (totalAmount != null &&
          resolvedFee != null &&
          resolvedFee > 0 &&
          totalAmount > resolvedFee) {
        // Avoid double-counting admin fee inside transfer principal when only
        // Grand Total + Admin Fee were detected.
        resolvedAmount = totalAmount - resolvedFee;
      }
    }

    final parsedDateTime = _extractDateTime(
      normalizedLines,
      todayJakarta: todayJakarta,
    );
    final merchant = _extractMerchantOrTitle(normalizedLines, kind);
    final paymentMethod = _detectPrimaryPaymentMethod(joinedLower);
    final suggestedNote = _buildSuggestedNote(
      merchant: merchant,
      kind: kind,
      paymentMethod: paymentMethod,
    );

    final warnings = <String>[];
    if (resolvedAmount == null) {
      warnings.add(
        'Nominal belum terbaca otomatis. Masukkan nominal secara manual di formulir.',
      );
    }
    if (parsedDateTime.date == null) {
      warnings.add(
        'Tanggal transaksi tidak terbaca jelas; formulir akan memakai tanggal hari ini.',
      );
    }
    if (merchant == null) {
      warnings.add(
        'Nama merchant/penerima belum terdeteksi; tambahkan catatan agar mudah dicari.',
      );
    }

    final confidence = _evaluateConfidence(
      hasAmount: resolvedAmount != null,
      hasMerchant: merchant != null,
      hasDate: parsedDateTime.date != null,
    );

    return ReceiptParsedDraft(
      kind: kind,
      amount: resolvedAmount,
      fee: resolvedFee,
      occurredOn: parsedDateTime.date,
      hour: parsedDateTime.hour,
      minute: parsedDateTime.minute,
      merchantOrTitle: merchant,
      suggestedNote: suggestedNote,
      categoryMatch: null,
      suggestedWalletId: null,
      suggestedWalletName: null,
      suggestedDestinationWalletId: null,
      suggestedDestinationWalletName: null,
      detectedPaymentMethod: paymentMethod,
      confidence: confidence,
      warnings: warnings,
      rawText: ocr.rawText.trim(),
      source: ocr.source,
    );
  }

  /// Parses an integer Rupiah amount from a single text token/line, returning
  /// `null` if invalid or out of CashFlow integer bounds.
  static int? parseIndonesianAmountToken(
    String text, {
    bool allowPlainDigits = false,
  }) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    if (RegExp(
      r'\bgratis\b|\bfree\b',
      caseSensitive: false,
    ).hasMatch(trimmed)) {
      return 0;
    }

    final hasCurrencyPrefix = RegExp(
      r'\b(?:rp\.?|idr)\b',
      caseSensitive: false,
    ).hasMatch(trimmed);

    // Normalize common tall/condensed thermal-printer OCR confusions inside
    // numeric amounts: stray spaces around thousand separators ("28. 500"),
    // colon read for dot before 3 digits ("28:500"), and letter O/o misread
    // for zero inside digit clusters ("28.50O" / "28.5OO").
    var normalized = trimmed
        .replaceAllMapped(
          RegExp(r'(\d)\s*([.,])\s*(\d{3})(?!\d)'),
          (m) => '${m.group(1)}${m.group(2)}${m.group(3)}',
        )
        .replaceAllMapped(
          RegExp(r'(\d{1,3}):(\d{3})(?!\d)'),
          (m) => '${m.group(1)}.${m.group(2)}',
        );
    if (allowPlainDigits ||
        hasCurrencyPrefix ||
        RegExp(r'\d[.,][0-9Oo]{3}(?!\d)').hasMatch(normalized)) {
      normalized = normalized.replaceAllMapped(
        RegExp(r'(?<=\d)[.,][0-9Oo]{3}(?:[.,][0-9Oo]{3})*(?!\w)'),
        (m) => m.group(0)!.replaceAll(RegExp(r'[Oo]'), '0'),
      );
      normalized = normalized.replaceAllMapped(
        RegExp(r'\b[0-9Oo]{1,3}(?:[.,][0-9Oo]{3})+\b'),
        (m) {
          final tok = m.group(0)!;
          return RegExp(r'\d').hasMatch(tok)
              ? tok.replaceAll(RegExp(r'[Oo]'), '0')
              : tok;
        },
      );
    }

    final matches = _currencyTokenPattern.allMatches(normalized).toList();
    if (matches.isEmpty) return null;

    int? best;
    for (final m in matches) {
      final full = m.group(0) ?? '';
      final mainDigits = m.group(1) ?? '';
      final fracSep = m.group(2);
      final fracDigits = m.group(3);
      final tokenHasPrefix = RegExp(
        r'^(?:rp\.?|idr)',
        caseSensitive: false,
      ).hasMatch(full.trim());

      final hasThousandsSep =
          mainDigits.contains('.') || mainDigits.contains(',');

      // Guard against phone numbers, invoice IDs, or years when no currency
      // prefix or thousand separator is present.
      if (!hasThousandsSep && !tokenHasPrefix && !hasCurrencyPrefix) {
        if (!allowPlainDigits) continue;
        if (mainDigits.startsWith('0')) continue;
        if (mainDigits.length == 4 &&
            (mainDigits.startsWith('19') || mainDigits.startsWith('20'))) {
          continue;
        }
      }

      // If decimal separator is present, only accept exact .00 / ,00 or minor
      // Indonesian cent suffix without floating-point math.
      if (fracSep != null && fracDigits != null) {
        // Check if this is actually a 2-digit fractional part vs malformed text.
        if (fracDigits.length != 2) continue;
      }

      final stripped = mainDigits.replaceAll(RegExp(r'[.,]'), '');
      if (stripped.isEmpty || stripped.length > 12) continue;
      if (stripped.startsWith('0') && stripped != '0') continue;

      final value = int.tryParse(stripped);
      if (value == null || value < 0 || value > kMaxIndividualAmount) {
        continue;
      }
      if (best == null || value > best) {
        best = value;
      }
    }
    return best;
  }

  static final RegExp _dividerOnlyPattern = RegExp(r'^[\-=_*•.,:\s]{3,}$');

  static final RegExp _standaloneNumericLinePattern = RegExp(
    r'^(?:rp\.?|idr)?\s*[+-]?\s*(?:\d{1,3}(?:[.,]\d{3})+|\d{1,9})(?:[.,]\d{2})?-?$',
    caseSensitive: false,
  );

  List<String> _normalizeLines(ReceiptOcrResult ocr) {
    final source = ocr.lines.isNotEmpty
        ? ocr.lines
        : ocr.rawText.split(RegExp(r'\r?\n'));
    final cleaned = source
        .map((line) => line.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((line) => line.isNotEmpty && !_dividerOnlyPattern.hasMatch(line))
        .toList(growable: false);
    return _pairSplitColumnBlocks(cleaned);
  }

  /// Defense-in-depth for two-column receipts where OCR emitted a block of
  /// summary labels followed immediately by an equal-length block of standalone
  /// numeric values (e.g. `Subtotal :`, `PB1 :`, `Grand Total :` followed by
  /// `25.910`, `2.591`, `28.500`).
  List<String> _pairSplitColumnBlocks(List<String> lines) {
    if (lines.length < 4) return lines;
    final result = <String>[];
    var i = 0;
    while (i < lines.length) {
      if (_isSplitColumnSummaryLabel(lines[i])) {
        var labelEnd = i;
        while (labelEnd < lines.length &&
            _isSplitColumnSummaryLabel(lines[labelEnd])) {
          labelEnd++;
        }
        final labelCount = labelEnd - i;
        if (labelCount >= 2 && labelEnd + labelCount <= lines.length) {
          var allValues = true;
          for (var k = 0; k < labelCount; k++) {
            if (!_standaloneNumericLinePattern.hasMatch(lines[labelEnd + k])) {
              allValues = false;
              break;
            }
          }
          // Ensure the value block is not part of a longer unmatched numeric
          // run (exact count parity avoids mis-aligning shifted rows).
          final nextAfterValuesIsNumeric =
              labelEnd + labelCount < lines.length &&
              _standaloneNumericLinePattern.hasMatch(
                lines[labelEnd + labelCount],
              );
          if (allValues && !nextAfterValuesIsNumeric) {
            for (var k = 0; k < labelCount; k++) {
              result.add('${lines[i + k]} ${lines[labelEnd + k]}');
            }
            i = labelEnd + labelCount;
            continue;
          }
        }
      }
      result.add(lines[i]);
      i++;
    }
    return result;
  }

  bool _isSplitColumnSummaryLabel(String line) {
    if (parseIndonesianAmountToken(line, allowPlainDigits: true) != null) {
      return false;
    }
    final lower = line.toLowerCase();
    const summaryTokens = [
      'grand total',
      'subtotal',
      'sub total',
      'total',
      'pb1',
      'pb 1',
      'ppn',
      'pajak',
      'tax',
      'service',
      'rounding',
      'pembulatan',
      'diskon',
      'discount',
      'cash',
      'tunai',
      'change',
      'kembalian',
      'kembali',
      'biaya',
      'nominal',
    ];
    return summaryTokens.any(lower.contains);
  }

  ReceiptDetectedKind _detectKind(String joinedLower, List<String> lines) {
    var transferScore = 0;
    var incomeScore = 0;
    var expenseScore = 0;

    const transferSignals = [
      'transfer berhasil',
      'm-transfer',
      'bi-fast',
      'bifast',
      'transfer antar bank',
      'transfer sesama',
      'kirim uang',
      'pindah dana',
      'top up',
      'top-up',
      'isi saldo',
      'nominal transfer',
      'biaya transfer',
      'rekening tujuan',
      'bank tujuan',
    ];
    const incomeSignals = [
      'uang masuk',
      'dana masuk',
      'terima uang',
      'menerima dana',
      'transfer masuk',
      'kredit masuk',
      'slip gaji',
      'gaji bulanan',
      'payroll',
      'refund berhasil',
      'pengembalian dana',
      'cashback masuk',
    ];
    const expenseSignals = [
      'qris',
      'pembayaran berhasil',
      'pembayaran sukses',
      'struk',
      'kasir',
      'merchant',
      'nama merchant',
      'bayar ke',
      'total belanja',
      'total bayar',
      'grand total',
      'kembalian',
      'ppn',
      'tagihan',
      'pembelian',
      'pesanan',
      'subtotal',
    ];

    for (final s in transferSignals) {
      if (joinedLower.contains(s)) transferScore += 3;
    }
    if (joinedLower.contains('sumber dana') &&
        (joinedLower.contains('tujuan') || joinedLower.contains('penerima'))) {
      transferScore += 4;
    }
    for (final s in incomeSignals) {
      if (joinedLower.contains(s)) incomeScore += 4;
    }
    for (final s in expenseSignals) {
      if (joinedLower.contains(s)) expenseScore += 2;
    }

    // QRIS payment receipts sometimes mention "Sumber Dana", but QRIS merchant
    // payment is always an expense.
    if (joinedLower.contains('qris') || joinedLower.contains('merchant')) {
      expenseScore += 5;
    }

    if (incomeScore > transferScore && incomeScore > expenseScore) {
      return ReceiptDetectedKind.income;
    }
    if (transferScore > expenseScore && transferScore >= 3) {
      return ReceiptDetectedKind.transfer;
    }
    return ReceiptDetectedKind.expense;
  }

  int? _extractFee(List<String> lines) {
    const feeLabels = [
      'biaya admin',
      'biaya transaksi',
      'biaya transfer',
      'biaya layanan',
      'admin fee',
      'biaya penanganan',
    ];
    final val = _extractLabeledAmount(lines, feeLabels, allowZero: true);
    if (val != null && val <= 250000) {
      return val;
    }
    return null;
  }

  int? _extractLabeledAmount(
    List<String> lines,
    List<String> labels, {
    bool allowZero = false,
  }) {
    for (var i = 0; i < lines.length; i++) {
      final lower = lines[i].toLowerCase();
      final matched = labels.any(lower.contains);
      if (!matched) continue;

      final sameLine = parseIndonesianAmountToken(
        lines[i],
        allowPlainDigits: true,
      );
      if (sameLine != null && (allowZero ? sameLine >= 0 : sameLine > 0)) {
        return sameLine;
      }
      if (i + 1 < lines.length) {
        final nextLine = parseIndonesianAmountToken(
          lines[i + 1],
          allowPlainDigits: true,
        );
        if (nextLine != null && (allowZero ? nextLine >= 0 : nextLine > 0)) {
          return nextLine;
        }
      }
    }
    return null;
  }

  int? _extractPrimaryAmount(List<String> lines) {
    int? bestAmount;
    var bestScore = -10000;
    var bestLineIndex = -1;
    var bestWasVeryHigh = false;
    final allParsedAmounts = <int>{};
    var hasGrandTotalLine = false;

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final lower = line.toLowerCase();
      final prevLower = i > 0 ? lines[i - 1].toLowerCase() : '';
      final prev2Lower = i > 1 ? lines[i - 2].toLowerCase() : '';

      if (_isGrandTotalLabel(lower)) {
        hasGrandTotalLine = true;
      }

      // Skip obvious non-amount lines (dates, IDs, phone numbers, account
      // numbers, or non-transaction footers like parking tariff notices).
      if (_isReferenceOrContactLine(lower)) continue;
      if (_isNonTransactionFooterLine(lower, prevLower)) continue;

      final amount = parseIndonesianAmountToken(
        line,
        allowPlainDigits:
            _hasStrongAmountLabel(lower) ||
            _hasStrongAmountLabel(prevLower) ||
            _isGrandTotalLabel(prev2Lower),
      );
      if (amount == null || amount <= 0) continue;
      allParsedAmounts.add(amount);

      var score = 0;
      if (RegExp(r'\b(?:rp\.?|idr)\b', caseSensitive: false).hasMatch(line)) {
        score += 18;
      }
      if (line.contains('.') || line.contains(',')) {
        score += 8;
      }

      final ownLabelScore = _labelScore(lower);
      var effectiveLabelScore = ownLabelScore;
      score += ownLabelScore;
      // Two-line digital receipt pattern: label-only line i-1 (no value/number)
      // followed by a bare amount line i ("Rp45.000") with no label of its own.
      if (ownLabelScore == 0 &&
          i > 0 &&
          parseIndonesianAmountToken(lines[i - 1], allowPlainDigits: true) ==
              null &&
          !RegExp(r'(?:^|[\s:])[+-]?\d+(?:$|\s)').hasMatch(lines[i - 1])) {
        final inherited = (_labelScore(prevLower) * 8) ~/ 10;
        score += inherited;
        effectiveLabelScore = inherited;
      } else if (ownLabelScore == 0 &&
          i > 1 &&
          _isGrandTotalLabel(prev2Lower) &&
          parseIndonesianAmountToken(lines[i - 2], allowPlainDigits: true) ==
              null &&
          parseIndonesianAmountToken(lines[i - 1], allowPlainDigits: true) ==
              null) {
        // Resilient 2-line lookahead when an extra symbol/separator slipped
        // between "Grand Total :" and its bare amount.
        score += 46;
        effectiveLabelScore = 46;
      }

      // Thermal receipts usually put final total in the lower half of the slip.
      if (i >= (lines.length ~/ 2)) {
        score += 4;
      }

      if (score > bestScore ||
          (score == bestScore && (bestAmount == null || amount > bestAmount))) {
        bestScore = score;
        bestAmount = amount;
        bestLineIndex = i;
        bestWasVeryHigh = effectiveLabelScore >= 46;
      }
    }

    if (bestScore < 0 || bestAmount == null) return null;

    // Integer rounding reconciliation (e.g. Indonesian POS receipts with
    // "Total : 28.501", "Rounding : -1", "Grand Total : 28.500"): if plain
    // Total won because Grand Total's tall thermal digits were garbled, apply
    // the exact integer rounding delta deterministically.
    if (!bestWasVeryHigh) {
      final rounding = _extractSignedRoundingDelta(lines);
      if (rounding != null && rounding.delta != 0) {
        final reconciled = bestAmount + rounding.delta;
        final roundingImmediatelyFollowsTotal =
            bestLineIndex >= 0 &&
            rounding.lineIndex > bestLineIndex &&
            rounding.lineIndex <= bestLineIndex + 2;
        if (reconciled > 0 &&
            (hasGrandTotalLine ||
                allParsedAmounts.contains(reconciled) ||
                roundingImmediatelyFollowsTotal)) {
          return reconciled;
        }
      }
    }

    return bestAmount;
  }

  bool _isGrandTotalLabel(String lower) =>
      lower.contains('grand total') ||
      lower.contains('grandtotal') ||
      lower.contains('grand tota1') ||
      lower.contains('grand totai') ||
      lower.contains('g. total') ||
      lower.contains('g.total');

  ({int delta, int lineIndex})? _extractSignedRoundingDelta(
    List<String> lines,
  ) {
    final signedPattern = RegExp(r'(?:^|[\s:])([+-])\s*(\d{1,3})\b');
    for (var i = 0; i < lines.length; i++) {
      final lower = lines[i].toLowerCase();
      if (!lower.contains('rounding') && !lower.contains('pembulatan')) {
        continue;
      }
      final sameMatch = signedPattern.firstMatch(lines[i]);
      final targetMatch =
          sameMatch ??
          (i + 1 < lines.length
              ? signedPattern.firstMatch(lines[i + 1])
              : null);
      if (targetMatch == null) continue;
      final sign = targetMatch.group(1) == '-' ? -1 : 1;
      final mag = int.tryParse(targetMatch.group(2)!);
      if (mag == null || mag == 0 || mag > 999) continue;
      return (delta: sign * mag, lineIndex: i);
    }
    return null;
  }

  bool _isReferenceOrContactLine(String lower) {
    const refTokens = [
      'no. ref',
      'no ref',
      'ref id',
      'id transaksi',
      'no. transaksi',
      'no transaksi',
      'invoice',
      'no. rek',
      'rekening',
      'virtual account',
      'npwp',
      'telp',
      'telepon',
      'whatsapp',
      'call center',
      'kode bayar',
      'rrn',
      'stan',
      'approval code',
    ];
    if (refTokens.any(lower.contains)) return true;
    // Phone number line (08xx / +62)
    if (RegExp(r'(?:\+62|08)\d{7,}')
        .hasMatch(lower.replaceAll(RegExp(r'[\s-]'), ''))) {
      return true;
    }
    return false;
  }

  bool _isNonTransactionFooterLine(String lower, String prevLower) {
    const footerTokens = [
      'tarif parkir',
      'free parking',
      'ojol',
      'kritik dan keluhan',
      'survey kepuasan',
      'scan qr-code',
      'scan qr code',
      'denda',
    ];
    if (footerTokens.any(lower.contains)) return true;
    if (prevLower.contains('tarif parkir') ||
        prevLower.contains('free parking')) {
      return true;
    }
    // Universal Indonesian parking tariff line on store/restaurant footers:
    // e.g. "Mobil : Rp. 3.000 Motor : Rp. 2.000".
    if (lower.contains('mobil') && lower.contains('motor')) {
      return true;
    }
    return false;
  }

  bool _hasStrongAmountLabel(String lower) =>
      lower.contains('total') ||
      lower.contains('nominal') ||
      lower.contains('jumlah') ||
      lower.contains('tagihan') ||
      lower.contains('bayar');

  int _labelScore(String lower) {
    var score = 0;
    final isSubtotal =
        lower.contains('subtotal') || lower.contains('sub total');
    const veryHigh = [
      'total bayar',
      'total pembayaran',
      'grand total',
      'grandtotal',
      'grand tota1',
      'grand totai',
      'g. total',
      'g.total',
      'jumlah bayar',
      'total tagihan',
      'total transaksi',
      'total belanja',
      'nominal transfer',
      'jumlah transfer',
      'total harga',
    ];
    const high = ['total', 'nominal', 'jumlah', 'tagihan'];
    const negative = [
      'kembalian',
      'kembali',
      'change',
      'tunai',
      'cash',
      'diskon',
      'discount',
      'hemat',
      'potongan',
      'ppn',
      'pb1',
      'pb 1',
      'pajak',
      'tax',
      'service charge',
      'rounding',
      'pembulatan',
      'poin',
      'point',
      'saldo',
      'balance',
      'biaya admin',
      'biaya transaksi',
      'biaya transfer',
      'biaya layanan',
      'admin fee',
      'tarif parkir',
    ];

    for (final k in veryHigh) {
      if (lower.contains(k)) score += 60;
    }
    if (score == 0 && !isSubtotal) {
      for (final k in high) {
        if (lower.contains(k)) score += 35;
      }
    }
    if (isSubtotal || lower.contains('harga')) {
      score += 10;
    }
    for (final k in negative) {
      if (lower.contains(k)) score -= 70;
    }
    return score;
  }

  ({JakartaDate? date, int? hour, int? minute}) _extractDateTime(
    List<String> lines, {
    required JakartaDate todayJakarta,
  }) {
    JakartaDate? foundDate;
    int? foundHour;
    int? foundMinute;

    for (final line in lines) {
      if (foundDate == null) {
        final mText = _dateDmyTextPattern.firstMatch(line);
        if (mText != null) {
          final day = int.tryParse(mText.group(1)!);
          final month = _monthMap[mText.group(2)!.toLowerCase()];
          final year = _expandYear(int.tryParse(mText.group(3)!));
          foundDate = _validatePastOrToday(
            year: year,
            month: month,
            day: day,
            todayJakarta: todayJakarta,
          );
        }
      }
      if (foundDate == null) {
        final mYmd = _dateYmdPattern.firstMatch(line);
        if (mYmd != null) {
          foundDate = _validatePastOrToday(
            year: int.tryParse(mYmd.group(1)!),
            month: int.tryParse(mYmd.group(2)!),
            day: int.tryParse(mYmd.group(3)!),
            todayJakarta: todayJakarta,
          );
        }
      }
      if (foundDate == null) {
        final mDmy = _dateDmyNumericPattern.firstMatch(line);
        if (mDmy != null) {
          foundDate = _validatePastOrToday(
            year: _expandYear(int.tryParse(mDmy.group(3)!)),
            month: int.tryParse(mDmy.group(2)!),
            day: int.tryParse(mDmy.group(1)!),
            todayJakarta: todayJakarta,
          );
        }
      }
      if (foundHour == null) {
        final mTime = _timePattern.firstMatch(line);
        if (mTime != null) {
          // Require either ':' or explicit WIB/WITA/WIT when using '.' so
          // amounts like "12.50" don't look like times.
          final raw = mTime.group(0)!.toLowerCase();
          final looksLikeTime =
              raw.contains(':') ||
              raw.contains('wib') ||
              raw.contains('wita') ||
              raw.contains('wit');
          if (looksLikeTime) {
            final h = int.tryParse(mTime.group(1)!);
            final min = int.tryParse(mTime.group(2)!);
            if (h != null &&
                min != null &&
                h >= 0 &&
                h <= 23 &&
                min >= 0 &&
                min <= 59) {
              foundHour = h;
              foundMinute = min;
            }
          }
        }
      }
    }

    return (date: foundDate, hour: foundHour, minute: foundMinute);
  }

  int? _expandYear(int? rawYear) {
    if (rawYear == null) return null;
    if (rawYear >= 2000 && rawYear <= 2099) return rawYear;
    if (rawYear >= 0 && rawYear <= 99) return 2000 + rawYear;
    return null;
  }

  JakartaDate? _validatePastOrToday({
    required int? year,
    required int? month,
    required int? day,
    required JakartaDate todayJakarta,
  }) {
    if (year == null || month == null || day == null) return null;
    if (year < 2000 || year > todayJakarta.year) return null;
    if (month < 1 || month > 12) return null;
    final dt = DateTime.utc(year, month, day);
    if (dt.year != year || dt.month != month || dt.day != day) return null;
    final candidate = JakartaDate(year, month, day);
    if (candidate.isAfter(todayJakarta)) return null;
    return candidate;
  }

  String? _extractMerchantOrTitle(
    List<String> lines,
    ReceiptDetectedKind kind,
  ) {
    // 1. Explicit digital-receipt labels (same line "Merchant: X" or next line).
    final labels = kind == ReceiptDetectedKind.transfer
        ? const [
            'penerima',
            'nama penerima',
            'tujuan transfer',
            'rekening tujuan',
            'tujuan',
            'kepada',
            'kirim ke',
          ]
        : const [
            'nama merchant',
            'merchant',
            'bayar ke',
            'pembayaran ke',
            'toko',
            'outlet',
            'penerima',
            'tujuan',
          ];

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final lower = line.toLowerCase();
      for (final label in labels) {
        if (!lower.startsWith(label) && !lower.contains('$label:')) continue;
        final colonIdx = line.indexOf(':');
        if (colonIdx >= 0 && colonIdx + 1 < line.length) {
          final value = _cleanMerchant(line.substring(colonIdx + 1));
          if (value != null) return value;
        }
        if (i + 1 < lines.length) {
          final nextValue = _cleanMerchant(lines[i + 1]);
          if (nextValue != null) return nextValue;
        }
      }
    }

    // 2. Fallback: top meaningful non-boilerplate line (classic paper receipts).
    final scanLimit = lines.length < 6 ? lines.length : 6;
    for (var i = 0; i < scanLimit; i++) {
      final cleaned = _cleanMerchant(lines[i]);
      if (cleaned != null) return cleaned;
    }
    return null;
  }

  String? _cleanMerchant(String raw) {
    var s = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    s = s.replaceAll(RegExp(r'^[:\-•*]+\s*'), '').trim();
    if (s.length < 3 || s.length > 64) return null;
    final lower = s.toLowerCase();

    // Reject amounts, dates, boilerplate headers, and addresses.
    if (parseIndonesianAmountToken(s) != null &&
        RegExp(r'^(?:rp\.?|idr|\d)', caseSensitive: false).hasMatch(s)) {
      return null;
    }
    if (!RegExp(r'[a-zA-Z]{2,}').hasMatch(s)) return null;

    const boilerplate = [
      'pembayaran berhasil',
      'transaksi berhasil',
      'transfer berhasil',
      'pembayaran sukses',
      'transaksi sukses',
      'berhasil',
      'sukses',
      'lunas',
      'rincian transaksi',
      'detail transaksi',
      'bukti transaksi',
      'bukti pembayaran',
      'struk pembayaran',
      'struk belanja',
      'terima kasih',
      'thank you',
      'selamat datang',
      'sumber dana',
      'metode pembayaran',
      'status',
      'tanggal',
      'waktu',
      'no. ref',
      'no ref',
      'id transaksi',
      'npwp',
      'qris',
      'bi-fast',
      'm-transfer',
    ];
    if (boilerplate.any((b) => lower == b || lower.startsWith('$b '))) {
      return null;
    }
    if (RegExp(r'^(?:jl\.?|jalan|rt\.?|rw\.?|kec\.?|kel\.?|kota|kab\.)\b')
        .hasMatch(lower)) {
      return null;
    }
    if (_dateDmyNumericPattern.hasMatch(s) ||
        _dateDmyTextPattern.hasMatch(s) ||
        _dateYmdPattern.hasMatch(s)) {
      return null;
    }
    return s;
  }

  String? _detectPrimaryPaymentMethod(String joinedLower) {
    for (final brand in _paymentBrandOrder) {
      final aliases = _paymentBrandAliases[brand] ?? const [];
      for (final alias in aliases) {
        if (RegExp(r'\b' + RegExp.escape(alias) + r'\b')
            .hasMatch(joinedLower)) {
          return brand;
        }
      }
    }
    return null;
  }

  String _buildSuggestedNote({
    required String? merchant,
    required ReceiptDetectedKind kind,
    required String? paymentMethod,
  }) {
    final parts = <String>[];
    if (merchant != null && merchant.isNotEmpty) {
      parts.add(merchant);
    } else {
      parts.add(switch (kind) {
        ReceiptDetectedKind.expense => 'Pembayaran',
        ReceiptDetectedKind.income => 'Pemasukan',
        ReceiptDetectedKind.transfer => 'Transfer',
      });
    }
    if (paymentMethod != null &&
        paymentMethod != 'Tunai' &&
        !parts.first.toLowerCase().contains(paymentMethod.toLowerCase())) {
      parts.add(paymentMethod);
    }
    final combined = parts.join(' · ');
    if (combined.length <= kMaxNoteLength) {
      return combined;
    }
    return combined.substring(0, kMaxNoteLength).trim();
  }

  ReceiptConfidence _evaluateConfidence({
    required bool hasAmount,
    required bool hasMerchant,
    required bool hasDate,
  }) {
    if (hasAmount && hasMerchant && hasDate) return ReceiptConfidence.high;
    if (hasAmount && (hasMerchant || hasDate)) return ReceiptConfidence.medium;
    return ReceiptConfidence.low;
  }
}
