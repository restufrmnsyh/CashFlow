// Immutable presentation data; no persistence or repository behavior.
enum EntryKind { expense, income, transfer }

enum FinanceCategory { food, shopping, transport, salary, transfer }

enum PreviewScenario {
  standard,
  empty,
  loading,
  error,
  offline,
  budgetReached,
  budgetExceeded,
}

class PreviewWallet {
  const PreviewWallet(this.id, this.name, this.openingBalance, this.balance);
  final String id;
  final String name;
  final int openingBalance;
  final int balance;
}

class PreviewEntry {
  const PreviewEntry(
    this.id,
    this.title,
    this.kind,
    this.amount,
    this.walletId,
    this.category,
    this.day, {
    this.destinationId,
    this.month = 11,
  });
  final String id;
  final String title;
  final EntryKind kind;
  final int amount;
  final String walletId;
  final String? destinationId;
  final FinanceCategory category;
  final int day;
  final int month;
  DateTime get date => DateTime.utc(2026, month, day);
}

class PreviewBudget {
  const PreviewBudget(this.category, this.spent, this.limit);
  final FinanceCategory category;
  final int spent;
  final int limit;
  int get remaining => limit - spent;
  int get percent => (spent * 100 + limit ~/ 2) ~/ limit;
  bool get reached => spent >= limit;
  bool get warning => spent * 100 >= limit * 80 && !reached;
}

String categoryName(FinanceCategory category) => switch (category) {
  FinanceCategory.food => 'Makanan',
  FinanceCategory.shopping => 'Belanja',
  FinanceCategory.transport => 'Transportasi',
  FinanceCategory.salary => 'Pemasukan',
  FinanceCategory.transfer => 'Transfer',
};
