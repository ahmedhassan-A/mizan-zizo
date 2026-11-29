import java.util.Properties

// يُطبَّق google-services فقط عند وجود ملف إعداد Firebase غير المُتتبَّع؛ بدونه يبني debug
// والدفع يبقى خامِلًا (مُغلق افتراضيًّا) ولا أسرار في البناء.
val hasGoogleServices = rootProject.file("app/google-services.json").exists()

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

if (hasGoogleServices) apply(plugin = "com.google.gms.google-services")

// توقيع الإصدار: من android/key.properties (غير مُتتبَّع بجيت) فقط. لا توقيع بمفتاح debug أبدًا:
// بلا الملف يخرج APK الإصدار غير موقَّع (لا يُثبَّت) بدل أن يُوقَّع بمفتاح مؤقت.
// تُحضَّر القيم خارج كتلة android{}: داخلها `java` تُحجَب بخاصية source-set فتنكسر java.util.Properties.
val keyProps = Properties()
val keyFile = rootProject.file("key.properties")
if (keyFile.exists()) keyFile.inputStream().use { keyProps.load(it) }
val hasReleaseKey = listOf("storeFile", "storePassword", "keyAlias", "keyPassword").all { !keyProps.getProperty(it).isNullOrBlank() }

// معرّف تطبيق AdMob. debug: المعرّف التجريبي الرسمي من Google فقط (إعلانات اختبار موسومة).
// release/profile: من -PADMOB_APP_ID أو متغير بيئة، والبناء يفشل إن غاب أو كان تجريبيًا
// (لا معرّف فارغ ولا مخترع ولا تجريبي في الإصدار؛ فالغياب يُسقط التطبيق عند الإقلاع).
// -PPROFILE_SAMPLE=true: profile builds may use the sample ID (debug-signed). Release is never exempt.
val profileSampleBuild: Boolean = ((project.findProperty("PROFILE_SAMPLE") as String?) ?: System.getenv("PROFILE_SAMPLE")) == "true"
val admobSampleAppId = "ca-app-pub-3940256099942544~3347511713"
val admobRealAppId: String = (project.findProperty("ADMOB_APP_ID") as String?)
    ?: System.getenv("ADMOB_APP_ID") ?: ""


android {
    namespace = "app.mizan.mizan"
    // androidx.core 1.19 (من google_mobile_ads 9.2) يشترط compileSdk 37 بينما قالب Flutter 3.50 يعطي 36.
    compileSdk = 37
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

    signingConfigs {
        // مفتاح debug ثابت (عام ومش سر، للتجارب فقط) عشان بصمة SHA-1 تفضل واحدة بين البنايات
        // وتشتغل معاها عميل Android OAuth بتاع جوجل. مش مفتاح إصدار ومينفعش يُنشر بيه.
        getByName("debug") {
            storeFile = rootProject.file("ci/mizan-debug.keystore")
            storePassword = "android"
            keyAlias = "androiddebugkey"
            keyPassword = "android"
        }
        if (hasReleaseKey) {
            create("release") {
                storeFile = rootProject.file(keyProps.getProperty("storeFile"))
                storePassword = keyProps.getProperty("storePassword")
                keyAlias = keyProps.getProperty("keyAlias")
                keyPassword = keyProps.getProperty("keyPassword")
            }
        }
    }
    buildTypes {
        debug {
            manifestPlaceholders["admobAppId"] = admobSampleAppId
        }
        release {
            signingConfig = if (hasReleaseKey) signingConfigs.getByName("release") else null
            manifestPlaceholders["admobAppId"] = admobRealAppId
        }
        // AGP 9 ينشئ profile مدمجًا (مُهيّأ من release) — نضبطه فقط ولا ننشئه.
        getByName("profile") {
            if (profileSampleBuild) {
                // Smoothness-test build only: Google's public sample ID, debug key, never published.
                manifestPlaceholders["admobAppId"] = admobSampleAppId
                signingConfig = signingConfigs.getByName("debug")
            } else {
                manifestPlaceholders["admobAppId"] = admobRealAppId
            }
        }
    }
    gradle.taskGraph.whenReady {
        val releaseLike = allTasks.any { t ->
            t.project == project && (t.name.contains("Release") || (t.name.contains("Profile") && !profileSampleBuild))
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
