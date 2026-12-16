plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "ar.com.aguasursalta.app"
    compileSdk = 35

    defaultConfig {
        applicationId = "ar.com.aguasursalta.app"
        minSdk = 24
        targetSdk = 35
        versionCode = 1
        versionName = "1.0.0"

        buildConfigField("String", "ALLOWED_HOST", "\"aguasursalta.com.ar\"")
    }

    flavorDimensions += "mode"
    productFlavors {
        create("cliente") {
            dimension = "mode"
            applicationId = "ar.com.aguasursalta.app"
            resValue("string", "app_name", "AguaSur")
            buildConfigField("String", "SITE_URL", "\"https://aguasursalta.com.ar\"")
            buildConfigField("boolean", "LOCK_TO_PANEL", "false")
            manifestPlaceholders["deepLinkPath"] = "/"
        }
        create("repartos") {
            dimension = "mode"
            applicationId = "ar.com.aguasursalta.repartos"
            resValue("string", "app_name", "AguaSur Repartos")
            buildConfigField("String", "SITE_URL", "\"https://aguasursalta.com.ar/panel.html\"")
            buildConfigField("boolean", "LOCK_TO_PANEL", "true")
            manifestPlaceholders["deepLinkPath"] = "/panel.html"
        }
    }

    signingConfigs {
        val keystoreFile = System.getenv("KEYSTORE_FILE")
        if (!keystoreFile.isNullOrBlank() && file(keystoreFile).exists()) {
            create("release") {
                storeFile = file(keystoreFile)
                storePassword = System.getenv("KEYSTORE_PASSWORD")
                keyAlias = System.getenv("KEY_ALIAS")
                keyPassword = System.getenv("KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
            val releaseSigning = signingConfigs.findByName("release")
            if (releaseSigning != null) {
                signingConfig = releaseSigning
            }
        }
        debug {
            versionNameSuffix = "-debug"
        }
    }

    buildFeatures {
        buildConfig = true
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
    implementation("androidx.core:core-ktx:1.15.0")
    implementation("androidx.appcompat:appcompat:1.7.0")
    implementation("androidx.swiperefreshlayout:swiperefreshlayout:1.1.0")
    implementation("androidx.core:core-splashscreen:1.0.1")
    implementation("com.google.android.material:material:1.12.0")
}
