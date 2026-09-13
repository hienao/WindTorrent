package com.hienao.windtorrent.edition

import android.app.Activity
import com.hienao.windtorrent.BuildConfig
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class EditionBridge(private val activity: Activity) {
    fun register(flutterEngine: FlutterEngine) {
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ADVERTISING_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "prepare", "showPrivacyOptions" -> result.success(
                    mapOf(
                        "canRequestAds" to false,
                        "privacyOptionsRequired" to false,
                        "sdkInitialized" to false,
                    ),
                )
                "bannerHeight" -> result.error(
                    "ads_unavailable",
                    "WindTorrent Pro does not contain an advertising SDK.",
                    null,
                )
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            LICENSING_CHANNEL,
        ).setMethodCallHandler { call, result ->
            if (call.method != "check") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            if (BuildConfig.DEBUG) {
                result.success("debugLicensed")
                return@setMethodCallHandler
            }
            if (BuildConfig.PRO_LICENSE_PUBLIC_KEY.isBlank()) {
                result.success("misconfigured")
                return@setMethodCallHandler
            }
            PlayLicenseVerifier(activity).check(
                publicKeyBase64 = BuildConfig.PRO_LICENSE_PUBLIC_KEY,
                packageName = BuildConfig.APPLICATION_ID,
                versionCode = BuildConfig.VERSION_CODE.toString(),
            ) { licenseResult -> result.success(licenseResult.wireValue) }
        }
    }

    private companion object {
        const val ADVERTISING_CHANNEL = "com.windtorrent/advertising"
        const val LICENSING_CHANNEL = "com.windtorrent/licensing"
    }
}
