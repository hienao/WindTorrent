# Room 2.2.5 creates WorkManager's generated database implementation through
# reflection. Keep only the constructor that Room needs while allowing R8 to
# continue optimizing the implementation class and its other members.
-keepclassmembers,allowoptimization class androidx.work.impl.WorkDatabase_Impl {
    public <init>();
}

# Pro deliberately excludes the Advertising ID client while Firebase Analytics
# still contains guarded optional references to it. The Pro manifest also
# disables Advertising ID collection, so these classes are never required.
-dontwarn com.google.android.gms.ads.identifier.AdvertisingIdClient
-dontwarn com.google.android.gms.ads.identifier.AdvertisingIdClient$Info
