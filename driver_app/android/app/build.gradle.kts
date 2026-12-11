plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}

android {
    namespace = "com.snakecare.driver"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.snakecare.driver"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            val storePath = System.getenv("SNAKECARE_RELEASE_STORE_FILE")
            val storePass = System.getenv("SNAKECARE_RELEASE_STORE_PASSWORD")
            val aliasValue = System.getenv("SNAKECARE_RELEASE_KEY_ALIAS")
            val keyPass = System.getenv("SNAKECARE_RELEASE_KEY_PASSWORD")
            if (!storePath.isNullOrBlank()) storeFile = file(storePath)
            if (!storePass.isNullOrBlank()) storePassword = storePass
            if (!aliasValue.isNullOrBlank()) keyAlias = aliasValue
            if (!keyPass.isNullOrBlank()) keyPassword = keyPass
        }
    }

    buildTypes {
        release {
            val values = listOf(
                System.getenv("SNAKECARE_RELEASE_STORE_FILE"),
                System.getenv("SNAKECARE_RELEASE_STORE_PASSWORD"),
                System.getenv("SNAKECARE_RELEASE_KEY_ALIAS"),
                System.getenv("SNAKECARE_RELEASE_KEY_PASSWORD"),
            )
            val releaseRequested = gradle.startParameter.taskNames.any {
                it.contains("release", ignoreCase = true)
            }
            if (values.any { it.isNullOrBlank() }) {
                if (releaseRequested) {
                    throw GradleException(
                        "Release signing is not configured. Set all SNAKECARE_RELEASE_* environment variables; debug signing is not permitted."
                    )
                }
            } else {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter { source = "../.." }
