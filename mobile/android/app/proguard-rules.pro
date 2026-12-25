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
