/// String grouping keeps every rupiah exact; there is no floating-point conversion.
String rupiah(int amount) {
  final digits = amount.abs().toString();
  final grouped = digits.replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
    (match) => '${match[1]}.',
  );
  return '${amount < 0 ? '−' : ''}Rp$grouped';
}
