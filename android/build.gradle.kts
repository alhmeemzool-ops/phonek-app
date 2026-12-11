import org.gradle.api.file.Directory

allprojects {
    repositories {
        google()
        // Flutter engine artifacts are hosted on Google's Flutter Maven repository.
        // Keep it ahead of Maven Central to avoid Central rate limits for io.flutter artifacts.
        maven { url = uri("https://storage.googleapis.com/download.flutter.io") }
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

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
