# M1 Android implementation screenshots

Captured and visually reviewed on 3 December 2026 from the M1B debug APK on AOSP Android 11/API 30 x86_64, AVD `CashFlow_M0_API_30`, host OpenGLES graphics. These are unedited native `adb exec-out screencap -p` captures, not FigCraft exports or generated mockups.

Display was temporarily set to 390 × 844 physical/logical pixels at 160 dpi, portrait, default 100% text. The original display is 480 × 800 at 240 dpi. The fixture date is 24 November 2026; the Android clock and notification icons are device state. Appearance was selected in the app. Dark captures followed a force-stop/relaunch and the Account screen confirmed the saved Gelap preference.

| Capture | Frozen reference |
|---|---|
| [01 Beranda light](01-beranda-light.png) | `../../exports/main/light/251-beranda.png` |
| [02 Beranda dark](02-beranda-dark.png) | `../../exports/main/dark/251-beranda.png` |
| [03 Anggaran light](03-anggaran-light.png) | `../../exports/main/light/282-anggaran.png` |
| [04 Aktivitas light](04-aktivitas-light.png) | `../../exports/main/light/313-aktivitas.png` |
| [05 Akun light](05-akun-light.png) | `../../exports/main/light/344-pengaturan.png` |
| [06 Quick Add light](06-quick-add-light.png) | `../../exports/pickers/light/1061-tambah-cepat.png` |
| [07 Appearance light](07-appearance-light.png) | `../../exports/pickers/light/1097-pilihan-tampilan.png` |
| [08 Anggaran dark](08-anggaran-dark.png) | `../../exports/main/dark/282-anggaran.png` |
| [09 Aktivitas dark](09-aktivitas-dark.png) | `../../exports/main/dark/313-aktivitas.png` |
| [10 Akun dark](10-akun-dark.png) | `../../exports/main/dark/344-pengaturan.png` |
| [11 Quick Add dark](11-quick-add-dark.png) | `../../exports/pickers/dark/1061-tambah-cepat.png` |
| [12 Appearance dark](12-appearance-dark.png) | `../../exports/pickers/dark/1097-pilihan-tampilan.png` |
| [13 Transfer keyboard](13-transfer-keyboard.png) | Focused development scaffold; keyboard-visible amount input |
| [14 Discard confirmation](14-discard-draft.png) | Dirty Android Back; no financial write |
| [15 Retained draft](15-transfer-retained-draft.png) | Amount retained after Lanjut mengisi, before Cancel/discard |

Review compared layout, amounts, hierarchy, Inter typography, semantic light/dark colors, spacing, icons, borders and clipping against the frozen PNGs. No FigCraft document session was connected, so existing exports and their manifest were the reference. No overflow or clipped amounts were observed in these final default-scale captures. The widget suite separately exercises all four screens at 360/390 logical widths, 100%/200% text and both themes, including scrolling.

Native interaction evidence also confirms keyboard display, keyboard dismissal before dirty Back, the continue-editing branch retaining Rp125.000, and Cancel/discard returning to the originating Aktivitas tab. Keyboard-visible scrolling at 360 pixels/200% text is covered by the widget test; capture 15 has the keyboard closed. All 15 captures were visually inspected. Original display size/density/rotation/text settings and Ikuti sistem appearance were restored after verification; the emulator remains running for review.

Confirmed issues fixed during review: intrinsic vector sizes inside filled icon containers; budget percentage alignment; budget row and Home section spacing; profile height; compact filter visuals with retained 48-pixel touch targets; Quick Add separators; light/dark Android status-bar colors. Wallet card height also adapts to text measurement instead of overflowing when amounts wrap.

## Remaining differences and limits

- Android draws its actual status bar. This AVD configuration exposes no bottom navigation inset; the app navigation therefore begins at y=780 instead of the design's y=756. The design's drawn gesture pill is not duplicated in Flutter. SafeArea follows the operating system on devices that provide that inset.
- Material text metrics, native icon stroke rasterization and small row/section offsets differ by a few pixels. Quick Add uses Material two-line row sizing and a live scrim over Akun; its export is an isolated overlay frame. Appearance includes the required persisted Ikuti sistem choice and an accessible close control, making it taller than the two-choice design reference.
- The warning progress bar uses the existing semantic warning ink, darker than the export's amber bar in light mode and lighter in dark mode. Warning text/state and contrast use the same authored roles. No new palette was introduced.
- Most icons use paths transcribed from frozen SVGs. Missing exported variants (appearance, security, category grid, hidden balance and logout) use Material outlined icons, so their strokes are not identical to the native design.
- Account rows use full inner-width separators; the design indents some separators after their icons. The month selector has content-driven width, and the last wallet is slightly cropped to support the horizontal rail.
- Focused financial forms and future detail/management routes are labelled development scaffolds. There is no functional Save, cloud synchronization or real account. Activity displays the reference's representative subset, not a complete ledger.

This is a reviewed implementation comparison, not a pixel-diff or pixel-perfect claim. Physical-device TalkBack, newer-API predictive Back and release/performance acceptance remain later gates. The emulator emitted EGL “Success” diagnostics during startup; rendering and the recorded interaction checks succeeded.

APK SHA-256: `320501986adf442dc274636d5443ad1cf1b21dcb31be7539583fd2393a688a0e` (198,862,521 bytes). Frozen design SHA-256 remains `2ed6c73c6e38c0543cdecae954c6bc9dc91b6db62afe67a53d74bc131b0d91a6`. See [M1B inventory](../../../docs/M1B_IMPLEMENTATION.md) and [executed verification](../../../docs/TASKS.md).
