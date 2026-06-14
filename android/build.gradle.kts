allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

// Подесување на патеките за build (стандардно за Flutter)
val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)

    // ФИКС: Ова спречува грешки кај надворешни библиотеки како shared_preferences
    afterEvaluate {
        if (project.plugins.hasPlugin("com.android.application") ||
            project.plugins.hasPlugin("com.android.library")) {
            // Само ако проектот е дел од твојата апликација, барај зависност од :app
            if (project.path != ":app") {
                try {
                    evaluationDependsOn(":app")
                } catch (e: Exception) {
                    // Игнорирај ако не може да се воспостави врска во оваа фаза
                }
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}