// [1. 파일 맨 위에 이 내용을 추가하세요]
import java.util.Properties
import java.io.FileInputStream

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    id("com.google.firebase.crashlytics")
    // END: FlutterFire Configuration
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.knue.knuemate" // (본인 앱 이름)
    compileSdk = flutter.compileSdkVersion
    ndkVersion = "27.0.12077973" // (아까 설정한 안정적인 버전)

   compileOptions {
        // [기존] isCoreLibraryDesugaringEnabled = true (이건 그대로 두세요)
        isCoreLibraryDesugaringEnabled = true

        // [수정] VERSION_1_8 -> VERSION_17 로 변경
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        // [수정] "1.8" -> "17" 로 변경
        jvmTarget = "17"
    }

    sourceSets {
        getByName("main").java.srcDirs("src/main/kotlin")
    }

    defaultConfig {
        applicationId = "com.knue.knuemate"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName

    }
    signingConfigs {
        create("release") {
            // 값이 null일 경우 에러를 내는 대신 빈 문자열("")이나 임시 파일명을 넣도록 안전하게 처리
            keyAlias = keystoreProperties.getProperty("keyAlias", "")
            keyPassword = keystoreProperties.getProperty("keyPassword", "")
            storeFile = file(keystoreProperties.getProperty("storeFile", "keystore.jks"))
            storePassword = keystoreProperties.getProperty("storePassword", "")
        }
    }

    buildTypes {
        release {
            // [3. 아까 임시로 debug로 해놨던 걸 release로 바꿉니다!]
            // signingConfig = signingConfigs.getByName("debug")  <-- 이거 지우고 아래 걸로!
            signingConfig = signingConfigs.getByName("release")

            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
    
    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }
}

configurations.all {
    resolutionStrategy {
        // home_widget이 가져오는 glance 1.3.0-alpha02는 AGP 9.1.0을 요구하므로
        // AGP 8.11.1과 호환되는 1.1.1로 강제 고정
        force("androidx.glance:glance:1.1.1")
        force("androidx.glance:glance-appwidget:1.1.1")
    }
}

dependencies {
    // [여기에 추가하세요]
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // 시간표 캡처의 한국어 글자 인식 모델(기기 안, google_mlkit_text_recognition)
    implementation("com.google.mlkit:text-recognition-korean:16.0.1")
    
}