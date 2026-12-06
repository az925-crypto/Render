plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "com.ollie.modmenu"
    compileSdk = 35

    defaultConfig {
        applicationId = "com.ollie.modmenu.prototype"
        minSdk = 23
        targetSdk = 35
        versionCode = 1
        versionName = "0.1.0"
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }
}

dependencies {
    testImplementation(kotlin("test"))
}

// No AndroidX / Compose / network / model dependencies.
// All UI uses the platform android.widget and android.view packages.
