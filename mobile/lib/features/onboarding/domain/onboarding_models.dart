import 'package:flutter/foundation.dart';

import '../../../core/config/onboarding_bootstrap_policy.dart';
import '../../../core/constants/cashflow_constants.dart';
import '../../../core/database/owner_identity.dart';
import '../../../core/errors/financial_failure.dart';
import '../../auth/domain/auth_failure.dart';
import '../../settings/domain/profile_models.dart';

/// Distinct ownership & bootstrap readiness stages after authentication.
///
/// Explicitly separates:
/// - Authentication/session readiness (`AuthController`),
/// - Owner SQLite readiness (`loading`, `storageFailure`),
/// - Cloud bootstrap readiness (`cloudBootstrapComplete`, always `false` in M5C),
/// - Isolated local-only onboarding authorization (`authorizedOnboarding`),
/// - Local onboarding completion (`onboardingJustCompleted`, `ready`).
enum OwnerBootstrapStatus {
  /// No active real-account owner session (signed out, recovery, or debug preview).
  idle,

  /// Inspecting owner SQLite DB and/or verifying read-only remote cloud footprint.
  loading,

  /// Fail-closed block: cannot enter onboarding or financial shell without M6B
  /// initial cloud replay, valid authorization, or successful remote probe.
  bootstrapBlocked,

  /// Explicitly authorized local/staging fixture with verified empty remote
  /// cloud footprint; may complete local-only onboarding (cloud sync inactive).
  authorizedOnboarding,

  /// Atomic local onboarding just committed in this session; displaying `#1430`
  /// completion summary until the user taps "Buka beranda".
  onboardingJustCompleted,

  /// Owner local store is initialized and ready to enter the financial shell.
  ready,

  /// Fatal local SQLite inspection failure requiring explicit retry.
  storageFailure,
}

/// Summary of the committed first wallet & profile shown on `#1430`.
@immutable
final class OnboardingCompletionSummary {
  const OnboardingCompletionSummary({
    required this.displayName,
    required this.walletId,
    required this.walletName,
    required this.walletType,
    required this.initialBalance,
  });

  final String displayName;
  final String walletId;
  final String walletName;
  final String walletType;
  final int initialBalance;
}

/// Authoritative M5C ownership & bootstrap state for the active owner.
@immutable
final class OwnerBootstrapState {
  const OwnerBootstrapState({
    required this.status,
    this.owner,
    this.localOnboardingComplete = false,
    this.cloudBootstrapComplete = false,
    this.isOfflineReturningOwner = false,
    this.blockReason,
    this.detectedRemoteTables = const <String>[],
    this.authorizationNote,
    this.existingIncompleteProfile,
    this.completedSummary,
    this.authFailure,
    this.storageFailure,
  });

  const OwnerBootstrapState.idle() : this(status: OwnerBootstrapStatus.idle);

  final OwnerBootstrapStatus status;
  final OwnerIdentity? owner;

  /// True only when owner SQLite holds a completed profile + active wallet
  /// (or an explicitly initialized returning-owner test fixture).
  final bool localOnboardingComplete;

  /// True ONLY when `sync_checkpoints.initialized == true` (M6B cloud replay).
  /// Always `false` for M5C local-only onboarding.
  final bool cloudBootstrapComplete;

  final bool isOfflineReturningOwner;
  final BootstrapBlockReason? blockReason;
  final List<String> detectedRemoteTables;
  final String? authorizationNote;
  final ProfileRecord? existingIncompleteProfile;
  final OnboardingCompletionSummary? completedSummary;
  final AuthFailure? authFailure;
  final CashFlowFailure? storageFailure;

  OwnerBootstrapState copyWith({
    OwnerBootstrapStatus? status,
    OwnerIdentity? owner,
    bool? localOnboardingComplete,
    bool? cloudBootstrapComplete,
    bool? isOfflineReturningOwner,
    Object? blockReason = _sentinel,
    List<String>? detectedRemoteTables,
    Object? authorizationNote = _sentinel,
    Object? existingIncompleteProfile = _sentinel,
    Object? completedSummary = _sentinel,
    Object? authFailure = _sentinel,
    Object? storageFailure = _sentinel,
  }) => OwnerBootstrapState(
    status: status ?? this.status,
    owner: owner ?? this.owner,
    localOnboardingComplete:
        localOnboardingComplete ?? this.localOnboardingComplete,
    cloudBootstrapComplete:
        cloudBootstrapComplete ?? this.cloudBootstrapComplete,
    isOfflineReturningOwner:
        isOfflineReturningOwner ?? this.isOfflineReturningOwner,
    blockReason: identical(blockReason, _sentinel)
        ? this.blockReason
        : blockReason as BootstrapBlockReason?,
    detectedRemoteTables: detectedRemoteTables ?? this.detectedRemoteTables,
    authorizationNote: identical(authorizationNote, _sentinel)
        ? this.authorizationNote
        : authorizationNote as String?,
    existingIncompleteProfile: identical(existingIncompleteProfile, _sentinel)
        ? this.existingIncompleteProfile
        : existingIncompleteProfile as ProfileRecord?,
    completedSummary: identical(completedSummary, _sentinel)
        ? this.completedSummary
        : completedSummary as OnboardingCompletionSummary?,
    authFailure: identical(authFailure, _sentinel)
        ? this.authFailure
        : authFailure as AuthFailure?,
    storageFailure: identical(storageFailure, _sentinel)
        ? this.storageFailure
        : storageFailure as CashFlowFailure?,
  );
}

const Object _sentinel = Object();

/// Transient in-memory onboarding draft across `/onboarding/profile` and
/// `/onboarding/wallet`.
///
/// Never persisted to SQLite until the final atomic commit on "Buat dompet".
/// Automatically cleared on logout, account switch, or onboarding completion.
@immutable
final class OnboardingDraft {
  const OnboardingDraft({
    this.displayName = '',
    this.walletType = WalletTypeValues.cash,
    this.walletName = '',
    this.initialBalanceInput = '0',
    this.profileOperationId,
    this.walletOperationId,
    this.profileId,
    this.walletId,
  });

  final String displayName;
  final String walletType;
  final String walletName;
  final String initialBalanceInput;

  /// Stable command IDs reused on identical retry and regenerated on edit.
  final String? profileOperationId;
  final String? walletOperationId;
  final String? profileId;
  final String? walletId;

  bool get hasUserEdits =>
      displayName.trim().isNotEmpty ||
      walletName.trim().isNotEmpty ||
      (initialBalanceInput.trim().isNotEmpty &&
          initialBalanceInput.trim() != '0') ||
      walletType != WalletTypeValues.cash;

  OnboardingDraft copyWith({
    String? displayName,
    String? walletType,
    String? walletName,
    String? initialBalanceInput,
    Object? profileOperationId = _sentinel,
    Object? walletOperationId = _sentinel,
    Object? profileId = _sentinel,
    Object? walletId = _sentinel,
  }) => OnboardingDraft(
    displayName: displayName ?? this.displayName,
    walletType: walletType ?? this.walletType,
    walletName: walletName ?? this.walletName,
    initialBalanceInput: initialBalanceInput ?? this.initialBalanceInput,
    profileOperationId: identical(profileOperationId, _sentinel)
        ? this.profileOperationId
        : profileOperationId as String?,
    walletOperationId: identical(walletOperationId, _sentinel)
        ? this.walletOperationId
        : walletOperationId as String?,
    profileId: identical(profileId, _sentinel)
        ? this.profileId
        : profileId as String?,
    walletId: identical(walletId, _sentinel)
        ? this.walletId
        : walletId as String?,
  );
}

/// Canonical icon key mapping for onboarding first-wallet types matching `#1422`
/// and `DATABASE_SCHEMA.md`.
String defaultIconKeyForWalletType(String type) => switch (type) {
  WalletTypeValues.bank => WalletIconKeyValues.bank,
  WalletTypeValues.ewallet => WalletIconKeyValues.wallet,
  _ => WalletIconKeyValues.cash,
};

/// Canonical color key mapping for onboarding first-wallet types.
String defaultColorKeyForWalletType(String type) => switch (type) {
  WalletTypeValues.bank => ColorKeyValues.indigo,
  WalletTypeValues.ewallet => ColorKeyValues.indigo,
  _ => ColorKeyValues.green,
};
