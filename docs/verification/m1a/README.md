# M1A Android verification — 3 December 2026

Captured from the actual debug APK on `CashFlow_M0_API_30`, AOSP Android 11 x86_64, emulator-5584. Native capture size is 480 × 800 at 240 dpi (320 logical-pixel width), system text scale 100%. Separate widget tests check 360/390 widths at 200% text. These are foundation placeholders, not completed M1B visual comparisons.

| Capture | Reviewed behavior |
|---|---|
| [01-home-light.png](01-home-light.png) | Light tokens, local Inter, selected Beranda, five equal targets |
| [02-budget-light.png](02-budget-light.png) | Anggaran branch and secondary action |
| [03-activity-light.png](03-activity-light.png) | Aktivitas branch |
| [04-account-light.png](04-account-light.png) | Akun, selection field and text action |
| [05-quick-add-light.png](05-quick-add-light.png) | Three choices in a modal above Akun |
| [06-account-dark.png](06-account-dark.png) | Dark surface/ink/action roles and saved appearance selection |
| [07-quick-add-dark.png](07-quick-add-dark.png) | Dark semantic income/expense/brand roles and modal contrast |
| [08-home-dark-restart.png](08-home-dark-restart.png) | Dark appearance retained after app force-stop/relaunch |

All eight final captures were visually inspected without observed overflow, clipping or alignment defects. UI Automator confirmed five clickable navigation labels and Akun still selected after Android Back dismissed Quick Add. The app was restarted and its appearance selector still reported Gelap. System appearance and the emulator's original rotation settings were restored after capture.

Capture initially encountered an orientation change; incorrect intermediate captures were replaced using current UI labels and a temporary portrait lock. Screenshot review does not establish TalkBack traversal, predictive Back, release performance or physical-device acceptance. The emulator emitted EGL diagnostics and skipped-frame messages during startup; no benchmark is claimed. See [TASKS](../../TASKS.md) for command results and artifact checksum.
