plugins {
    id("com.android.application") version "9.5.3" apply false
    id("org.jetbrains.kotlin.jvm") version "2.5.0" apply false
    id("org.jetbrains.kotlin.plugin.compose") version "2.5.0" apply false
    id("org.jetbrains.kotlin.plugin.serialization") version "2.5.0" apply false
    id("com.diffplug.spotless") version "8.12.0"
}

spotless {
    kotlin {
        target("core/src/**/*.kt", "app/src/**/*.kt")
        ktfmt("0.64").kotlinlangStyle()
    }
    kotlinGradle {
        target("*.gradle.kts", "core/*.gradle.kts", "app/*.gradle.kts")
        ktfmt("0.64").kotlinlangStyle()
    }
}
