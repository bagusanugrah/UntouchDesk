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
    // Workaround for AGP lint crash on JDK 17 (NoSuchMethodError: List.removeLast in CommentDetector)
    // triggered inside third-party Android plugins (in_app_purchase_android, webview_flutter_android).
    tasks.configureEach {
        if (name == "lintVitalAnalyzeRelease" || name == "lintVitalReportRelease") {
            enabled = false
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
