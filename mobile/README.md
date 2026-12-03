# CashFlow for Android

M1 is complete: semantic themes, bundled Inter, reusable controls/financial components, four main screens, persistent appearance and GoRouter navigation with guarded Quick Add previews. Run Flutter commands here with the same-volume Pub cache in the [root setup instructions](../README.md#android-development).

Debug builds render deterministic Indonesian integer-IDR sample data. About exposes representative debug UI scenarios. Release/profile policies disable that data and show authentication as unavailable. Financial form Save is disabled; management/detail destinations are explicitly marked for later milestones. No database, financial writes, authentication or cloud synchronization is implemented.

Run `flutter pub get --enforce-lockfile`, `dart format --output=none --set-exit-if-changed lib test`, `flutter analyze`, `flutter test`, and `flutter build apk --debug --no-pub`. The current 51 tests and Android API 30 build/launch pass. [M1B inventory and limits](../docs/M1B_IMPLEMENTATION.md) · [Reviewed screenshots](../design/implementation/m1/README.md) · [Milestones](../docs/TASKS.md)
