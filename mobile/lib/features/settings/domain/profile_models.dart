import 'package:flutter/foundation.dart';

import '../../../core/constants/cashflow_constants.dart';
import '../../../core/utils/jakarta_date.dart';
import '../../wallets/domain/wallet_models.dart';

/// Immutable domain representation of an owner's profile row with its current
/// local revision metadata.
@immutable
final class ProfileRecord {
  const ProfileRecord({
    required this.id,
    required this.userId,
    required this.displayName,
    required this.currency,
    required this.accountingTimezone,
    required this.appearance,
    required this.onboardingCompletedAt,
    required this.createdAt,
    required this.updatedAt,
    required this.deletedAt,
    required this.version,
    required this.localRevision,
  });

  final String id;
  final String userId;
  final String displayName;
  final String currency;
  final String accountingTimezone;
  final String appearance;
  final int? onboardingCompletedAt;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final int version;
  final int localRevision;

  bool get isOnboardingCompleted => onboardingCompletedAt != null;
}

@immutable
final class CreateProfileCommand {
  const CreateProfileCommand({
    required this.operationId,
    this.profileId,
    required this.displayName,
    this.currency = kCurrencyCodeIdr,
    this.accountingTimezone = kAccountingTimezone,
    this.appearance = ProfileAppearanceValues.light,
  });

  final String operationId;
  final String? profileId;
  final String displayName;
  final String currency;
  final String accountingTimezone;
  final String appearance;
}

@immutable
final class UpdateProfileCommand {
  const UpdateProfileCommand({
    required this.operationId,
    required this.expectedLocalRevision,
    required this.displayName,
    required this.appearance,
  });

  final String operationId;
  final int expectedLocalRevision;
  final String displayName;
  final String appearance;
}

/// Optional first-wallet payload for atomic multi-root onboarding completion.
@immutable
final class OnboardingFirstWalletInput {
  const OnboardingFirstWalletInput({
    required this.walletOperationId,
    this.walletId,
    required this.name,
    required this.type,
    this.initialBalance = 0,
    this.openedOn,
    required this.iconKey,
    required this.colorKey,
  });

  final String walletOperationId;
  final String? walletId;
  final String name;
  final String type;
  final int initialBalance;
  final JakartaDate? openedOn;
  final String iconKey;
  final String colorKey;
}

@immutable
final class CompleteOnboardingCommand {
  const CompleteOnboardingCommand({
    required this.operationId,
    required this.expectedLocalRevision,
    this.firstWallet,
  });

  final String operationId;
  final int expectedLocalRevision;

  /// When supplied, creates the first wallet and completes profile onboarding
  /// in the same atomic transaction with an outbox dependency from profile
  /// completion to wallet creation.
  final OnboardingFirstWalletInput? firstWallet;
}

/// Single-transaction multi-root onboarding command (M5C.3).
///
/// Atomically creates the owner's first active wallet and completes their
/// profile (`onboarding_completed_at`) inside one SQLite transaction with a
/// durable `outbox_dependencies` edge from the profile operation to the wallet
/// creation operation. Never writes an incomplete profile draft beforehand and
/// never marks `sync_checkpoints.initialized = true`.
@immutable
final class CompleteInitialOnboardingCommand {
  const CompleteInitialOnboardingCommand({
    required this.profileOperationId,
    required this.walletOperationId,
    this.profileId,
    this.walletId,
    required this.displayName,
    this.currency = kCurrencyCodeIdr,
    this.accountingTimezone = kAccountingTimezone,
    this.appearance = ProfileAppearanceValues.light,
    required this.walletName,
    required this.walletType,
    this.initialBalance = 0,
    this.openedOn,
    required this.iconKey,
    required this.colorKey,
  });

  final String profileOperationId;
  final String walletOperationId;
  final String? profileId;
  final String? walletId;
  final String displayName;
  final String currency;
  final String accountingTimezone;
  final String appearance;
  final String walletName;
  final String walletType;
  final int initialBalance;
  final JakartaDate? openedOn;
  final String iconKey;
  final String colorKey;
}

/// Result of [ProfileRepository.completeInitialOnboarding].
@immutable
final class CompletedOnboardingResult {
  const CompletedOnboardingResult({
    required this.profile,
    required this.wallet,
    this.alreadyCompleted = false,
  });

  final ProfileRecord profile;
  final WalletRecord wallet;
  final bool alreadyCompleted;
}
