plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

// CI supplies a stable signing key through env vars. Without them the build
// falls back to the runner's throwaway debug key, which cannot update a
// previously installed APK.
val espStoreFile = System.getenv("ESP_STORE_FILE")
val espStorePassword = System.getenv("ESP_STORE_PASSWORD")
val espKeyAlias = System.getenv("ESP_KEY_ALIAS")
val espKeyPassword = System.getenv("ESP_KEY_PASSWORD")
val espSigningReady = !espStoreFile.isNullOrBlank() &&
    !espStorePassword.isNullOrBlank() &&
    !espKeyAlias.isNullOrBlank() &&
    !espKeyPassword.isNullOrBlank()

android {
    namespace = "com.ollie.modmenu"
    compileSdk = 35

    defaultConfig {
        applicationId = "com.ollie.modmenu.live"
        minSdk = 23
        targetSdk = 35
        versionCode = 4
        versionName = "1.0.3"
        ndk {
            abiFilters += "arm64-v8a"
        }
    }

    signingConfigs {
        if (espSigningReady) {
            create("espLive") {
                storeFile = file(espStoreFile!!)
                storePassword = espStorePassword
                keyAlias = espKeyAlias
                keyPassword = espKeyPassword
            }
        }
    }

    buildTypes {
        debug {
            if (espSigningReady) {
                signingConfig = signingConfigs.getByName("espLive")
            }
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }

    androidResources {
        noCompress += "tflite"
    }
}

dependencies {
    implementation("org.tensorflow:tensorflow-lite:2.16.1")
    testImplementation(kotlin("test"))
}
