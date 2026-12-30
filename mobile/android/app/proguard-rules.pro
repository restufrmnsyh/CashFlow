# CashFlow Android R8 / ProGuard keep rules.
# Flutter embedding, JNI / jni_flutter, and Tink consumer rules are merged
# automatically from their respective Gradle plugins and AARs.

# Keep CashFlow Android application entry points.
-keep class com.restufrmnsyh.cashflow.** { *; }

# flutter_secure_storage resolves cipher algorithm enums by name via Enum.valueOf
# over the Flutter MethodChannel; keep enum constants and cipher classes intact.
-keepclassmembers enum com.it_nomads.fluttersecurestorage.ciphers.** {
    public static **[] values();
    public static ** valueOf(java.lang.String);
}
-keep class com.it_nomads.fluttersecurestorage.** { *; }

# app_links handles Android PKCE auth-callback deep links via plugin registration.
-keep class com.llfbandit.app_links.** { *; }

# Keep Google ML Kit on-device OCR and Firebase ComponentRegistrar DI graph
# intact under AGP 9 / R8 full mode (prevents null SharedPrefManager in zzmj
# and unsatisfied ComponentRegistrar dependencies in MlKitInitProvider).
-keep class * implements com.google.firebase.components.ComponentRegistrar { *; }
-keep class com.google.firebase.components.** { *; }
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_common.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_common.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_text_common.** { *; }
-keep class com.google.android.libraries.vision.visionkit.** { *; }
-dontwarn com.google.mlkit.**
-dontwarn com.google.android.libraries.vision.visionkit.**
