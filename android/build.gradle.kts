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

rootProject.layout.buildDirectory.value(
    newBuildDir
)

subprojects {
    val newSubprojectBuildDir: Directory =
        newBuildDir.dir(project.name)

    project.layout.buildDirectory.value(
        newSubprojectBuildDir
    )
}

// Some Flutter plugins pin an obsolete compileSdk in their Android module.
// Override it after the plugin has configured its Android extension.
subprojects {
    afterEvaluate {
        val androidExtension = extensions.findByName("android")
            ?: return@afterEvaluate
        val sdkMethod = androidExtension.javaClass.methods.firstOrNull {
            it.parameterCount == 1 &&
                it.parameterTypes[0] == Int::class.javaPrimitiveType &&
                it.name in setOf(
                    "compileSdkVersion",
                    "setCompileSdk",
                    "setCompileSdkVersion"
                )
        }
        sdkMethod?.invoke(androidExtension, 36)
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
