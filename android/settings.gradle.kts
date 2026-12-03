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

rootProject.name = "SeekX"

include(":core")
include(":data")
include(":ui")
include(":editor")
include(":feature:home")
include(":feature:post")
include(":feature:account")
include(":feature:messages")
include(":feature:profile")
include(":feature:lottery")
include(":feature:newpost")
include(":feature:imagehost")
include(":app")
