import java.io.FileInputStream
import java.util.Properties
import org.gradle.api.GradleException

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties().apply {
    if (keystorePropertiesFile.isFile) {
        FileInputStream(keystorePropertiesFile).use { load(it) }
    }
}

val releaseStoreFileProp = keystoreProperties.getProperty("storeFile")?.trim().orEmpty()
val releaseStorePasswordProp = keystoreProperties.getProperty("storePassword")?.trim().orEmpty()
val releaseKeyAliasProp = keystoreProperties.getProperty("keyAlias")?.trim().orEmpty()
val releaseKeyPasswordProp = keystoreProperties.getProperty("keyPassword")?.trim().orEmpty()

val releaseStoreFile = if (releaseStoreFileProp.isNotEmpty()) {
    rootProject.file(releaseStoreFileProp)
} else {
    null
}

val releaseSigningError: String? = when {
    !keystorePropertiesFile.isFile ->
        "Missing release signing configuration at mobile/android/key.properties. " +
            "Copy mobile/android/key.properties.example to mobile/android/key.properties " +
            "and configure your release upload keystore before running a release build."
    releaseStoreFileProp.isEmpty() ||
        releaseStorePasswordProp.isEmpty() ||
        releaseKeyAliasProp.isEmpty() ||
        releaseKeyPasswordProp.isEmpty() ->
        "Incomplete release signing configuration in mobile/android/key.properties. " +
            "Required keys: storeFile, storePassword, keyAlias, keyPassword " +
            "(see mobile/android/key.properties.example)."
    releaseStorePasswordProp.startsWith("REPLACE_WITH_") ||
        releaseKeyPasswordProp.startsWith("REPLACE_WITH_") ->
        "Placeholder values detected in mobile/android/key.properties. " +
            "Replace template placeholders with your real upload keystore credentials " +
            "(see mobile/android/key.properties.example)."
    releaseStoreFile == null || !releaseStoreFile.isFile ->
        "Release keystore file not found at '${releaseStoreFile?.path ?: releaseStoreFileProp}'. " +
            "Update storeFile in mobile/android/key.properties (see mobile/android/key.properties.example)."
    else -> null
}

android {
    namespace = "com.restufrmnsyh.cashflow"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.restufrmnsyh.cashflow"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (releaseSigningError == null) {
            create("release") {
                storeFile = releaseStoreFile
                storePassword = releaseStorePasswordProp
                keyAlias = releaseKeyAliasProp
                keyPassword = releaseKeyPasswordProp
            }
        }
    }

    buildTypes {
        release {
            // Never fall back to debug signing; release tasks fail closed if key.properties is absent.
            signingConfig = if (releaseSigningError == null) {
                signingConfigs.getByName("release")
            } else {
                null
            }
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

gradle.taskGraph.whenReady {
    val requestsReleaseTask = allTasks.any { task ->
        task.project.path == project.path &&
            Regex("^(assemble|bundle|package|sign|validateSigning).*Release$")
                .matches(task.name)
    }
    if (requestsReleaseTask && releaseSigningError != null) {
        throw GradleException(releaseSigningError)
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    // Bundled on-device Latin OCR (100% offline, zero API key, zero cloud upload).
    implementation("com.google.mlkit:text-recognition:16.0.1")
}
