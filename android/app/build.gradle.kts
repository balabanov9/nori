import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "org.flozvpn.flozvpn_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "org.nori.app"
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
        ndk {
            abiFilters += listOf("arm64-v8a")
        }
    }

    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }

    val keystoreProps = Properties()
    val keystorePropsFile = listOf(
        rootProject.file("key.properties"),
        file("${System.getProperty("user.home")}/.nori-signing/key.properties"),
    ).firstOrNull { it.exists() }
    if (keystorePropsFile != null) {
        FileInputStream(keystorePropsFile).use { keystoreProps.load(it) }
    }
    val releaseStorePath = System.getenv("NORI_STORE_FILE") ?: keystoreProps.getProperty("storeFile")
    val releaseStorePass = System.getenv("NORI_STORE_PASSWORD") ?: keystoreProps.getProperty("storePassword")
    val releaseKeyAlias = System.getenv("NORI_KEY_ALIAS") ?: keystoreProps.getProperty("keyAlias")
    val releaseKeyPass = System.getenv("NORI_KEY_PASSWORD") ?: keystoreProps.getProperty("keyPassword")
    val hasReleaseSigning = !releaseStorePath.isNullOrBlank() &&
        file(releaseStorePath).exists() &&
        !releaseStorePass.isNullOrBlank() &&
        !releaseKeyAlias.isNullOrBlank() &&
        !releaseKeyPass.isNullOrBlank()

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = file(releaseStorePath!!)
                storePassword = releaseStorePass
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPass
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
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

dependencies {
    implementation(platform("com.google.firebase:firebase-bom:35.3.0"))
    implementation("com.google.firebase:firebase-messaging")
}

// Activate Google Services automatically once android/app/google-services.json is placed.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}
