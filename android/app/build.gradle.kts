import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Assinatura de release: lida de android/key.properties (local) ou criada pelo
// GitHub Actions a partir dos secrets. Nunca versione a keystore nem esse arquivo.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}
val hasReleaseKeystore = keystorePropertiesFile.exists()

// Chaves locais do .env na raiz do projeto (modelo em .env.example). Uma
// variável de ambiente com o mesmo nome, como no GitHub Actions, tem prioridade.
val dotEnv = Properties()
val dotEnvFile = rootProject.file("../.env")
if (dotEnvFile.exists()) {
    FileInputStream(dotEnvFile).use { dotEnv.load(it) }
}
fun secret(name: String): String =
    System.getenv(name)?.takeIf { it.isNotBlank() } ?: dotEnv.getProperty(name).orEmpty().trim()

android {
    namespace = "com.safereenzone.safereen_hub"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    sourceSets.getByName("main").res.srcDir("../../assets/android_res")

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.safereenzone.safereen_hub"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        // Chave do GIPHY usada na busca de GIFs do teclado (opcional).
        manifestPlaceholders["giphyApiKey"] = secret("GIPHY_API_KEY")
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    // Bibliotecas nativas comprimidas: download bem menor (em troca, o Android
    // as extrai ao instalar).
    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }

    buildTypes {
        release {
            // Sem key.properties (ex.: `flutter run --release` num PC novo) cai
            // para a chave de debug. APKs assim NÃO atualizam o app instalado.
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}

// O APK de release é só para celulares de 64 bits (arm64-v8a). Fica aqui, e não
// em abiFilters, porque o plugin do Flutter sobrescreve o abiFilters; e só no
// release, porque o emulador usa x86_64 no debug.
androidComponents {
    onVariants(selector().withBuildType("release")) { variant ->
        variant.packaging.jniLibs.excludes.addAll("lib/x86/**", "lib/x86_64/**", "lib/armeabi-v7a/**")
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
    implementation("androidx.core:core-ktx:1.13.1")
    implementation("androidx.emoji2:emoji2-emojipicker:1.5.0")
    implementation("androidx.recyclerview:recyclerview:1.3.2")
    testImplementation("junit:junit:4.13.2")
    androidTestImplementation("androidx.test:runner:1.6.2")
    androidTestImplementation("androidx.test.ext:junit:1.2.1")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
