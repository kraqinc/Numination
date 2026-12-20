plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("dev.flutter.flutter-gradle-plugin")
}

val keystorePath =
    System.getenv("ANDROID_KEYSTORE_PATH")

val keystorePassword =
    System.getenv("ANDROID_KEYSTORE_PASSWORD")

val keyAliasValue =
    System.getenv("ANDROID_KEY_ALIAS")

android {
    namespace = "com.wren.ide.numination"

    compileSdk = 36

    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.wren.ide.numination"

        minSdk = flutter.minSdkVersion

        targetSdk = flutter.targetSdkVersion

        versionCode = flutter.versionCode

        versionName = flutter.versionName
    }

    signingConfigs {
        if (!keystorePath.isNullOrBlank()) {
            create("release") {
                storeFile = file(keystorePath)

                storeType = "JKS"

                storePassword =
                    keystorePassword ?: ""

                keyAlias =
                    keyAliasValue ?: ""

                keyPassword =
                    keystorePassword ?: ""
            }
        }
    }

    buildTypes {
        release {
            if (
                keystorePath.isNullOrBlank() ||
                keystorePassword.isNullOrBlank() ||
                keyAliasValue.isNullOrBlank()
            ) {
                throw GradleException("Release signing secrets are required; debug signing is forbidden.")
            }
            signingConfig = signingConfigs.getByName("release")

            // Keep Android release startup predictable while validating
            // plugin registration on real devices. Re-enable R8 only after
            // verifying all native plugins on physical Android devices.
            isMinifyEnabled = false

            isShrinkResources = false
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget =
            org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
