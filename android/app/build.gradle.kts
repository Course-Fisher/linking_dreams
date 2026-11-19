import java.io.FileInputStream
import java.util.Properties

// Release signing material. Kept out of the repo (see .gitignore): create
// `android/key.properties` with storeFile/storePassword/keyAlias/keyPassword
// pointing at your upload keystore. Absent — on a fresh clone or in CI without
// the secret — the release build falls back to the debug key so
// `flutter run --release` still works locally; that build is NOT publishable.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties().apply {
    if (keystorePropertiesFile.exists()) {
        FileInputStream(keystorePropertiesFile).use { load(it) }
    }
}
val hasReleaseKeystore = keystorePropertiesFile.exists()

// Debug signing material. Android's stock ~/.android/debug.keystore is shared by
// every app on the machine, and Google enforces ONE registration per
// (package name, SHA-1) pair across ALL Cloud projects — so that fingerprint,
// paired with com.coursefisher.app, was already claimed by a project we no
// longer control. Google Sign-In then fails on every locally-installed build
// with "[28444] Developer console is not set up correctly", and the console
// refuses to register the pair again ("package name and fingerprint are already
// in use"). This project-local key sidesteps that: its fingerprint is unique to
// this repo, so it registers cleanly.
//
// It is committed on purpose. A debug key carries no security value (Android's
// own ships worldwide with the password "android"), and keeping it in the repo
// is what holds the fingerprint — and therefore the OAuth registration — stable
// across machines and clean clones. Never sign a release with it; Play rejects
// debug-signed uploads anyway.
val devKeystoreFile = rootProject.file("dev-debug.keystore")
val hasDevKeystore = devKeystoreFile.exists()

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    id("com.google.firebase.crashlytics")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.coursefisher.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.coursefisher.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        // Overrides the stock debug key for BOTH the debug build type and the
        // keyless-release fallback below, so every locally-installed build is
        // signed with the fingerprint registered in Google Cloud.
        if (hasDevKeystore) {
            getByName("debug") {
                storeFile = devKeystoreFile
                storePassword = "android"
                keyAlias = "coursefisher-dev"
                keyPassword = "android"
            }
        } else {
            logger.warn(
                "WARNING: android/dev-debug.keystore not found — falling back " +
                    "to the stock debug key. Google Sign-In will fail with " +
                    "[28444] on this build; see scripts/dev_signing_sha1.sh.",
            )
        }

        create("release") {
            if (hasReleaseKeystore) {
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else {
                // Local convenience only — Play rejects a debug-signed upload.
                logger.warn(
                    "WARNING: android/key.properties not found — signing the " +
                        "release build with the DEBUG key. This artifact " +
                        "cannot be uploaded to Play.",
                )
                signingConfigs.getByName("debug")
            }

            // AGP 9 shrinks release builds by default; make it explicit and feed
            // R8 the keep rules the eSewa SDK + OkHttp need (see proguard-rules.pro),
            // otherwise R8 full mode fails on their optional/absent references.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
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
