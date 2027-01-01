# Preserve WorkManager & Room classes instantiated via reflection on startup
# (required by google_mobile_ads -> play-services-ads -> androidx.work).
-keep class androidx.work.** { *; }
-keep class androidx.room.** { *; }
-keep class androidx.startup.** { *; }
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class * extends androidx.work.ListenableWorker { *; }

# Preserve Google Mobile Ads & Play Billing reflection classes
-keep class com.google.android.gms.ads.** { *; }
-dontwarn com.google.android.gms.ads.**
-keep class com.android.billingclient.** { *; }
-dontwarn com.android.billingclient.**

# Preserve Flutter plugins used at startup / ads / billing / browser launch
-keep class io.flutter.plugins.googlemobileads.** { *; }
-keep class io.flutter.plugins.inapppurchase.** { *; }
-keep class io.flutter.plugins.urllauncher.** { *; }
-keep class com.bagusanugrah.untouchdesk.** { *; }

# Preserve MLKit barcode scanner classes
-keep class com.google.mlkit.** { *; }
-dontwarn com.google.mlkit.**
