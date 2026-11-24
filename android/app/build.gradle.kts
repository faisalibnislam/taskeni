plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.kotlin.serialization)
    alias(libs.plugins.ksp)
    alias(libs.plugins.hilt)
    alias(libs.plugins.room3)
    alias(libs.plugins.roborazzi)
    alias(libs.plugins.baselineprofile)
}

android {
    namespace = "app.taskeni.android"
    compileSdk {
        version = release(37) { minorApiLevel = 2 }
    }

    defaultConfig {
        applicationId = "app.taskeni.android"
        minSdk = 31
        targetSdk = 37
        versionCode = 1
        versionName = "1.2.06"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        // Sample data on the device (no account): Debug and benchmark builds only, never Release.
        buildConfigField("boolean", "DEMO_ALLOWED", "false")
    }

    buildTypes {
        debug {
            buildConfigField("boolean", "DEMO_ALLOWED", "true")
        }
        matching { it.name.contains("benchmark", ignoreCase = true) || it.name.contains("nonMinified", ignoreCase = true) }.configureEach {
            buildConfigField("boolean", "DEMO_ALLOWED", "true")
        }
        release {
            // R8 (full mode) code shrinking, optimization and obfuscation, plus resource shrinking.
            // No app keep rules are needed: kotlinx.serialization (API models, Navigation 3 keys),
            // Room, Hilt and Compose ship their own. Add any in src/main/keepRules/*.keep.
            optimization {
                enable = true
            }
            signingConfig = signingConfigs.getByName("debug")
        }
    }
    buildFeatures {
        compose = true
        buildConfig = true
    }
    testOptions {
        unitTests.isIncludeAndroidResources = true
    }
}

kotlin {
    jvmToolchain(17)
}

room3 {
    schemaDirectory("$projectDir/schemas")
}

// Compose compiler stability reports and metrics, on demand (they slow the build):
// ./gradlew :app:compileDebugKotlin -Ptaskeni.composeReports  → app/build/compose_compiler/
composeCompiler {
    if (providers.gradleProperty("taskeni.composeReports").isPresent) {
        reportsDestination = layout.buildDirectory.dir("compose_compiler")
        metricsDestination = layout.buildDirectory.dir("compose_compiler")
    }
}

dependencies {
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.core.splashscreen)
    implementation(libs.androidx.lifecycle.runtime.compose)
    implementation(libs.androidx.lifecycle.viewmodel.compose)
    implementation(libs.androidx.lifecycle.viewmodel.navigation3)
    implementation(libs.androidx.lifecycle.process)
    implementation(platform(libs.compose.bom))
    implementation(libs.compose.ui)
    implementation(libs.compose.ui.graphics)
    implementation(libs.compose.ui.tooling.preview)
    implementation(libs.compose.foundation)
    implementation(libs.compose.material3)
    implementation(libs.compose.material3.navigation.suite)
    implementation(libs.adaptive)
    implementation(libs.adaptive.layout)
    implementation(libs.adaptive.navigation)
    implementation(libs.adaptive.navigation3)
    implementation(libs.navigation3.runtime)
    implementation(libs.navigation3.ui)
    implementation(libs.navigationevent.compose)
    implementation(libs.room3.runtime)
    // The platform's SQLite (minSdk 31 ships 3.32+): no native library per ABI in the APK.
    implementation(libs.sqlite.framework)
    ksp(libs.room3.compiler)
    implementation(libs.datastore.preferences)
    implementation(libs.work.runtime)
    implementation(libs.hilt.android)
    ksp(libs.hilt.compiler)
    implementation(libs.hilt.lifecycle.viewmodel.compose)
    implementation(libs.hilt.work)
    ksp(libs.hilt.work.compiler)
    implementation(libs.kotlinx.coroutines.android)
    implementation(libs.kotlinx.serialization.json)
    implementation(libs.okhttp)
    implementation(libs.coil.compose)
    implementation(libs.coil.network.okhttp)
    implementation(libs.androidx.browser)
    implementation(libs.androidx.window)
    implementation(libs.profileinstaller)
    baselineProfile(project(":benchmark"))
    debugImplementation(libs.compose.ui.tooling)
    debugImplementation(libs.compose.ui.test.manifest)

    testImplementation(libs.junit)
    testImplementation(libs.kotlinx.coroutines.test)
    testImplementation(libs.okhttp.mockwebserver)
    testImplementation(libs.robolectric)
    testImplementation(libs.roborazzi)
    testImplementation(libs.roborazzi.compose)
    testImplementation(libs.roborazzi.rule)
    testImplementation(platform(libs.compose.bom))
    testImplementation(libs.compose.ui.test.junit4)
    testImplementation(libs.turbine)
    androidTestImplementation(platform(libs.compose.bom))
    androidTestImplementation(libs.compose.ui.test.junit4)
    androidTestImplementation(libs.androidx.test.ext)
    androidTestImplementation(libs.androidx.test.runner)
}

// Robolectric renders Compose with real graphics for Roborazzi screenshots.
// Robolectric needs Java 21+ for Android 16+ sandboxes; tests run on a newer JDK than the build (17).
val testLauncher = javaToolchains.launcherFor { languageVersion = JavaLanguageVersion.of(providers.gradleProperty("taskeni.testJdk").getOrElse("27").toInt()) }
tasks.withType<Test>().configureEach {
    javaLauncher = testLauncher
    systemProperty("robolectric.pixelCopyRenderMode", "hardware")
    maxHeapSize = "3g"
}
