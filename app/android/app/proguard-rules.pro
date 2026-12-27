# WorkManager (používá ho ML Kit) vytváří databázi Room přes reflexi
# z třídy WorkDatabase_Impl. Bez těchto pravidel ji R8 v release sestavení
# odstraní a aplikace spadne hned při spuštění
# („Failed to create an instance of androidx.work.impl.WorkDatabase“).
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
-keep class androidx.work.** { *; }
-keep class androidx.room.** { *; }

# ML Kit (přepis rukopisu) hledá své komponenty podle jmen v manifestu.
# R8 je přejmenoval, plugin se pak nezaregistroval („MissingPluginException
# vision#manageInkModels“) a přepis rukopisu nefungoval.
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_** { *; }
-keep class com.google.firebase.components.** { *; }
-keep class * implements com.google.firebase.components.ComponentRegistrar { *; }
-keep class com.google_mlkit_** { *; }
