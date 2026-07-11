# ─────────────────────────────────────────────────────────────────────────────
# R8 / ProGuard keep rules for release (minified) builds.
#
# AGP 9 shrinks/obfuscates release builds by default, so R8 runs in full mode.
# In full mode a reference to a class that isn't on the classpath is a hard
# error, not a warning — which is what broke `assembleRelease`. R8 lists the
# exact missing references in build/app/outputs/mapping/release/missing_rules.txt.
# ─────────────────────────────────────────────────────────────────────────────

# ── eSewa payment SDK ────────────────────────────────────────────────────────
# The native SDK (esewasdk-release.aar) and its Flutter wrapper pass @Parcelize
# models between Activities and resolve classes reflectively. Keep them whole so
# obfuscation can never break a live payment.
-keep class com.f1soft.esewasdk.** { *; }
-keep class com.f1soft.esewa.esewa_flutter_sdk.** { *; }

# @Parcelize is a compile-time annotation; the generated Parcelable code lives
# inside the classes kept above, but the annotation type itself is not bundled.
-dontwarn kotlinx.parcelize.Parcelize
-keepclassmembers class * implements android.os.Parcelable {
    public static final ** CREATOR;
}

# ── OkHttp (bundled by the eSewa SDK) ────────────────────────────────────────
# OkHttp optionally integrates with alternative TLS providers if they are on the
# classpath. They are not, so these references are safe to ignore.
-dontwarn org.bouncycastle.jsse.**
-dontwarn org.conscrypt.**
-dontwarn org.openjsse.**
-dontwarn okhttp3.internal.platform.**
