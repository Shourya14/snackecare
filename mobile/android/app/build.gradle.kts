plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Firebase is initialized with the generated Dart FirebaseOptions. Apply the
// Google Services plugin only when a private, app-specific JSON config is supplied.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}

android {
    namespace = "com.example.snakecare_mobile"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.snakecare_mobile"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            val storePath = System.getenv("SNAKECARE_RELEASE_STORE_FILE")
            val storePass = System.getenv("SNAKECARE_RELEASE_STORE_PASSWORD")
            val keyAliasValue = System.getenv("SNAKECARE_RELEASE_KEY_ALIAS")
            val keyPass = System.getenv("SNAKECARE_RELEASE_KEY_PASSWORD")
            if (!storePath.isNullOrBlank()) storeFile = file(storePath)
            if (!storePass.isNullOrBlank()) storePassword = storePass
            if (!keyAliasValue.isNullOrBlank()) keyAlias = keyAliasValue
            if (!keyPass.isNullOrBlank()) keyPassword = keyPass
        }
    }

    buildTypes {
        release {
            val signingValues = listOf(
                System.getenv("SNAKECARE_RELEASE_STORE_FILE"),
                System.getenv("SNAKECARE_RELEASE_STORE_PASSWORD"),
                System.getenv("SNAKECARE_RELEASE_KEY_ALIAS"),
                System.getenv("SNAKECARE_RELEASE_KEY_PASSWORD"),
            )
            val releaseRequested = gradle.startParameter.taskNames.any {
                it.contains("release", ignoreCase = true)
            }
            if (signingValues.any { it.isNullOrBlank() }) {
                if (releaseRequested) {
                    throw GradleException(
                        "Release signing is not configured. Set SNAKECARE_RELEASE_STORE_FILE, " +
                            "SNAKECARE_RELEASE_STORE_PASSWORD, SNAKECARE_RELEASE_KEY_ALIAS, and " +
                            "SNAKECARE_RELEASE_KEY_PASSWORD. Debug signing is never used for release builds."
                    )
                }
            } else {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }
}

tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile>().configureEach {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

flutter {
    source = "../.."
}
