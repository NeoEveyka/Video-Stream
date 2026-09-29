buildscript {
    repositories {
        google()
        mavenCentral()
    }
    dependencies {
        classpath("org.jetbrains.kotlin:kotlin-gradle-plugin:2.2.20")
    }
}

allprojects {
    repositories {
        google()
        mavenCentral()
        maven { url = uri("https://jitpack.io") }
        maven { url = uri("https://ffmpegkit.github.io/maven") }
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

subprojects {
    val project = this
    if (project.name == "receive_sharing_intent") {
        project.plugins.apply("org.jetbrains.kotlin.android")
    }
    project.plugins.withId("com.android.library") {
        configureNamespace(project)
    }
    project.plugins.withId("com.android.application") {
        configureNamespace(project)
    }

    fun applyJvmSettings() {
        val androidExtension = project.extensions.findByName("android")
        if (androidExtension != null) {
            try {
                val compileOptions = androidExtension::class.java.getMethod("getCompileOptions").invoke(androidExtension)
                val setSourceCompatibility = compileOptions::class.java.getMethod("setSourceCompatibility", org.gradle.api.JavaVersion::class.java)
                val setTargetCompatibility = compileOptions::class.java.getMethod("setTargetCompatibility", org.gradle.api.JavaVersion::class.java)
                setSourceCompatibility.invoke(compileOptions, org.gradle.api.JavaVersion.VERSION_17)
                setTargetCompatibility.invoke(compileOptions, org.gradle.api.JavaVersion.VERSION_17)
            } catch (e: Exception) {
                // Ignore
            }
        }

        project.tasks.withType<JavaCompile>().configureEach {
            sourceCompatibility = "17"
            targetCompatibility = "17"
        }

        project.tasks.configureEach {
            if (name.contains("Kotlin", ignoreCase = true) || this::class.java.name.contains("KotlinCompile")) {
                try {
                    val kotlinOptions = this::class.java.getMethod("getKotlinOptions").invoke(this)
                    val setJvmTarget = kotlinOptions::class.java.getMethod("setJvmTarget", String::class.java)
                    setJvmTarget.invoke(kotlinOptions, "17")
                } catch (e: Exception) {
                    // Ignore
                }
            }
        }
    }

    if (project.state.executed) {
        applyJvmSettings()
    } else {
        project.afterEvaluate {
            applyJvmSettings()
        }
    }
}

fun configureNamespace(project: Project) {
    val androidExtension = project.extensions.findByName("android")
    if (androidExtension != null) {
        // Force compileSdk to 34 to avoid downloading SDK 37
        try {
            val setCompileSdkMethod = androidExtension::class.java.getMethod("setCompileSdk", Int::class.java)
            setCompileSdkMethod.invoke(androidExtension, 34)
        } catch (e: Exception) {
            try {
                val setCompileSdkMethod = androidExtension::class.java.getMethod("setCompileSdk", java.lang.Integer::class.java)
                setCompileSdkMethod.invoke(androidExtension, 34)
            } catch (ex: Exception) {
                // Ignore
            }
        }

        val manifestFile = project.file("src/main/AndroidManifest.xml")
        if (manifestFile.exists()) {
            val manifestText = manifestFile.readText()
            val packageRegex = Regex("""package=["']([^"']+)["']""")
            val matchResult = packageRegex.find(manifestText)
            if (matchResult != null) {
                val packageName = matchResult.groupValues[1]
                try {
                    val setNamespaceMethod = androidExtension::class.java.getMethod("setNamespace", String::class.java)
                    setNamespaceMethod.invoke(androidExtension, packageName)
                } catch (e: Exception) {
                    try {
                        val namespaceField = androidExtension::class.java.getDeclaredField("namespace")
                        namespaceField.isAccessible = true
                        namespaceField.set(androidExtension, packageName)
                    } catch (ex: Exception) {
                        // Ignore
                    }
                }
            }
        }

        // Set compileOptions (Java compile version)
        try {
            val compileOptions = androidExtension::class.java.getMethod("getCompileOptions").invoke(androidExtension)
            val setSourceCompatibility = compileOptions::class.java.getMethod("setSourceCompatibility", org.gradle.api.JavaVersion::class.java)
            val setTargetCompatibility = compileOptions::class.java.getMethod("setTargetCompatibility", org.gradle.api.JavaVersion::class.java)
            setSourceCompatibility.invoke(compileOptions, org.gradle.api.JavaVersion.VERSION_17)
            setTargetCompatibility.invoke(compileOptions, org.gradle.api.JavaVersion.VERSION_17)
        } catch (e: Exception) {
            // Ignore
        }
    }
}
