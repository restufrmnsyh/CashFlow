/// String grouping keeps every rupiah exact; there is no floating-point conversion.
String rupiah(int amount) {
  final digits = amount.abs().toString();
  final grouped = digits.replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
    (match) => '${match[1]}.',
  );
  return '${amount < 0 ? '−' : ''}Rp$grouped';
}

/// Formats an income amount with a leading `+` sign (e.g. `+Rp6.500.000`).
String rupiahIncome(int amount) => '+${rupiah(amount.abs())}';

/// Formats an expense amount with a leading Unicode minus `−` (e.g. `−Rp35.000`).
String rupiahExpense(int amount) => '−${rupiah(amount.abs())}';

/// Formats a signed delta (`+Rp...`, `−Rp...`, or `Rp0`).
String rupiahSigned(int amount) {
  if (amount > 0) return '+${rupiah(amount)}';
  if (amount < 0) return rupiah(amount);
  return 'Rp0';
}
