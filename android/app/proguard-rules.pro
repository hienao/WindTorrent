# Room 2.2.5 creates WorkManager's generated database implementation through
# reflection. Keep only the constructor that Room needs while allowing R8 to
# continue optimizing the implementation class and its other members.
-keepclassmembers,allowoptimization class androidx.work.impl.WorkDatabase_Impl {
    public <init>();
}
