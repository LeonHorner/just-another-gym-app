import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.plugin.compose")
    id("org.jetbrains.kotlin.plugin.serialization")
}

// CI passes the version and the release key; local builds use the defaults and
// the debug key.
val appVersionName = providers.gradleProperty("appVersionName").orElse("1.0.0-dev")
val appVersionCode = providers.gradleProperty("appVersionCode").orElse("1")
val releaseKeystore = providers.environmentVariable("ANDROID_KEYSTORE_FILE").orNull

android {
    namespace = "at.leonhorner.justanothergymapp"
    compileSdk { version = release(37) { minorApiLevel = 1 } }

    defaultConfig {
        applicationId = "at.leonhorner.justanothergymapp"
        minSdk = 29
        targetSdk = 35
        versionCode = appVersionCode.get().toInt()
        versionName = appVersionName.get()

        vectorDrawables {
            useSupportLibrary = true
        }
    }

    signingConfigs {
        if (releaseKeystore != null) {
            create("release") {
                val password = providers.environmentVariable("ANDROID_KEYSTORE_PASSWORD").get()
                storeFile = file(releaseKeystore)
                storePassword = password
                keyAlias = "justanothergymapp"
                keyPassword = password
            }
        }
    }

    buildTypes {
        release {
            signingConfig =
                signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
            isMinifyEnabled = false
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        compose = true
    }

    androidResources {
        generateLocaleConfig = true
        localeFilters += listOf("en", "de")
    }

    packaging {
        resources {
            excludes += "/META-INF/{AL2.0,LGPL2.1}"
        }
    }

    testOptions {
        // Robolectric renders the real screens in the UI tests.
        unitTests.isIncludeAndroidResources = true
        unitTests.all {
            it.useJUnitPlatform()
            it.maxHeapSize = "2g"
            // Names the cause of a failed test in the CI log.
            it.testLogging.exceptionFormat =
                org.gradle.api.tasks.testing.logging.TestExceptionFormat.FULL
            // Google's mirror of Maven Central, which limits requests less.
            it.systemProperty(
                "robolectric.dependency.repo.url",
                "https://maven-central.storage-download.googleapis.com/maven2",
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_17)
    }
}

// Android Lint resolves its own libraries. Raises those with known vulnerabilities,
// like the constraints in the root build file.
configurations
    .named { it == "androidLintTool" }
    .configureEach {
        listOf(
                "com.google.guava:guava:33.7.2-jre",
                "org.apache.commons:commons-lang3:3.18.0",
                "org.apache.httpcomponents:httpclient:4.5.14",
                "org.bouncycastle:bcpkix-jdk18on:1.86",
                "org.bouncycastle:bcprov-jdk18on:1.86",
            )
            .forEach { dependencyConstraints.add(project.dependencies.constraints.create(it)) }
    }

dependencies {
    constraints {
        // Health Connect and Media3 still ask for a version with CVE-2026-102554.
        implementation("com.google.guava:guava:33.7.2-android")
    }

    implementation(project(":core"))

    implementation(platform("androidx.compose:compose-bom:2026.12.00"))
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.ui:ui-graphics")
    implementation("androidx.compose.ui:ui-tooling-preview")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")

    implementation("androidx.core:core-ktx:1.20.0")
    implementation("androidx.appcompat:appcompat:1.8.0")
    implementation("androidx.activity:activity-compose:1.9.3")
    implementation("androidx.lifecycle:lifecycle-runtime-ktx:2.10.0")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.10.0")
    implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.10.0")
    implementation("androidx.health.connect:connect-client:1.1.0")
    // Reduces and converts videos for a backup.
    implementation("androidx.media3:media3-common:1.11.1")
    implementation("androidx.media3:media3-effect:1.11.1")
    implementation("androidx.media3:media3-transformer:1.11.1")
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.13.0")

    testImplementation("org.junit.jupiter:junit-jupiter:6.1.3")
    testRuntimeOnly("org.junit.platform:junit-platform-launcher:6.1.3")

    // Compose UI tests need JUnit 4 rules, which the vintage engine runs.
    testImplementation("junit:junit:4.13.2")
    testRuntimeOnly("org.junit.vintage:junit-vintage-engine:6.1.3")
    testImplementation("org.robolectric:robolectric:4.18.1")
    testImplementation(platform("androidx.compose:compose-bom:2026.12.00"))
    testImplementation("androidx.compose.ui:ui-test-junit4")
    debugImplementation("androidx.compose.ui:ui-test-manifest")
}
