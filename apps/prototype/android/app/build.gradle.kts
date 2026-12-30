plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The commit an APK was built from, "-dirty" when the tree had other changes
// and "unknown" outside a Git repository.
val sourceCommit: String =
    providers.exec {
        workingDir = rootDir
        commandLine("git", "describe", "--always", "--abbrev=40", "--exclude=*", "--dirty")
        isIgnoreExitValue = true
    }.standardOutput.asText.get().trim().ifEmpty { "unknown" }

android {
    namespace = "ir.example.dse_prototype"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "ir.example.dse_prototype"
        // Android 7.0: the oldest version this engine supports.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["sourceCommit"] = sourceCommit
    }

    packaging {
        // Compress native libraries so one APK for both ARM ABIs stays under 20 MB.
        // The cost: Android unpacks them at install, so the installed app is larger.
        jniLibs.useLegacyPackaging = true
    }

    buildTypes {
        release {
            // Prototype only: signed with the local debug key. A real release needs its
            // own key, kept outside this repository.
            signingConfig = signingConfigs.getByName("debug")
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
