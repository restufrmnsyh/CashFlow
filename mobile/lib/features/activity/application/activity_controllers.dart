import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/database_providers.dart';
import '../../../core/utils/jakarta_date.dart';
import '../../../core/utils/jakarta_date_format.dart';
import '../../../shared/providers/repository_providers.dart';
import '../../categories/domain/category_models.dart';
import '../../wallets/domain/wallet_models.dart';

/// Date filter options for the live Aktivitas history screen.
@immutable
sealed class ActivityDateFilter {
  const ActivityDateFilter();
}

final class ActivityDateAll extends ActivityDateFilter {
  const ActivityDateAll();

  @override
  bool operator ==(Object other) => other is ActivityDateAll;

  @override
  int get hashCode => runtimeType.hashCode;
}

final class ActivityDateToday extends ActivityDateFilter {
  const ActivityDateToday();

  @override
  bool operator ==(Object other) => other is ActivityDateToday;

  @override
  int get hashCode => runtimeType.hashCode;
}

final class ActivityDateMonth extends ActivityDateFilter {
  const ActivityDateMonth(this.period);

  final MonthPeriod period;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ActivityDateMonth && other.period == period;

  @override
  int get hashCode => period.hashCode;
}

/// Immutable owner-scoped filter criteria for [ActivityScreen].
@immutable
final class ActivityFilterState {
  const ActivityFilterState({
    this.query = '',
    this.dateFilter = const ActivityDateAll(),
    this.walletId,
    this.eventKind,
    this.categoryId,
  });

  final String query;
  final ActivityDateFilter dateFilter;
  final String? walletId;
  final String? eventKind;
  final String? categoryId;

  bool get hasActiveFilters =>
      query.trim().isNotEmpty ||
      dateFilter is! ActivityDateAll ||
      walletId != null ||
      eventKind != null ||
      categoryId != null;

  ActivityFilterState copyWith({
    String? query,
    ActivityDateFilter? dateFilter,
    String? Function()? walletId,
    String? Function()? eventKind,
    String? Function()? categoryId,
  }) => ActivityFilterState(
    query: query ?? this.query,
    dateFilter: dateFilter ?? this.dateFilter,
    walletId: walletId != null ? walletId() : this.walletId,
    eventKind: eventKind != null ? eventKind() : this.eventKind,
    categoryId: categoryId != null ? categoryId() : this.categoryId,
  );
}

/// Preserves activity filters across tab switching and detail navigation,
/// while automatically resetting on owner switch or logout.
final activityFilterProvider =
    NotifierProvider<ActivityFilterController, ActivityFilterState>(
      ActivityFilterController.new,
    );

class ActivityFilterController extends Notifier<ActivityFilterState> {
  @override
  ActivityFilterState build() {
    ref.watch(activeOwnerIdentityProvider);
    return const ActivityFilterState();
  }

  void setQuery(String value) => state = state.copyWith(query: value);

  void setDateFilter(ActivityDateFilter filter) =>
      state = state.copyWith(dateFilter: filter);

  void setWalletId(String? walletId) =>
      state = state.copyWith(walletId: () => walletId);

  void setEventKind(String? eventKind) =>
      state = state.copyWith(eventKind: () => eventKind);

  void setCategoryId(String? categoryId) =>
      state = state.copyWith(categoryId: () => categoryId);

  void reset() => state = const ActivityFilterState();
}

/// Chronological group of canonical activity events sharing one Jakarta date.
@immutable
final class ActivityDateGroup {
  const ActivityDateGroup({required this.date, required this.events});

  final JakartaDate date;
  final List<ActivityEvent> events;
}

/// Immutable live data payload rendered by [ActivityScreen].
@immutable
final class ActivityScreenData {
  const ActivityScreenData({
    required this.today,
    required this.groups,
    required this.totalFilteredCount,
    required this.hasAnyLedgerActivity,
    required this.wallets,
    required this.walletsById,
    required this.categories,
    required this.categoriesById,
    required this.availablePeriods,
  });

  final JakartaDate today;
  final List<ActivityDateGroup> groups;
  final int totalFilteredCount;
  final bool hasAnyLedgerActivity;
  final List<WalletRecord> wallets;
  final Map<String, WalletRecord> walletsById;
  final List<CategoryRecord> categories;
  final Map<String, CategoryRecord> categoriesById;
  final List<MonthPeriod> availablePeriods;
}

/// Reactive owner-scoped activity history backed by `activity_events` via
/// [FinancialQueryService].
///
/// Only structural filters replace the SQLite subscriptions. Grouped results
/// retain archived references and SQLite ordering.
final activityHistoryProvider = StreamProvider.autoDispose<ActivityScreenData?>((
  ref,
) {
  final db = ref.watch(ownerDatabaseProvider);
  if (db == null) {
    return Stream.value(null);
  }

  final filter = ref.watch(
    activityFilterProvider.select(
      (state) => (
        dateFilter: state.dateFilter,
        walletId: state.walletId,
        categoryId: state.categoryId,
        eventKind: state.eventKind,
      ),
    ),
  );
  final today = ref.watch(cashFlowClockProvider).todayJakarta();
  final queryService = ref.watch(financialQueryServiceProvider);
  final walletRepo = ref.watch(walletRepositoryProvider);
  final categoryRepo = ref.watch(categoryRepositoryProvider);

  final MonthPeriod? sqlPeriod = switch (filter.dateFilter) {
    ActivityDateAll() => null,
    ActivityDateToday() => today.toMonthPeriod(),
    ActivityDateMonth(:final period) => period,
  };

  return _combineActivityStreams(
    filteredStream: queryService.watchActivityHistory(
      period: sqlPeriod,
      walletId: filter.walletId,
      categoryId: filter.categoryId,
      eventKind: filter.eventKind,
    ),
    allStream: queryService.watchActivityHistory(),
    walletsStream: walletRepo.watchWallets(includeArchived: true),
    categoriesStream: categoryRepo.watchCategories(includeArchived: true),
    combine: (filteredEvents, allEvents, wallets, categories) {
      final walletsById = <String, WalletRecord>{
        for (final w in wallets) w.id: w,
      };
      final categoriesById = <String, CategoryRecord>{
        for (final c in categories) c.id: c,
      };

      final matched = <ActivityEvent>[];

      for (final event in filteredEvents) {
        if (filter.dateFilter is ActivityDateToday) {
          if (JakartaDate.parse(event.occurredOn) != today) {
            continue;
          }
        }
        matched.add(event);
      }

      // Group chronologically preserving stable SQLite order
      // (`occurred_on DESC, occurred_at DESC, source_id ASC`).
      final groups = <ActivityDateGroup>[];
      JakartaDate? currentDate;
      List<ActivityEvent>? currentBucket;
      for (final event in matched) {
        final date = JakartaDate.parse(event.occurredOn);
        if (currentDate != date) {
          currentDate = date;
          currentBucket = <ActivityEvent>[event];
          groups.add(ActivityDateGroup(date: date, events: currentBucket));
        } else {
          currentBucket!.add(event);
        }
      }

      final currentMonth = today.toMonthPeriod();
      final periodSet = <MonthPeriod>{
        currentMonth,
        previousMonthPeriod(currentMonth),
        if (filter.dateFilter case ActivityDateMonth(:final period)) period,
      };
      for (final event in allEvents) {
        periodSet.add(JakartaDate.parse(event.occurredOn).toMonthPeriod());
      }
      final availablePeriods = periodSet.toList()
        ..sort((a, b) => b.compareTo(a));

      // Sort active wallets before archived wallets for clean picker browsing.
      final orderedWallets = [
        ...wallets.where((w) => !w.isArchived),
        ...wallets.where((w) => w.isArchived),
      ];
      final orderedCategories = [
        ...categories.where((c) => !c.isArchived),
        ...categories.where((c) => c.isArchived),
      ];

      return ActivityScreenData(
        today: today,
        groups: groups,
        totalFilteredCount: matched.length,
        hasAnyLedgerActivity: allEvents.isNotEmpty,
        wallets: orderedWallets,
        walletsById: walletsById,
        categories: orderedCategories,
        categoriesById: categoriesById,
        availablePeriods: availablePeriods,
      );
    },
  );
});

/// Filters the current owner's live results as the IME edits the query.
final activitySearchResultsProvider =
    Provider.autoDispose<AsyncValue<ActivityScreenData?>>((ref) {
      final query = ref.watch(
        activityFilterProvider.select(
          (state) => state.query.trim().toLowerCase(),
        ),
      );
      final history = ref.watch(activityHistoryProvider);
      if (query.isEmpty) return history;

      return history.whenData((data) {
        if (data == null) return null;
        final groups = <ActivityDateGroup>[];
        var total = 0;
        for (final group in data.groups) {
          final events = group.events
              .where(
                (event) => _matchesSearchQuery(
                  event: event,
                  query: query,
                  walletsById: data.walletsById,
                  categoriesById: data.categoriesById,
                ),
              )
              .toList(growable: false);
          if (events.isEmpty) continue;
          groups.add(ActivityDateGroup(date: group.date, events: events));
          total += events.length;
        }
        return ActivityScreenData(
          today: data.today,
          groups: groups,
          totalFilteredCount: total,
          hasAnyLedgerActivity: data.hasAnyLedgerActivity,
          wallets: data.wallets,
          walletsById: data.walletsById,
          categories: data.categories,
          categoriesById: data.categoriesById,
          availablePeriods: data.availablePeriods,
        );
      });
    });

bool _matchesSearchQuery({
  required ActivityEvent event,
  required String query,
  required Map<String, WalletRecord> walletsById,
  required Map<String, CategoryRecord> categoriesById,
}) {
  if (event.note.toLowerCase().contains(query)) return true;

  final wallet = walletsById[event.walletId];
  if (wallet != null && wallet.name.toLowerCase().contains(query)) return true;

  if (event.destinationWalletId != null) {
    final dest = walletsById[event.destinationWalletId!];
    if (dest != null && dest.name.toLowerCase().contains(query)) return true;
  }

  if (event.categoryId != null) {
    final category = categoriesById[event.categoryId!];
    if (category != null && category.name.toLowerCase().contains(query)) {
      return true;
    }
  }

  if (event.feeCategoryId != null) {
    final feeCat = categoriesById[event.feeCategoryId!];
    if (feeCat != null && feeCat.name.toLowerCase().contains(query)) {
      return true;
    }
  }

  if (event.eventKind == 'transfer' && 'transfer'.contains(query)) {
    return true;
  }

  return false;
}

Stream<ActivityScreenData> _combineActivityStreams({
  required Stream<List<ActivityEvent>> filteredStream,
  required Stream<List<ActivityEvent>> allStream,
  required Stream<List<WalletRecord>> walletsStream,
  required Stream<List<CategoryRecord>> categoriesStream,
  required ActivityScreenData Function(
    List<ActivityEvent> filteredEvents,
    List<ActivityEvent> allEvents,
    List<WalletRecord> wallets,
    List<CategoryRecord> categories,
  )
  combine,
}) {
  late StreamController<ActivityScreenData> controller;
  final subs = <StreamSubscription<Object?>>[];

  List<ActivityEvent>? filteredEvents;
  List<ActivityEvent>? allEvents;
  List<WalletRecord>? wallets;
  List<CategoryRecord>? categories;

  var hasFiltered = false;
  var hasAll = false;
  var hasWallets = false;
  var hasCategories = false;

  void emitIfReady() {
    if (!hasFiltered ||
        !hasAll ||
        !hasWallets ||
        !hasCategories ||
        controller.isClosed) {
      return;
    }
    try {
      controller.add(
        combine(filteredEvents!, allEvents!, wallets!, categories!),
      );
    } catch (error, stackTrace) {
      if (!controller.isClosed) {
        controller.addError(error, stackTrace);
      }
    }
  }

  void handleError(Object error, StackTrace stackTrace) {
    if (!controller.isClosed) {
      controller.addError(error, stackTrace);
    }
  }

  controller = StreamController<ActivityScreenData>(
    onListen: () {
      subs.addAll([
        filteredStream.listen((value) {
          filteredEvents = value;
          hasFiltered = true;
          emitIfReady();
        }, onError: handleError),
        allStream.listen((value) {
          allEvents = value;
          hasAll = true;
          emitIfReady();
        }, onError: handleError),
        walletsStream.listen((value) {
          wallets = value;
          hasWallets = true;
          emitIfReady();
        }, onError: handleError),
        categoriesStream.listen((value) {
          categories = value;
          hasCategories = true;
          emitIfReady();
        }, onError: handleError),
      ]);
    },
    onCancel: () async {
      final pending = [for (final sub in subs) sub.cancel()];
      subs.clear();
      await Future.wait<void>(pending);
    },
  );
  return controller.stream;
}
