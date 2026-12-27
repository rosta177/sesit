# WorkManager (používá ho ML Kit) vytváří databázi Room přes reflexi
# z třídy WorkDatabase_Impl. Bez těchto pravidel ji R8 v release sestavení
# odstraní a aplikace spadne hned při spuštění
# („Failed to create an instance of androidx.work.impl.WorkDatabase“).
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
-keep class androidx.work.** { *; }
-keep class androidx.room.** { *; }
