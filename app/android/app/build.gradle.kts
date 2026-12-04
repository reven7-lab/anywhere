import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "dev.anywhere.anywhere"
    compileSdk = 36
    ndkVersion = "27.2.12479018"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "dev.anywhere.anywhere"
        minSdk = 26
        targetSdk = 35
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Release signing comes from android/key.properties (kept out of git).
    // Fail closed if missing unless -PallowDebugReleaseSigning=true is explicitly passed.
    val keyProperties = Properties().apply {
        rootProject.file("key.properties").takeIf { it.exists() }?.inputStream()?.use(::load)
    }
    val allowDebugReleaseSigning =
        (project.findProperty("allowDebugReleaseSigning") as? String)?.toBoolean() == true
    val releaseSigning = if (keyProperties.isEmpty) null else signingConfigs.create("release") {
        storeFile = file(keyProperties.getProperty("storeFile"))
        storePassword = keyProperties.getProperty("storePassword")
        keyAlias = keyProperties.getProperty("keyAlias")
        keyPassword = keyProperties.getProperty("keyPassword")
    }

    buildTypes {
        release {
            if (releaseSigning != null) {
                signingConfig = releaseSigning
            } else if (allowDebugReleaseSigning) {
                signingConfig = signingConfigs.getByName("debug")
            } else {
                // Only fail when a release build task is actually being executed.
                gradle.taskGraph.whenReady {
                    val runningRelease = allTasks.any { it.name.contains("Release", ignoreCase = false) }
                    if (runningRelease) {
                        throw GradleException(
                            "Missing android/key.properties for release signing. " +
                                "Provide android/key.properties or pass -PallowDebugReleaseSigning=true for local unsigned testing."
                        )
                    }
                }
            }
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
    implementation("androidx.core:core-ktx:1.15.0")
    implementation("androidx.biometric:biometric:1.1.0")
}
