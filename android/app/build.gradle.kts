import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Alerts (docs/design/alerts-2.3.md): the push library and secure storage
// bring different Tink versions; use one (unifiedpush README).
configurations.all {
    val tink = "com.google.crypto.tink:tink-android:1.23.0"
    resolutionStrategy {
        force(tink)
        dependencySubstitution {
            substitute(module("com.google.crypto.tink:tink")).using(module(tink))
        }
    }
}

// Release signing: loaded from android/key.properties (gitignored). When that
// file is absent (fresh clone / CI without secrets) the release build falls
// back to debug signing so `flutter build` still works.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "com.giladtamam.zigdash"
    compileSdk = 36
    ndkVersion = "27.0.12077973"

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.giladtamam.zigdash"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // Play automatic protection (installer check) requires minSdk >= 24;
        // Play rejected the 1.9.2 bundle at Flutter's default of 21.
        minSdk = 24
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // One app, two builds (docs/design/history-2.7.md, Pro): "play" carries
    // Google Play Billing for ZigDash Pro; "foss" (GitHub, IzzyOnDroid,
    // F-Droid) has no billing library and everything unlocked. Same
    // applicationId and version; the default flavor is set in pubspec.yaml.
    flavorDimensions += "store"
    productFlavors {
        create("play") { dimension = "store" }
        create("foss") { dimension = "store" }
    }

    signingConfigs {
        create("release") {
            val storeFilePath = keystoreProperties["storeFile"] as String?
            if (storeFilePath != null) {
                keyAlias = keystoreProperties["keyAlias"] as String?
                keyPassword = keystoreProperties["keyPassword"] as String?
                storeFile = file(storeFilePath)
                storePassword = keystoreProperties["storePassword"] as String?
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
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

flutter {
    source = "../.."
}

dependencies {
    // Alerts arrive through Google's push with ZigDash as its own UnifiedPush
    // distributor: no Firebase project, no second app (alerts-2.3.md).
    implementation("org.unifiedpush.android:embedded-fcm-distributor:3.1.0")
    // FileProvider for a shared network map picture (3.13.0); named here
    // because it only arrived through other libraries before.
    implementation("androidx.core:core:1.13.1")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
    // ZigDash Pro, Play build only. Play requires Billing Library 8+.
    "playImplementation"("com.android.billingclient:billing-ktx:8.0.0")
    // In-app updates (3.2.3), Play build only: Play offers a newer version inside ZigDash.
    "playImplementation"("com.google.android.play:app-update:2.1.0")
    // A connect link opened before installing (ha-link.md), Play build only.
    "playImplementation"("com.android.installreferrer:installreferrer:2.2")
    // Plain JVM tests of the native side's pure code (src/test).
    testImplementation("junit:junit:4.13.2")
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}
