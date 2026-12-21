plugins {
    alias(libs.plugins.android.application)
}

android {
    namespace = "et.netale.litloop"
    compileSdk {
        version = release(36) {
            minorApiLevel = 1
        }
    }

    val buildVersionCode = System.getenv("LITLOOP_VERSION_CODE")?.toIntOrNull()

    // Telegram Login SDK: the client id is the bot's numeric id
    // (the TELEGRAM_BOT_TOKEN prefix, matching the Rails side).
    val telegramLoginClientId = providers.gradleProperty("TELEGRAM_LOGIN_CLIENT_ID")
        .orElse(providers.environmentVariable("TELEGRAM_LOGIN_CLIENT_ID"))
        .orElse("")
        .get()

    // LINE Login SDK: the channel id, matching the Rails LINE_CHANNEL_ID.
    val lineChannelId = providers.gradleProperty("LINE_CHANNEL_ID")
        .orElse(providers.environmentVariable("LINE_CHANNEL_ID"))
        .orElse("")
        .get()

    // Google Sign-In (Credential Manager): the *Web* OAuth client id, matching
    // the Rails GOOGLE_CLIENT_ID. The id_token is requested for it, so the server
    // checks one audience. The Android OAuth client (package + signing SHA-1) only
    // has to exist in the same Google Cloud project; it is not referenced here.
    val googleWebClientId = providers.gradleProperty("GOOGLE_WEB_CLIENT_ID")
        .orElse(providers.environmentVariable("GOOGLE_WEB_CLIENT_ID"))
        .orElse("")
        .get()

    // Better Stack Error Tracking via the Sentry Android SDK.
    val sentryDsn = providers.gradleProperty("SENTRY_DSN")
        .orElse(providers.environmentVariable("SENTRY_DSN"))
        .orElse("https://po929yRo9WHDo4VLqzbzh2ZT@s2912116.us-west-2a.betterstackdata.com/2912116")
        .get()

    // Debug builds may target a dev server, e.g. LITLOOP_BASE_URL=http://10.0.2.2:3000/
    // in ~/.gradle/gradle.properties for the emulator. Release always uses production.
    val productionBaseUrl = "https://litloop.club/"
    val debugBaseUrl = providers.gradleProperty("LITLOOP_BASE_URL")
        .orElse(providers.environmentVariable("LITLOOP_BASE_URL"))
        .orElse(productionBaseUrl)
        .get()

    defaultConfig {
        applicationId = "et.netale.litloop"
        minSdk = 28
        targetSdk = 36
        versionCode = buildVersionCode ?: 1
        versionName = "1.0" + (buildVersionCode?.let { ".$it" } ?: "")

        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        buildConfigField("String", "TELEGRAM_LOGIN_CLIENT_ID", "\"$telegramLoginClientId\"")
        buildConfigField("String", "LINE_CHANNEL_ID", "\"$lineChannelId\"")
        buildConfigField("String", "GOOGLE_WEB_CLIENT_ID", "\"$googleWebClientId\"")
        buildConfigField("String", "SENTRY_DSN", "\"$sentryDsn\"")
        buildConfigField("String", "BASE_URL", "\"$productionBaseUrl\"")
    }

    val uploadKeystore = System.getenv("LITLOOP_UPLOAD_KEYSTORE")

    buildFeatures {
        buildConfig = true
    }

    signingConfigs {
        create("release") {
            storeFile = uploadKeystore?.let { file(it) }
            storePassword = System.getenv("LITLOOP_UPLOAD_KEYSTORE_PASSWORD")
            keyAlias = System.getenv("LITLOOP_UPLOAD_KEY_ALIAS")
            keyPassword = System.getenv("LITLOOP_UPLOAD_KEY_PASSWORD")
        }
    }

    buildTypes {
        debug {
            buildConfigField("String", "BASE_URL", "\"$debugBaseUrl\"")
        }
        release {
            if (uploadKeystore != null) {
                signingConfig = signingConfigs.getByName("release")
            }
            isMinifyEnabled = false
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }
}

dependencies {
    implementation(libs.androidx.activity.ktx)
    implementation(libs.androidx.appcompat)
    implementation(libs.androidx.constraintlayout)
    implementation("dev.hotwire:core:1.2.0")
    implementation("dev.hotwire:navigation-fragments:1.2.0")
    implementation("org.telegram:login-sdk:1.0.0")
    implementation("com.linecorp.linesdk:linesdk:5.13.0")
    implementation("androidx.credentials:credentials:1.5.0")
    implementation("androidx.credentials:credentials-play-services-auth:1.5.0")
    implementation("com.google.android.libraries.identity.googleid:googleid:1.1.1")
    implementation("androidx.core:core-splashscreen:1.0.1")
    implementation(libs.androidx.core.ktx)
    implementation(libs.material)
    implementation(libs.sentry.android)
    testImplementation(libs.junit)
    androidTestImplementation(libs.androidx.espresso.core)
    androidTestImplementation(libs.androidx.junit)
}
