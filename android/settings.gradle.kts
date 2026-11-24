pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}
rootProject.name = "Taskeni"
include(":app")
// The web-view shell (docs/CROSS_PLATFORM.md): same applicationId as :app, replaces it once at parity.
include(":shell")
include(":benchmark")
