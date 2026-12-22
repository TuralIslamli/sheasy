plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "az.sheasy.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // D-86: never changes after the first store release.
        applicationId = "az.sheasy.app"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["appName"] = "Sheasy"
    }

    buildTypes {
        // D-103 (mirrors iOS): debug sits next to the store app as «Sheasy Dev».
        // Profile is created by the Flutter plugin from debug before this block,
        // so it keeps az.sheasy.app and «Sheasy», like iOS Profile.
        debug {
            applicationIdSuffix = ".dev"
            manifestPlaceholders["appName"] = "Sheasy Dev"
        }
        release {
            // shortcut: debug keys so `flutter build apk --release` works without secrets;
            // real upload key comes with release-manager before the store release.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}
