pluginManagement {
    repositories {
        google()
        // Google's mirror of Maven Central comes first: Maven Central rate-limits
        // shared CI runners (HTTP 429). It remains the fallback.
        maven("https://maven-central.storage-download.googleapis.com/maven2/")
        mavenCentral()
        gradlePluginPortal()
    }
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        maven("https://maven-central.storage-download.googleapis.com/maven2/")
        mavenCentral()
    }
}

rootProject.name = "JustAnotherGymApp"

include(":core", ":app")
