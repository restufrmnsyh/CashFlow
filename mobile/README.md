# CashFlow for Android

This package contains the M1A theme, shared components, Riverpod bootstrap/preferences and GoRouter navigation foundation. Run Flutter commands here with the same-volume Pub cache documented in the [root setup instructions](../README.md#android-development).

Debug builds open an explicitly labelled preview with four placeholder branches. Release/profile builds cannot use the debug session or onboarding fixture; they show an authentication-unavailable page. No backend or financial data is initialized.

Run `flutter pub get --enforce-lockfile`, `dart format --output=none --set-exit-if-changed lib test`, `flutter analyze`, `flutter test`, and `flutter build apk --debug`. The tests cover tokens, appearance persistence, navigation, guards and accessible components. [M1A inventory and limits](../docs/M1A_FOUNDATION.md) · [Milestones](../docs/TASKS.md)
