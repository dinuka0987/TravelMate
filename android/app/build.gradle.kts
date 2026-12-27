import java.util.Properties
import java.util.Base64

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val mapsSecrets = Properties()
val mapsSecretsFile = rootProject.file("maps-secrets.properties")
if (mapsSecretsFile.exists()) mapsSecretsFile.inputStream().use { mapsSecrets.load(it) }
val mapsApiKey = mapsSecrets.getProperty("MAPS_API_KEY", "").trim()
val googleMapsEnabled = (project.findProperty("dart-defines") as String? ?: "")
    .split(",").filter { it.isNotEmpty() }.any {
        String(Base64.getDecoder().decode(it), Charsets.UTF_8) == "GOOGLE_MAPS_ENABLED=true"
    }
if (googleMapsEnabled && mapsApiKey.isEmpty()) {
    throw GradleException("Google Maps is enabled but MAPS_API_KEY is missing from android/maps-secrets.properties.")
}

val flutterPlatformAbis = mapOf(
    "android-arm" to "armeabi-v7a",
    "android-arm64" to "arm64-v8a",
    "android-x64" to "x86_64",
)
val requestedFlutterAbis = providers.gradleProperty("target-platform").orNull
    ?.split(",")
    ?.map { platform ->
        flutterPlatformAbis[platform]
            ?: throw GradleException("Unsupported Flutter target platform: $platform")
    }
val splitPerAbi = providers.gradleProperty("split-per-abi").orNull?.toBoolean() == true

android {
    namespace = "com.example.travelmate"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.travelmate"
        manifestPlaceholders["MAPS_API_KEY"] = mapsApiKey
        // Match every packaged native library to the Flutter engine ABIs. A
        // device-specific flutter run APK must not advertise other architectures
        // just because a plugin supplies native libraries for those architectures.
        // Let Flutter configure ABI splits when --split-per-abi is requested.
        if (!splitPerAbi && requestedFlutterAbis != null) {
            ndk {
                abiFilters.clear()
                abiFilters.addAll(requestedFlutterAbis)
            }
        }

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

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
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
