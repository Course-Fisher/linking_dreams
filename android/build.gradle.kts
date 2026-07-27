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
    project.evaluationDependsOn(":app")
}

// package:jni 1.0.1 only applies `kotlin-android` when AGP major < 9, assuming
// AGP 9's built-in Kotlin is on. The Flutter template disables it
// (android.builtInKotlin=false), so under AGP 9 the `:jni` module has no Kotlin
// plugin and its `kotlin { compilerOptions { … } }` block fails with
// "Could not find method kotlin()". Apply the standalone Kotlin plugin to that
// module (right after it applies com.android.library, before its kotlin block).
subprojects {
    if (name == "jni") {
        plugins.withId("com.android.library") {
            apply(plugin = "org.jetbrains.kotlin.android")
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
