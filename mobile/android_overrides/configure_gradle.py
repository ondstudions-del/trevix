"""Ajusta android/app/build.gradle(.kts) que genera «flutter create» (lo ejecuta build-android.ps1):

- minSdk 23 como mínimo (notas de voz, almacenamiento seguro);
- desugaring de Java 8+ (lo exige flutter_local_notifications);
- firma de release con la clave de TREVIX (variables TREVIX_KEYSTORE y TREVIX_KEYSTORE_PASSWORD), para que cada
  APK nuevo se instale encima del anterior sin perder la sesión;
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


if re.search(r"minSdk\s*=\s*flutter\.minSdkVersion", src):
    src = sub(r"minSdk\s*=\s*flutter\.minSdkVersion", "minSdk = maxOf(flutter.minSdkVersion, 23)", src, "minSdk")
elif "maxOf(flutter.minSdkVersion, 23)" not in src:
    sys.exit("build.gradle.kts: no se pudo ajustar minSdk.")
# Los APK por ABI los genera build-android.ps1 (--split-per-abi); ndk.abiFilters aquí choque con esos splits.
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
if "useLegacyPackaging" not in src and "signingConfigs" in src:
    src = src.replace(
        "signingConfigs {",
        """packaging {
        jniLibs {
            useLegacyPackaging = false
        }
    }

    signingConfigs {""",
        1,
    )
if "isCoreLibraryDesugaringEnabled = true" not in src:
    src = sub(r"compileOptions\s*\{", "compileOptions {\n        isCoreLibraryDesugaringEnabled = true", src, "compileOptions")

already_signed = 'signingConfigs.getByName("release")' in src and "TREVIX_KEYSTORE" in src
if already_signed:
    kts.write_text(src.rstrip() + ("\n" if not src.endswith("\n") else ""), encoding="utf-8")
    print(src)
else:
    signing = '''packaging {
        jniLibs {
            useLegacyPackaging = false
        }
    }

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
    src = sub(r"buildTypes\s*\{", signing, src, "la firma y packaging 16KB")
    src = sub(
        r'signingConfig\s*=\s*signingConfigs\.getByName\("debug"\)',
        'signingConfig = signingConfigs.getByName("release")',
        src,
        "la firma de release",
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
idx = root_src.find("subprojects {")
if idx < 0:
    sys.exit("android/build.gradle.kts: no se encontró el bloque subprojects.")
root_src = root_src[:idx] + force + root_src[idx:]
root.write_text(root_src, encoding="utf-8")
print(root_src)

# La plantilla reserva 8 GB para Gradle; con el demonio de Kotlin y R8 el runner de GitHub se queda sin memoria.
props = pathlib.Path("android/gradle.properties")
lines = [l for l in props.read_text(encoding="utf-8").splitlines() if not l.startswith(("org.gradle.jvmargs", "kotlin.daemon.jvmargs"))]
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
