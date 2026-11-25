plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

android {
    namespace = "app.mizan.mizan"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // مطلوب من flutter_local_notifications (غير مُجرَّب بالبناء: لا بناء أصلي قبل مرحلة APK)
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "app.mizan.mizan"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // توقيع الإصدار: من android/key.properties (غير مُتتبَّع بجيت) فقط. لا توقيع بمفتاح debug أبدًا:
    // بلا الملف يخرج APK الإصدار غير موقَّع (لا يُثبَّت) بدل أن يُوقَّع بمفتاح مؤقت.
    val keyProps = java.util.Properties()
    val keyFile = rootProject.file("key.properties")
    if (keyFile.exists()) keyFile.inputStream().use { keyProps.load(it) }
    val hasReleaseKey = listOf("storeFile", "storePassword", "keyAlias", "keyPassword").all { !keyProps.getProperty(it).isNullOrBlank() }
    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                storeFile = rootProject.file(keyProps.getProperty("storeFile"))
                storePassword = keyProps.getProperty("storePassword")
                keyAlias = keyProps.getProperty("keyAlias")
                keyPassword = keyProps.getProperty("keyPassword")
            }
        }
    }
    // معرّف تطبيق AdMob. debug: المعرّف التجريبي الرسمي من Google فقط (إعلانات اختبار موسومة).
    // release/profile: من -PADMOB_APP_ID أو متغير بيئة، والبناء يفشل إن غاب أو كان تجريبيًا
    // (لا معرّف فارغ ولا مخترع ولا تجريبي في الإصدار؛ فالغياب يُسقط التطبيق عند الإقلاع).
    val admobSampleAppId = "ca-app-pub-3940256099942544~3347511713"
    val admobRealAppId: String = (project.findProperty("ADMOB_APP_ID") as String?)
        ?: System.getenv("ADMOB_APP_ID") ?: ""
    buildTypes {
        debug {
            manifestPlaceholders["admobAppId"] = admobSampleAppId
        }
        release {
            signingConfig = if (hasReleaseKey) signingConfigs.getByName("release") else null
            manifestPlaceholders["admobAppId"] = admobRealAppId
        }
        create("profile") {
            initWith(getByName("release"))
            manifestPlaceholders["admobAppId"] = admobRealAppId
        }
    }
    gradle.taskGraph.whenReady {
        val releaseLike = allTasks.any { t ->
            t.project == project && (t.name.contains("Release") || t.name.contains("Profile"))
        }
        if (releaseLike) {
            val ok = Regex("^ca-app-pub-[0-9]{16}~[0-9]{10}$").matches(admobRealAppId)
            if (!ok || admobRealAppId == admobSampleAppId) {
                throw GradleException(
                    "ADMOB_APP_ID is missing, malformed or the sample ID: release/profile builds need the real AdMob app ID (-PADMOB_APP_ID=...). Refusing to build an app that would crash at launch or ship test IDs."
                )
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}
