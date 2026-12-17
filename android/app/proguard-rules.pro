# Keep app classes and native platform-channel handlers.
-keep class com.ledstudio.app.** { *; }

# Keep Google Play Billing Library API classes.
-keep class com.android.billingclient.api.** { *; }

# Keep Flutter embedding and JNI entrypoints.
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.embedding.** { *; }
-keep class io.flutter.embedding.engine.FlutterJNI { *; }

# Keep AndroidX / Jetpack @Keep annotations.
-keepclassmembers class * {
    @androidx.annotation.Keep *;
}

# Keep SQLite / sqlite3_flutter_libs native JNI classes if present.
-keep class org.sqlite.** { *; }
-keep class com.sun.jna.** { *; }

# FlutterPlayStoreSplitApplication / PlayStoreDeferredComponentManager optional Play Core dependencies.
-dontwarn com.google.android.play.core.splitcompat.SplitCompatApplication
-dontwarn com.google.android.play.core.splitinstall.SplitInstallException
-dontwarn com.google.android.play.core.splitinstall.SplitInstallManager
-dontwarn com.google.android.play.core.splitinstall.SplitInstallManagerFactory
-dontwarn com.google.android.play.core.splitinstall.SplitInstallRequest$Builder
-dontwarn com.google.android.play.core.splitinstall.SplitInstallRequest
-dontwarn com.google.android.play.core.splitinstall.SplitInstallSessionState
-dontwarn com.google.android.play.core.splitinstall.SplitInstallStateUpdatedListener
-dontwarn com.google.android.play.core.tasks.OnFailureListener
-dontwarn com.google.android.play.core.tasks.OnSuccessListener
-dontwarn com.google.android.play.core.tasks.Task
