allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    // AGP 9 plugins that skip applying kotlin-android still call kotlin {}.
    // With android.builtInKotlin=false, apply KGP as soon as the Android plugin is applied.
    pluginManager.withPlugin("com.android.library") {
        if (!pluginManager.hasPlugin("org.jetbrains.kotlin.android")) {
            pluginManager.apply("org.jetbrains.kotlin.android")
        }
    }
    pluginManager.withPlugin("com.android.application") {
        if (!pluginManager.hasPlugin("org.jetbrains.kotlin.android")) {
            pluginManager.apply("org.jetbrains.kotlin.android")
        }
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}
subprojects {
    fun bumpCompileSdkIfNeeded() {
        val android = extensions.findByName("android") ?: return
        val compileSdk =
            android.javaClass.methods
                .firstOrNull { it.name == "getCompileSdk" && it.parameterCount == 0 }
                ?.invoke(android) as? Int
        if (compileSdk != null && compileSdk < 36) {
            android.javaClass.methods
                .firstOrNull { it.name == "setCompileSdk" && it.parameterCount == 1 }
                ?.invoke(android, 36)
        }
    }

    if (state.executed) {
        bumpCompileSdkIfNeeded()
    } else {
        afterEvaluate { bumpCompileSdkIfNeeded() }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
