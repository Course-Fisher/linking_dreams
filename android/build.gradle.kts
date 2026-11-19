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

// package:jni 1.0.1 and file_picker 11.x only apply `kotlin-android` when AGP
// major < 9, assuming AGP 9's built-in Kotlin is on. The Flutter template
// disables it (android.builtInKotlin=false), so under AGP 9 those modules have
// no Kotlin plugin at all: `:jni`'s `kotlin { compilerOptions { … } }` block
// fails with "Could not find method kotlin()", and `:file_picker`'s Kotlin
// sources are silently never compiled, so GeneratedPluginRegistrant fails with
// "cannot find symbol: class FilePickerPlugin". Apply the standalone Kotlin
// plugin to those modules (right after they apply com.android.library) and pin
// the Kotlin JVM target to the Java 17 target they already declare, since
// file_picker skips its own `kotlinOptions` under AGP 9.
// file_picker 12+ (android_file_picker) reads android.builtInKotlin itself, so
// this block can go once the win32 dependency chain allows that upgrade.
subprojects {
    if (name == "jni" || name == "file_picker") {
        plugins.withId("com.android.library") {
            apply(plugin = "org.jetbrains.kotlin.android")
            extensions.configure<org.jetbrains.kotlin.gradle.dsl.KotlinAndroidProjectExtension>("kotlin") {
                compilerOptions {
                    jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
                }
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
