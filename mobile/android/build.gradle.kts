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
// Avec le JDK 17, le contrôle des commentaires (EasterEgg, StopShip) plante sur le code Java de certaines
// bibliothèques : il appelle List.removeLast(), absente avant Java 21. Les autres contrôles restent actifs.
subprojects {
    pluginManager.withPlugin("com.android.library") {
        extensions.configure<com.android.build.api.dsl.LibraryExtension>("android") {
            lint { disable += setOf("EasterEgg", "StopShip") }
            // Même défaut, mais dans le moteur de l'outil : il plante en lisant le Kotlin de ce module. À retirer avec un JDK 21.
            if (project.name in setOf("firebase_core")) lint { checkOnly += "HardcodedDebugMode" }
        }
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
