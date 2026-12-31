import '../../categories/domain/category_models.dart';
import '../../transactions/domain/transaction_models.dart';
import '../../wallets/domain/wallet_models.dart';
import 'receipt_scan_models.dart';

/// Local, offline-first auto-categorizer and wallet matcher for scanned
/// receipts.
///
/// Priority:
/// 1. Owner's own recent non-deleted transaction history (learning user habits).
/// 2. Indonesian everyday merchant & semantic keyword rules matched strictly
///    against the owner's active (non-archived) categories.
final class ReceiptAutoCategorizer {
  const ReceiptAutoCategorizer();

  static const Set<String> _stopWords = {
    'pt',
    'cv',
    'tbk',
    'indonesia',
    'indo',
    'persero',
    'qris',
    'pembayaran',
    'transaksi',
    'transfer',
    'berhasil',
    'sukses',
    'ke',
    'di',
    'dan',
    'the',
    'toko',
    'warung',
    'outlet',
    'cabang',
    'branch',
    'store',
    'id',
    'bca',
    'bri',
    'bni',
    'mandiri',
    'jago',
    'dana',
    'gopay',
    'ovo',
    'shopeepay',
    'seabank',
    'linkaja',
  };

  static const List<_SemanticBucket> _expenseBuckets = [
    _SemanticBucket(
      label: 'Makan & Minum',
      categoryNameHints: [
        'makan',
        'minum',
        'kuliner',
        'kopi',
        'jajan',
        'konsumsi',
        'food',
        'drink',
        'f&b',
      ],
      iconKeyHints: ['food'],
      keywords: [
        'kopi',
        'coffee',
        'kenangan',
        'fore',
        'janji jiwa',
        'starbucks',
        'point coffee',
        'tuku',
        'tomoro',
        'chatime',
        'mixue',
        'haus',
        'teh',
        'boba',
        'resto',
        'restoran',
        'rumah makan',
        'warteg',
        'padang',
        'sederhana',
        'sate',
        'bakso',
        'mie',
        'gacoan',
        'ayam',
        'geprek',
        'gepuk',
        'mcd',
        'mcdonald',
        'kfc',
        'hokben',
        'solaria',
        'richeese',
        'burger',
        'pizza',
        'marugame',
        'sushi',
        'ramen',
        'bakery',
        'roti',
        'holland',
        'breadtalk',
        'jco',
        'dunkin',
        'gofood',
        'grabfood',
        'shopeefood',
        'cafe',
        'kafe',
        'kantin',
        'bistro',
        'kitchen',
        'nasi',
        'soto',
        'bebek',
      ],
    ),
    _SemanticBucket(
      label: 'Transportasi',
      categoryNameHints: [
        'transport',
        'bensin',
        'bbm',
        'ojek',
        'perjalanan',
        'kendaraan',
        'parkir',
        'tol',
      ],
      iconKeyHints: ['transport'],
      keywords: [
        'pertamina',
        'pertalite',
        'pertamax',
        'spbu',
        'shell',
        'vivo',
        'bp akr',
        'gojek',
        'goride',
        'gocar',
        'grab',
        'grabbike',
        'grabcar',
        'maxim',
        'indrive',
        'bluebird',
        'kai',
        'kereta',
        'commuter',
        'krl',
        'mrt',
        'lrt',
        'whoosh',
        'transjakarta',
        'damri',
        'garuda',
        'citilink',
        'lion air',
        'airasia',
        'traveloka',
        'tiket.com',
        'parkir',
        'secure parking',
        'tol',
        'jasa marga',
        'bengkel',
        'ahass',
        'servis motor',
      ],
    ),
    _SemanticBucket(
      label: 'Belanja & Kebutuhan',
      categoryNameHints: [
        'belanja',
        'kebutuhan',
        'groceries',
        'minimarket',
        'supermarket',
        'shopping',
        'harian',
      ],
      iconKeyHints: ['shopping'],
      keywords: [
        'indomaret',
        'alfamart',
        'alfamidi',
        'lawson',
        'familymart',
        'circle k',
        'superindo',
        'hypermart',
        'transmart',
        'lottemart',
        'ranch market',
        'farmers market',
        'hero',
        'giant',
        'tokopedia',
        'shopee',
        'lazada',
        'blibli',
        'bukalapak',
        'tiktok shop',
        'uniqlo',
        'miniso',
        'mr diy',
        'ace hardware',
        'azko',
        'ikea',
        'informa',
        'guardian',
        'watsons',
        'sociolla',
        'laundry',
      ],
    ),
    _SemanticBucket(
      label: 'Tagihan & Utilitas',
      categoryNameHints: [
        'tagihan',
        'utilitas',
        'listrik',
        'internet',
        'pulsa',
        'paket data',
        'air',
        'kos',
        'sewa',
        'bill',
      ],
      iconKeyHints: ['bank', 'wallet'],
      keywords: [
        'pln',
        'token listrik',
        'listrik',
        'pdam',
        'telkomsel',
        'indosat',
        'im3',
        'xl axiata',
        'axis',
        'smartfren',
        'by.u',
        'tri',
        'indihome',
        'biznet',
        'first media',
        'myrepublic',
        'cbn',
        'iconnet',
        'starlink',
        'bpjs',
        'pulsa',
        'paket data',
        'kuota',
        'pascabayar',
        'ipl',
        'kosan',
        'sewa kos',
      ],
    ),
    _SemanticBucket(
      label: 'Kesehatan',
      categoryNameHints: [
        'kesehatan',
        'obat',
        'medis',
        'dokter',
        'apotek',
        'health',
      ],
      iconKeyHints: [],
      keywords: [
        'apotek',
        'kimia farma',
        'k24',
        'century',
        'halodoc',
        'alodokter',
        'klinik',
        'rumah sakit',
        'rsud',
        'rsia',
        'siloam',
        'mitra keluarga',
        'hermina',
        'prodia',
        'dokter',
        'gigi',
        'vitamin',
        'obat',
      ],
    ),
    _SemanticBucket(
      label: 'Hiburan & Langganan',
      categoryNameHints: [
        'hiburan',
        'langganan',
        'streaming',
        'game',
        'nonton',
        'hobi',
        'entertainment',
      ],
      iconKeyHints: [],
      keywords: [
        'netflix',
        'spotify',
        'youtube',
        'disney',
        'vidio',
        'viu',
        'apple',
        'google play',
        'icloud',
        'chatgpt',
        'openai',
        'xxi',
        'cinema 21',
        'cgv',
        'cinepolis',
        'steam',
        'playstation',
        'valorant',
        'mobile legends',
        'codashop',
        'unipin',
        'timezone',
        'gym',
        'fitness',
      ],
    ),
    _SemanticBucket(
      label: 'Pendidikan',
      categoryNameHints: [
        'pendidikan',
        'kursus',
        'buku',
        'kuliah',
        'sekolah',
        'edukasi',
      ],
      iconKeyHints: ['briefcase'],
      keywords: [
        'gramedia',
        'periplus',
        'udemy',
        'coursera',
        'dicoding',
        'ruangguru',
        'skill academy',
        'spp',
        'ukt',
        'universitas',
        'kampus',
        'buku',
        'alat tulis',
        'fotokopi',
      ],
    ),
  ];

  static const List<_SemanticBucket> _incomeBuckets = [
    _SemanticBucket(
      label: 'Gaji & Pendapatan',
      categoryNameHints: [
        'gaji',
        'salary',
        'pendapatan',
        'upah',
        'penghasilan',
        'kerja',
      ],
      iconKeyHints: ['briefcase', 'income'],
      keywords: [
        'gaji',
        'payroll',
        'salary',
        'honor',
        'upah',
        'thr',
        'tunjangan',
      ],
    ),
    _SemanticBucket(
      label: 'Bonus, Hadiah & Refund',
      categoryNameHints: [
        'bonus',
        'hadiah',
        'freelance',
        'proyek',
        'refund',
        'lainnya',
      ],
      iconKeyHints: ['income', 'cash'],
      keywords: [
        'bonus',
        'hadiah',
        'cashback',
        'refund',
        'pengembalian',
        'dividen',
        'komisi',
        'freelance',
      ],
    ),
  ];

  ReceiptParsedDraft enrich({
    required ReceiptParsedDraft parsed,
    required List<CategoryRecord> activeCategories,
    required List<WalletRecord> activeWallets,
    required List<TransactionRecord> recentTransactions,
  }) {
    final categoryMatch = parsed.kind == ReceiptDetectedKind.transfer
        ? null
        : suggestCategory(
            kind: parsed.kind.wireValue,
            merchantOrTitle: parsed.merchantOrTitle,
            rawText: parsed.rawText,
            activeCategories: activeCategories,
            recentTransactions: recentTransactions,
          );

    final walletMatch = _matchWallets(
      parsed: parsed,
      activeWallets: activeWallets,
    );

    return ReceiptParsedDraft(
      kind: parsed.kind,
      amount: parsed.amount,
      fee: parsed.fee,
      occurredOn: parsed.occurredOn,
      hour: parsed.hour,
      minute: parsed.minute,
      merchantOrTitle: parsed.merchantOrTitle,
      suggestedNote: parsed.suggestedNote,
      categoryMatch: categoryMatch,
      suggestedWalletId: walletMatch.source?.id,
      suggestedWalletName: walletMatch.source?.name,
      suggestedDestinationWalletId: walletMatch.destination?.id,
      suggestedDestinationWalletName: walletMatch.destination?.name,
      detectedPaymentMethod: parsed.detectedPaymentMethod,
      confidence: parsed.confidence,
      warnings: parsed.warnings,
      rawText: parsed.rawText,
      source: parsed.source,
    );
  }

  ReceiptCategoryMatch? suggestCategory({
    required String kind,
    required String? merchantOrTitle,
    required String rawText,
    required List<CategoryRecord> activeCategories,
    required List<TransactionRecord> recentTransactions,
  }) {
    final eligibleCategories = activeCategories
        .where((c) => !c.isArchived && c.deletedAt == null && c.kind == kind)
        .toList(growable: false);
    if (eligibleCategories.isEmpty) return null;

    final categoryById = {for (final c in eligibleCategories) c.id: c};

    // Tier 1: Personalized history match from owner's own recent transactions.
    final merchantTokens = _tokenize(merchantOrTitle ?? '');
    if (merchantTokens.isNotEmpty) {
      final scoreByCategoryId = <String, int>{};
      for (final tx in recentTransactions) {
        if (tx.kind != kind) continue;
        if (!categoryById.containsKey(tx.categoryId)) continue;
        final txTokens = _tokenize(tx.note);
        if (txTokens.isEmpty) continue;
        final overlap = merchantTokens.intersection(txTokens).length;
        if (overlap == 0) continue;
        // Full phrase containment earns a strong bonus.
        final merchantNorm = _normalize(merchantOrTitle ?? '');
        final noteNorm = _normalize(tx.note);
        final exactBonus =
            (merchantNorm.length >= 4 && noteNorm.contains(merchantNorm))
            ? 4
            : 0;
        scoreByCategoryId.update(
          tx.categoryId,
          (v) => v + (overlap * 2) + exactBonus,
          ifAbsent: () => (overlap * 2) + exactBonus,
        );
      }
      if (scoreByCategoryId.isNotEmpty) {
        final bestEntry = scoreByCategoryId.entries.reduce(
          (a, b) => a.value >= b.value ? a : b,
        );
        if (bestEntry.value >= 2) {
          final cat = categoryById[bestEntry.key]!;
          return ReceiptCategoryMatch(
            categoryId: cat.id,
            categoryName: cat.name,
            reason: 'Cocok dengan riwayat transaksi Anda',
            fromUserHistory: true,
          );
        }
      }
    }

    // Tier 2: Indonesian semantic merchant/keyword dictionary matched to active
    // user categories. Strip non-transaction footer notices (e.g. "Tarif Parkir"
    // on restaurant slips) and weigh merchant-title matches higher than body.
    final merchantLower = (merchantOrTitle ?? '').toLowerCase();
    final filteredBody = _stripFooterNoise(rawText).toLowerCase();
    final haystack = '$merchantLower\n$filteredBody';
    final buckets = kind == 'income' ? _incomeBuckets : _expenseBuckets;

    _SemanticBucket? bestBucket;
    var bestKeywordScore = 0;
    for (final bucket in buckets) {
      var score = 0;
      for (final kw in bucket.keywords) {
        if (merchantLower.contains(kw)) {
          score += kw.contains(' ') ? 5 : 4;
        } else if (filteredBody.contains(kw)) {
          // Longer specific keywords (e.g. "kopi kenangan") weigh more.
          score += kw.contains(' ') ? 3 : 2;
        }
      }
      if (score > bestKeywordScore) {
        bestKeywordScore = score;
        bestBucket = bucket;
      }
    }

    if (bestBucket != null && bestKeywordScore > 0) {
      final matched = _findBestCategoryForBucket(
        bestBucket,
        eligibleCategories,
      );
      if (matched != null) {
        return ReceiptCategoryMatch(
          categoryId: matched.id,
          categoryName: matched.name,
          reason: 'Otomatis · ${bestBucket.label}',
          fromUserHistory: false,
        );
      }
    }

    // Tier 3: Direct category-name mention in receipt text (e.g. user created
    // a custom category "Kopi" or "Parkir" that appears verbatim in the slip).
    for (final cat in eligibleCategories) {
      final catName = cat.name.trim().toLowerCase();
      if (catName.length >= 4 && haystack.contains(catName)) {
        return ReceiptCategoryMatch(
          categoryId: cat.id,
          categoryName: cat.name,
          reason: 'Kata kunci cocok dengan nama kategori',
          fromUserHistory: false,
        );
      }
    }

    return null;
  }

  CategoryRecord? _findBestCategoryForBucket(
    _SemanticBucket bucket,
    List<CategoryRecord> candidates,
  ) {
    CategoryRecord? best;
    var bestScore = 0;
    for (final cat in candidates) {
      final nameLower = cat.name.toLowerCase();
      var score = 0;
      for (final hint in bucket.categoryNameHints) {
        if (nameLower == hint) {
          score += 10;
        } else if (nameLower.contains(hint)) {
          score += 6;
        }
      }
      if (bucket.iconKeyHints.contains(cat.iconKey.toLowerCase())) {
        score += 3;
      }
      if (score > bestScore) {
        bestScore = score;
        best = cat;
      }
    }
    return best;
  }

  ({WalletRecord? source, WalletRecord? destination}) _matchWallets({
    required ReceiptParsedDraft parsed,
    required List<WalletRecord> activeWallets,
  }) {
    final wallets = activeWallets
        .where((w) => !w.isArchived && w.deletedAt == null)
        .toList(growable: false);
    if (wallets.isEmpty) return (source: null, destination: null);

    WalletRecord? matchByToken(String text) {
      final lower = text.toLowerCase();
      for (final w in wallets) {
        final wn = w.name.trim().toLowerCase();
        if (wn.length >= 3 && lower.contains(wn)) {
          return w;
        }
      }
      return null;
    }

    WalletRecord? source;
    if (parsed.detectedPaymentMethod != null) {
      source = matchByToken(parsed.detectedPaymentMethod!);
    }
    source ??= matchByToken(parsed.rawText);

    WalletRecord? destination;
    if (parsed.kind == ReceiptDetectedKind.transfer &&
        parsed.merchantOrTitle != null) {
      final candidate = matchByToken(parsed.merchantOrTitle!);
      if (candidate != null && candidate.id != source?.id) {
        destination = candidate;
      }
    }
    return (source: source, destination: destination);
  }

  String _stripFooterNoise(String rawText) {
    final kept = <String>[];
    var skipNext = false;
    for (final line in rawText.split(RegExp(r'\r?\n'))) {
      final lower = line.toLowerCase();
      if (lower.contains('tarif parkir') ||
          lower.contains('free parking') ||
          lower.contains('ojol')) {
        skipNext = lower.contains('tarif parkir');
        continue;
      }
      if (skipNext) {
        skipNext = false;
        continue;
      }
      if (lower.contains('mobil') && lower.contains('motor')) continue;
      kept.add(line);
    }
    return kept.join('\n');
  }

  String _normalize(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  Set<String> _tokenize(String s) {
    final normalized = _normalize(s);
    if (normalized.isEmpty) return const {};
    return normalized
        .split(' ')
        .where((w) => w.length >= 3 && !_stopWords.contains(w))
        .toSet();
  }
}

final class _SemanticBucket {
  const _SemanticBucket({
    required this.label,
    required this.categoryNameHints,
    required this.iconKeyHints,
    required this.keywords,
  });

  final String label;
  final List<String> categoryNameHints;
  final List<String> iconKeyHints;
  final List<String> keywords;
}
