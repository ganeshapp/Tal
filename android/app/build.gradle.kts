plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Personal release key, shared by all apps. The values live in
// ~/.gradle/gradle.properties; create them with tool/setup_android_signing.sh.
val releaseKeystore = providers.gradleProperty("GAPP_KEYSTORE_FILE").orNull

android {
    namespace = "io.github.ganeshapp.tal"
    compileSdk = 36
    ndkVersion = "28.2.13676358"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "io.github.ganeshapp.tal"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (releaseKeystore != null) {
            create("release") {
                storeFile = file(releaseKeystore)
                storePassword = providers.gradleProperty("GAPP_KEYSTORE_PASSWORD").get()
                keyAlias = providers.gradleProperty("GAPP_KEY_ALIAS").get()
                keyPassword = storePassword
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    implementation("androidx.core:core:1.15.0")
}

// Never fall back to a debug-signed or unsigned release.
gradle.taskGraph.whenReady {
    if (releaseKeystore == null && allTasks.any { it.project == project && it.name == "packageRelease" }) {
        throw GradleException("No release key configured. Run tool/setup_android_signing.sh first.")
    }
}

// Tal 0.3.1 and older were signed with a debug key. This signs the finished APK
// with the release key and the old key's permission to take over, so that it
// installs as an update and keeps the games on the phone (Android 9 and later).
// Run with: flutter build apk --release --target-platform android-arm64 --split-per-abi
// and then: (cd android && ./gradlew signUpdate)
// --split-per-abi matters: it adds 2000 to the version code, and every release
// has had it, so Android would refuse an APK without it as older.
val oldKeystore = file("${System.getProperty("user.home")}/keys/old-debug.keystore")
tasks.register("signUpdate") {
    doLast {
        require(releaseKeystore != null) { "No release key configured." }
        require(oldKeystore.exists()) { "The old key is not at $oldKeystore." }
        val apksigner = "${android.sdkDirectory}/build-tools/35.0.1/apksigner"
        val out = rootProject.layout.buildDirectory.dir("app/outputs/flutter-apk").get().asFile
        val lineage = File(out, "key-lineage")
        val password = providers.gradleProperty("GAPP_KEYSTORE_PASSWORD").get()
        val alias = providers.gradleProperty("GAPP_KEY_ALIAS").get()
        val old = listOf("--ks", oldKeystore.path, "--ks-key-alias", "androiddebugkey", "--ks-pass", "pass:android")
        val new = listOf("--ks", releaseKeystore, "--ks-key-alias", alias, "--ks-pass", "env:TAL_KEY_PASSWORD")
        exec {
            environment("TAL_KEY_PASSWORD", password)
            commandLine(listOf(apksigner, "rotate", "--out", lineage.path, "--old-signer") + old + "--new-signer" + new)
        }
        exec {
            environment("TAL_KEY_PASSWORD", password)
            commandLine(
                listOf(apksigner, "sign", "--lineage", lineage.path, "--rotation-min-sdk-version", "28") +
                    old + "--next-signer" + new +
                    listOf("--out", File(out, "tal-update.apk").path, File(out, "app-arm64-v8a-release.apk").path)
            )
        }
        lineage.delete()
        println("Signed update: ${File(out, "tal-update.apk")}")
    }
}
