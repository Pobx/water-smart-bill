import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keyPropertiesFile = rootProject.file("key.properties")
val keyProperties = Properties().apply {
    if (keyPropertiesFile.exists()) {
        keyPropertiesFile.inputStream().use { load(it) }
    }
}
val allowDebugReleaseSigning =
    providers.gradleProperty("allowDebugReleaseSigning")
        .map { it.equals("true", ignoreCase = true) }
        .getOrElse(false)
val releaseStoreFilePath = keyProperties.getProperty("storeFile")?.trim().orEmpty()
val releaseStoreFile = if (releaseStoreFilePath.isNotEmpty()) rootProject.file(releaseStoreFilePath) else null
val hasReleaseSigning =
    releaseStoreFile != null &&
        releaseStoreFile.exists() &&
        !keyProperties.getProperty("storePassword").isNullOrBlank() &&
        !keyProperties.getProperty("keyAlias").isNullOrBlank() &&
        !keyProperties.getProperty("keyPassword").isNullOrBlank()

android {
    namespace = "th.go.watersmartbill.app"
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
        applicationId = "th.go.watersmartbill.app"
        minSdk = 29
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["appAuthRedirectScheme"] = "th.go.watersmartbill"
    }

    flavorDimensions += "env"
    productFlavors {
        create("prod") {
            dimension = "env"
            resValue("string", "app_name", "Water Smart Bill")
        }
        create("local") {
            dimension = "env"
            applicationIdSuffix = ".local"
            resValue("string", "app_name", "WSB Local")
        }
    }

    signingConfigs {
        create("release") {
            val storeFilePath = keyProperties.getProperty("storeFile")
            if (!storeFilePath.isNullOrBlank()) {
                storeFile = rootProject.file(storeFilePath)
                storePassword = keyProperties.getProperty("storePassword")
                keyAlias = keyProperties.getProperty("keyAlias")
                keyPassword = keyProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = when {
                hasReleaseSigning -> signingConfigs.getByName("release")
                allowDebugReleaseSigning -> signingConfigs.getByName("debug")
                else -> null
            }
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

gradle.taskGraph.whenReady {
    val hasReleaseTask = allTasks.any { task ->
        task.project == project &&
            task.name.contains("Release", ignoreCase = true) &&
            !task.name.contains("Test", ignoreCase = true)
    }
    if (hasReleaseTask && !hasReleaseSigning && !allowDebugReleaseSigning) {
        throw GradleException(
            "Release signing is not configured: missing or incomplete " +
                "${keyPropertiesFile.path} (or keystore file). " +
                "Provide a valid key.properties with storeFile/storePassword/keyAlias/keyPassword, " +
                "or pass -PallowDebugReleaseSigning=true explicitly for local testing only.",
        )
    }
}

flutter {
    source = "../.."
}
