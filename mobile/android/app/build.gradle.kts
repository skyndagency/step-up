import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Clé de publication de l'organisation : android/key.properties (jamais dans le dépôt). Sans elle, l'APK ne sert qu'aux essais.
val cle = Properties().apply { rootProject.file("key.properties").takeIf { it.exists() }?.inputStream()?.use { load(it) } }

android {
    namespace = "org.oyobiso.stepup"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "org.oyobiso.stepup"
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

    if (!cle.isEmpty) signingConfigs.create("publication") {
        storeFile = rootProject.file(cle.getProperty("storeFile"))
        storePassword = cle.getProperty("storePassword")
        keyAlias = cle.getProperty("keyAlias")
        keyPassword = cle.getProperty("keyPassword")
    }

    // Fichier d'installation partagé directement (hors Play Store) : --android-project-arg=paquetLeger=true le rend deux fois plus léger à télécharger.
    packaging { jniLibs.useLegacyPackaging = project.findProperty("paquetLeger") == "true" }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (cle.isEmpty) "debug" else "publication")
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
