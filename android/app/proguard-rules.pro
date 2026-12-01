# Flutter embedding & plugin entry points
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.embedding.** { *; }
-keep class io.flutter.plugins.GeneratedPluginRegistrant { *; }

# Keep flutter_local_notifications (uses Gson reflection for scheduled/payload models)
-keep class com.dexterous.flutterlocalnotifications.** { *; }

# Keep generic signatures & annotations for Gson / Firebase / reflection
# Note: Firebase, Google Play Services, Google Sign-In, ML Kit, and CameraX
# automatically bundle their own consumer ProGuard rules. Broad -keep rules on
# com.google.firebase.** or com.google.android.gms.** are intentionally omitted
# so R8 can shrink and obfuscate internal SDK DEX code (Google Play >= 25% target).
-keepattributes Signature
-keepattributes *Annotation*
-keepattributes InnerClasses
-keepattributes EnclosingMethod

# Prevent stripping of classes/members annotated with @Keep
-keep @androidx.annotation.Keep class * { *; }
-keepclassmembers class * {
    @androidx.annotation.Keep *;
}

# ── Fix R8 Missing Classes (Google Play Core) ─────────────────────────
# Flutter menggunakan Play Core API secara opsional (deferred components).
# Karena fitur ini tidak digunakan, kita abaikan saja warning-nya.
-dontwarn com.google.android.play.core.**
-dontwarn com.google.android.play.core.splitcompat.**
-dontwarn com.google.android.play.core.splitinstall.**
-dontwarn com.google.android.play.core.tasks.**
# ──────────────────────────────────────────────────────────────────────
