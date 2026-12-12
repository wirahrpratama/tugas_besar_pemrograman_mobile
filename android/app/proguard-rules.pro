# Flutter Wrapper & Embedding
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.embedding.** { *; }
-dontwarn io.flutter.embedding.**

# Annotations & Serialization
-keepattributes Signature
-keepattributes *Annotation*

# Firebase Auth & Cloud Firestore
-keep class com.google.firebase.** { *; }
-keep class com.google.firestore.** { *; }

# mobile_scanner & ML Kit Barcode Scanning
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.vision.** { *; }
-keep class dev.steenbakker.mobile_scanner.** { *; }
-dontwarn com.google.mlkit.**

# Compile-only annotations not bundled at runtime
-dontwarn javax.annotation.**
-dontwarn org.codehaus.mojo.animal_sniffer.**
