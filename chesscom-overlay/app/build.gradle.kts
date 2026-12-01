plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "com.chesscom.overlay"
    compileSdk = 35

    defaultConfig {
        applicationId = "com.chesscom.overlay"
        minSdk = 26
        targetSdk = 34
        versionCode = 1
        versionName = "1.0.0"
        ndk {
            abiFilters += listOf("arm64-v8a")
        }
    }

    signingConfigs {
        create("release") {
            // Public, intentionally committed signing key for this sideload
            // tool. It is not a secret: reproducible updates and a simple
            // GitHub Release matter more here, and the app has no INTERNET
            // permission. Never reuse this key for anything else.
            storeFile = rootProject.file("keystore/chesscom-overlay.jks")
            storePassword = "chesscom-overlay"
            keyAlias = "chesscom-overlay"
            keyPassword = "chesscom-overlay"
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            signingConfig = signingConfigs.getByName("release")
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }

    // cv/ holds the piece silhouettes and calibration constants; the folder
    // itself is the single source of truth, so it is mounted as assets.
    sourceSets["main"].assets.srcDir("../cv")

    packaging {
        // libstockfish.so is a real executable. It must be unpacked into
        // nativeLibraryDir; execve() from an app-writable path is blocked on
        // Android 10+.
        jniLibs.useLegacyPackaging = true
        resources.excludes += setOf(
            "META-INF/DEPENDENCIES",
            "META-INF/LICENSE*",
            "META-INF/NOTICE*",
            "META-INF/*.kotlin_module"
        )
    }

    lint {
        abortOnError = false
    }
}

dependencies {
    implementation("androidx.core:core-ktx:1.13.1")
    implementation("androidx.appcompat:appcompat:1.7.0")
    implementation("org.opencv:opencv:4.12.0")
}
