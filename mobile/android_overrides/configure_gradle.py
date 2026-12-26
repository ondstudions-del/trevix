"""Ajusta android/app/build.gradle(.kts) que genera «flutter create» (lo ejecuta build-android.ps1):

- minSdk 23 como mínimo (notas de voz, almacenamiento seguro);
- desugaring de Java 8+ (lo exige flutter_local_notifications);
- firma de release con la clave de TREVIX (variables TREVIX_KEYSTORE y TREVIX_KEYSTORE_PASSWORD), para que cada
  APK nuevo se instale encima del anterior sin perder la sesión;
- R8 (isMinifyEnabled + isShrinkResources) y exclusión de extensiones opcionales no usadas de Agora (~36 MB menos
  por ABI sin afectar la reproducción de lives OBS);
- Firebase Cloud Messaging para los avisos push (sin el plugin de google-services: los datos llegan del servidor).

Falla con un mensaje claro si la plantilla cambió y no encuentra lo que debe ajustar.
"""
import pathlib
import re
import sys

app = pathlib.Path("android/app")
kts = app / "build.gradle.kts"
if not kts.exists():
    sys.exit("No se encontró android/app/build.gradle.kts (¿cambió la plantilla de Flutter?).")
src = kts.read_text(encoding="utf-8")


def sub(pattern: str, repl: str, text: str, what: str, flags: int = 0) -> str:
    new, n = re.subn(pattern, repl, text, count=1, flags=flags)
    if n != 1:
        sys.exit(f"build.gradle.kts: no se pudo ajustar {what}.")
    return new


PACKAGING_BLOCK = """packaging {
        jniLibs {
            // Solo el APK (tareas assemble*): .so comprimidas, descarga ~50 % menor.
            // El AAB las deja sin comprimir: Google Play ya optimiza la descarga por dispositivo.
            useLegacyPackaging = gradle.startParameter.taskNames.any { it.contains("assemble", ignoreCase = true) }
            // Extensiones opcionales de Agora que TREVIX no usa (solo audiencia live OBS: audio/video básico).
            // Ninguna biblioteca base depende de ellas (verificado con llvm-readelf). Ahorra ~36 MB por ABI.
            excludes += setOf(
                "**/libagora_ai_echo_cancellation_extension.so",
                "**/libagora_ai_noise_suppression_extension.so",
                "**/libagora_audio_beauty_extension.so",
                "**/libagora_clear_vision_extension.so",
                "**/libagora_content_inspect_extension.so",
                "**/libagora_face_capture_extension.so",
                "**/libagora_face_detection_extension.so",
                "**/libagora_lip_sync_extension.so",
                "**/libagora_screen_capture_extension.so",
                "**/libagora_segmentation_extension.so",
                "**/libagora_spatial_audio_extension.so",
                "**/libagora_video_av1_encoder_extension.so",
                "**/libagora_video_encoder_extension.so",
                "**/libagora_video_quality_analyzer_extension.so",
            )
        }
        resources {
            excludes += setOf(
                "DebugProbesKt.bin",
                "META-INF/*.kotlin_module",
                "META-INF/LICENSE*",
                "META-INF/NOTICE*",
                "META-INF/AL2.0",
                "META-INF/LGPL2.1",
            )
        }
    }"""

RELEASE_BLOCK = """release {
            signingConfig = signingConfigs.getByName("release")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }"""

if re.search(r"minSdk\s*=\s*flutter\.minSdkVersion", src):
    src = sub(r"minSdk\s*=\s*flutter\.minSdkVersion", "minSdk = maxOf(flutter.minSdkVersion, 23)", src, "minSdk")
elif "maxOf(flutter.minSdkVersion, 23)" not in src:
    sys.exit("build.gradle.kts: no se pudo ajustar minSdk.")

# Los APK por ABI los genera build-android.ps1 (--split-per-abi); ndk.abiFilters aquí choca con esos splits.
src = re.sub(
    r"\n        ndk \{\n            abiFilters \+= listOf\(\"armeabi-v7a\", \"arm64-v8a\"\)\n        \}",
    "",
    src,
    count=1,
)

# NDK r28+: bibliotecas nativas alineadas a 16 KB (requisito de Google Play en dispositivos Android 15+).
if re.search(r"ndkVersion\s*=", src):
    src = re.sub(r'ndkVersion\s*=\s*[^\n]+', 'ndkVersion = "28.2.13676358"', src, count=1)
else:
    src = sub(
        r"(android\s*\{)",
        r'\1\n    ndkVersion = "28.2.13676358"',
        src,
        "ndkVersion",
    )

if "isCoreLibraryDesugaringEnabled = true" not in src:
    src = sub(r"compileOptions\s*\{", "compileOptions {\n        isCoreLibraryDesugaringEnabled = true", src, "compileOptions")

# Actualiza o inserta el bloque packaging (idempotente).
if re.search(r"packaging\s*\{", src):
    # Reemplaza bloque packaging completo hasta justo antes de signingConfigs {
    src = sub(
        r"packaging\s*\{[\s\S]*?(?=\n\s*signingConfigs\s*\{)",
        PACKAGING_BLOCK + "\n",
        src,
        "packaging existente",
    )

already_signed = 'signingConfigs.getByName("release")' in src and "TREVIX_KEYSTORE" in src
if already_signed:
    if "packaging {" not in src and "signingConfigs {" in src:
        src = src.replace("signingConfigs {", PACKAGING_BLOCK + "\n\n    signingConfigs {", 1)
    if "isMinifyEnabled = true" not in src:
        src = sub(
            r'release\s*\{[\s\S]*?signingConfig\s*=\s*signingConfigs\.getByName\("release"\)[\s\S]*?\}',
            RELEASE_BLOCK,
            src,
            "R8 en release",
        )
    kts.write_text(src.rstrip() + ("\n" if not src.endswith("\n") else ""), encoding="utf-8")
    print(src)
else:
    signing = (
        PACKAGING_BLOCK
        + '''

    signingConfigs {
        create("release") {
            val keystore = System.getenv("TREVIX_KEYSTORE")
            if (keystore.isNullOrEmpty() || !file(keystore).exists()) {
                throw GradleException("Falta la clave de firma de TREVIX (TREVIX_KEYSTORE).")
            }
            storeFile = file(keystore)
            storePassword = System.getenv("TREVIX_KEYSTORE_PASSWORD")
            keyAlias = "trevix"
            keyPassword = System.getenv("TREVIX_KEYSTORE_PASSWORD")
        }
    }

    buildTypes {'''
    )
    src = sub(r"buildTypes\s*\{", signing, src, "la firma y packaging 16KB")
    src = sub(
        r'release\s*\{[\s\S]*?signingConfig\s*=\s*signingConfigs\.getByName\("debug"\)[\s\S]*?\}',
        RELEASE_BLOCK,
        src,
        "la firma y R8 de release",
    )

    src = src.rstrip() + '''

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // Avisos push (Push*.kt, Fcm.kt): Firebase se inicia con los datos del servidor, sin google-services.json.
    implementation("com.google.firebase:firebase-messaging:24.1.0")
}
'''
    kts.write_text(src, encoding="utf-8")
    print(src)

# Plugins que aún compilan contra un SDK antiguo: Flutter exige compilar contra el SDK 36 o posterior.
root = pathlib.Path("android/build.gradle.kts")
if not root.exists():
    sys.exit("No se encontró android/build.gradle.kts.")
root_src = root.read_text(encoding="utf-8")
# screen_protector solo aplica el plugin de Kotlin con AGP < 9 y cuenta con el Kotlin integrado de AGP 9, que la
# plantilla desactiva (android.builtInKotlin=false): sin esto su clase no se compila y falla el registro de plugins.
force = '''subprojects {
    afterEvaluate {
        val android = extensions.findByName("android")
        if (android is com.android.build.gradle.LibraryExtension) {
            if ((android.compileSdk ?: 0) < 36) {
                android.compileSdk = 36
            }
            android.lint.checkReleaseBuilds = false
        }
    }
    if (name == "screen_protector") {
        pluginManager.withPlugin("com.android.library") {
            pluginManager.apply("org.jetbrains.kotlin.android")
            tasks.withType(org.jetbrains.kotlin.gradle.tasks.KotlinJvmCompile::class.java).configureEach {
                compilerOptions.jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
            }
        }
    }
}

'''
if 'if (name == "screen_protector")' not in root_src:
    idx = root_src.find("subprojects {")
    if idx < 0:
        sys.exit("android/build.gradle.kts: no se encontró el bloque subprojects.")
    root_src = root_src[:idx] + force + root_src[idx:]
    root.write_text(root_src, encoding="utf-8")
print(root_src)

# La plantilla reserva 8 GB para Gradle; con el demonio de Kotlin y R8 el runner de GitHub se queda sin memoria.
props = pathlib.Path("android/gradle.properties")
lines = [
    l
    for l in props.read_text(encoding="utf-8").splitlines()
    if not l.startswith((
        "org.gradle.jvmargs",
        "kotlin.daemon.jvmargs",
        "android.bundle.enableUncompressedNativeLibs",
        "android.lint.checkReleaseBuilds",
        "android.experimental.disableLintVital",
    ))
]
lines += [
    "org.gradle.jvmargs=-Xmx4g -XX:MaxMetaspaceSize=1g -XX:+HeapDumpOnOutOfMemoryError",
    "kotlin.daemon.jvmargs=-Xmx2g",
    # Compatibilidad Google Play: páginas de memoria de 16 KB en dispositivos de 64 bits.
    "android.bundle.enableUncompressedNativeLibs=true",
    "android.lint.checkReleaseBuilds=false",
    # Evita lintVitalAnalyzeRelease (en Windows a menudo falla por JAR bloqueado).
    "android.experimental.disableLintVital=true",
]
props.write_text("\n".join(lines) + "\n", encoding="utf-8")
print(props.read_text(encoding="utf-8"))
