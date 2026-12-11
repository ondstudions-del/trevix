# Reglas R8 / ProGuard para TREVIX (Android release).
# Conserva puntos de entrada JNI/reflexión de Flutter, Agora, LiveKit/WebRTC, Firebase, MLKit, Play Billing y la app.

-keep class com.ondsc.trevix.** { *; }
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.embedding.** { *; }
-dontwarn com.google.android.play.core.**

# Agora RTC + Iris (callbacks JNI)
-keep class io.agora.** { *; }
-keep class com.agora.** { *; }
-dontwarn io.agora.**
-dontwarn com.agora.**

# LiveKit + WebRTC (callbacks JNI)
-keep class org.webrtc.** { *; }
-keep class io.livekit.** { *; }
-keep class com.cloudwebrtc.** { *; }
-dontwarn org.webrtc.**
-dontwarn io.livekit.**
-dontwarn com.cloudwebrtc.**

# Firebase Messaging y Google Play Services / Billing / MLKit
-keep class com.google.firebase.** { *; }
-keep class com.google.mlkit.** { *; }
-keep class com.android.billingclient.** { *; }
-dontwarn com.google.firebase.**
-dontwarn com.google.mlkit.**
-dontwarn com.android.billingclient.**
-dontwarn com.google.errorprone.**
-dontwarn javax.annotation.**
-dontwarn org.slf4j.**

# WorkManager y CameraX / ExoPlayer / Media3
-keep class androidx.work.** { *; }
-keep class androidx.camera.** { *; }
-keep class androidx.media3.** { *; }
-dontwarn androidx.camera.**
-dontwarn androidx.media3.**

# Conserva métodos nativos JNI y anotaciones de reflexión
-keepclasseswithmembernames class * {
    native <methods>;
}
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod
