import groovy.json.JsonSlurper

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.kotlin.serialization)
}

/*
 * Taskeni for Android as a thin shell around the web app (docs/CROSS_PLATFORM.md). Same
 * applicationId, version and upload key as the native :app, which it replaces on Play once at parity.
 *
 * Versions: the name is repo-root VERSION (changed only by scripts/release.mjs); the code is the git
 * commit count, as for :app and the Apple builds. Override with -PversionCode=<n>.
 */
val taskeniVersionName: String = rootProject.file("../VERSION").takeIf { it.exists() }?.readText()?.trim() ?: "0.0.0"
val taskeniVersionCode: Int = providers.gradleProperty("versionCode").orNull?.toIntOrNull()
    ?: providers.exec { commandLine("git", "rev-list", "--count", "HEAD"); isIgnoreExitValue = true }
        .standardOutput.asText.get().trim().toIntOrNull()
    ?: 1

/*
 * The web app the shell loads. Production by default; -Ptaskeni.appUrl=http://10.0.2.2:3100 for a
 * local dev server on the emulator host (debug builds only allow cleartext to it).
 */
val appUrl: String = providers.gradleProperty("taskeni.appUrl").orNull ?: "https://app.taskeni.app"

/*
 * Push: Firebase Cloud Messaging without the google-services plugin. Put the owner's
 * google-services.json (Firebase console › Project settings › Android app app.taskeni.android) at
 * android/shell/google-services.json (git-ignored); its values become BuildConfig fields. Without it
 * the app builds and runs, and push stays off.
 */
data class FirebaseConfig(val appId: String, val apiKey: String, val projectId: String, val senderId: String)
val firebase: FirebaseConfig? = file("google-services.json").takeIf { it.exists() }?.let { f ->
    @Suppress("UNCHECKED_CAST")
    val root = JsonSlurper().parse(f) as Map<String, Any?>
    val info = root["project_info"] as Map<String, Any?>
    val clients = root["client"] as List<Map<String, Any?>>
    val client = clients.firstOrNull {
        ((it["client_info"] as Map<String, Any?>)["android_client_info"] as Map<String, Any?>)["package_name"] == "app.taskeni.android"
    } ?: return@let null
    val keys = client["api_key"] as List<Map<String, Any?>>
    FirebaseConfig(
        appId = (client["client_info"] as Map<String, Any?>)["mobilesdk_app_id"] as String,
        apiKey = keys.first()["current_key"] as String,
        projectId = info["project_id"] as String,
        senderId = info["project_number"] as String,
    )
}

/* Release signing with the Play upload key, as :app (see docs/ANDROID_NATIVE.md §10). */
val uploadStore = file(System.getenv("TASKENI_UPLOAD_STORE") ?: "${System.getProperty("user.home")}/.android-keys/taskeni-upload.jks")
val uploadPassword: String? = System.getenv("TASKENI_UPLOAD_PASSWORD")
val canSignForPlay = uploadStore.exists() && !uploadPassword.isNullOrEmpty()

fun quoted(s: String) = "\"" + s.replace("\\", "\\\\").replace("\"", "\\\"") + "\""

android {
    namespace = "app.taskeni.shell"
    compileSdk {
        version = release(37) { minorApiLevel = 2 }
    }

    defaultConfig {
        applicationId = "app.taskeni.android"
        minSdk = 31
        targetSdk = 37
        versionCode = taskeniVersionCode
        versionName = taskeniVersionName
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        buildConfigField("String", "APP_URL", quoted(appUrl))
        buildConfigField("String", "FIREBASE_APP_ID", quoted(firebase?.appId ?: ""))
        buildConfigField("String", "FIREBASE_API_KEY", quoted(firebase?.apiKey ?: ""))
        buildConfigField("String", "FIREBASE_PROJECT_ID", quoted(firebase?.projectId ?: ""))
        buildConfigField("String", "FIREBASE_SENDER_ID", quoted(firebase?.senderId ?: ""))
        // Web contents debugging (chrome://inspect) and a custom server: debug builds only.
        buildConfigField("boolean", "WEB_DEBUG", "false")
    }

    signingConfigs {
        if (canSignForPlay) {
            create("upload") {
                storeFile = uploadStore
                storePassword = uploadPassword
                keyAlias = "taskeni-upload"
                keyPassword = uploadPassword
            }
        }
    }

    buildTypes {
        debug {
            buildConfigField("boolean", "WEB_DEBUG", "true")
        }
        release {
            optimization {
                enable = true
            }
            signingConfig = signingConfigs.findByName("upload") ?: signingConfigs.getByName("debug")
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

dependencies {
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.core.splashscreen)
    implementation(libs.androidx.lifecycle.runtime.compose)
    implementation(libs.androidx.lifecycle.process)
    implementation(libs.androidx.webkit)
    // Firebase/Play services bring an old Fragment; ActivityResult needs 1.3+.
    implementation(libs.androidx.fragment)
    implementation(libs.androidx.browser)
    implementation(libs.androidx.window)
    implementation(platform(libs.compose.bom))
    implementation(libs.compose.ui)
    implementation(libs.compose.foundation)
    implementation(libs.compose.material3)
    implementation(libs.glance.appwidget)
    implementation(libs.glance.material3)
    implementation(libs.work.runtime)
    implementation(libs.kotlinx.coroutines.android)
    implementation(libs.kotlinx.coroutines.play.services)
    implementation(libs.kotlinx.serialization.json)
    implementation(libs.okhttp)
    implementation(platform(libs.firebase.bom))
    implementation(libs.firebase.messaging)
    implementation(libs.profileinstaller)

    testImplementation(libs.junit)
    testImplementation(libs.kotlinx.coroutines.test)
    testImplementation(libs.okhttp.mockwebserver)
    testImplementation(libs.robolectric)
    testImplementation(libs.work.testing)
    androidTestImplementation(libs.androidx.test.ext)
    androidTestImplementation(libs.androidx.test.runner)
    androidTestImplementation(libs.uiautomator)
}

// Robolectric needs Java 21+; tests run on a newer JDK than the build (17), as in :app.
val testLauncher = javaToolchains.launcherFor { languageVersion = JavaLanguageVersion.of(providers.gradleProperty("taskeni.testJdk").getOrElse("27").toInt()) }
tasks.withType<Test>().configureEach {
    javaLauncher = testLauncher
    maxHeapSize = "2g"
}
