package com.hienao.windtorrent.edition

import android.app.Activity
import com.google.android.gms.ads.AdSize
import com.google.android.gms.ads.MobileAds
import com.google.android.ump.ConsentInformation
import com.google.android.ump.ConsentRequestParameters
import com.google.android.ump.UserMessagingPlatform
import com.hienao.windtorrent.BuildConfig
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.atomic.AtomicBoolean

class EditionBridge(private val activity: Activity) {
    private val initialized = AtomicBoolean(false)

    fun register(flutterEngine: FlutterEngine) {
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ADVERTISING_CHANNEL,
        ).setMethodCallHandler(::handleAdvertisingCall)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            LICENSING_CHANNEL,
        ).setMethodCallHandler { call, result ->
            if (call.method == "check") {
                result.success("notRequired")
            } else {
                result.notImplemented()
            }
        }
        flutterEngine.platformViewsController.registry.registerViewFactory(
            BANNER_VIEW_TYPE,
            OverviewBannerViewFactory(),
        )
    }

    private fun handleAdvertisingCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "prepare" -> prepare(result)
            "showPrivacyOptions" -> showPrivacyOptions(result)
            "bannerHeight" -> {
                val width = call.argument<Int>("width")
                if (width == null || width <= 0) {
                    result.error("invalid_width", "Banner width must be positive.", null)
                    return
                }
                result.success(
                    AdSize.getCurrentOrientationInlineAdaptiveBannerAdSize(
                        activity,
                        width,
                    ).height,
                )
            }
            else -> result.notImplemented()
        }
    }

    private fun prepare(result: MethodChannel.Result) {
        if (!isConfigured) {
            result.error("ads_not_configured", "Free advertising IDs are missing.", null)
            return
        }
        val consentInformation = UserMessagingPlatform.getConsentInformation(activity)
        consentInformation.requestConsentInfoUpdate(
            activity,
            ConsentRequestParameters.Builder().build(),
            {
                UserMessagingPlatform.loadAndShowConsentFormIfRequired(activity) {
                    finishPreparation(consentInformation, result)
                }
            },
            {
                finishPreparation(consentInformation, result)
            },
        )
    }

    private fun showPrivacyOptions(result: MethodChannel.Result) {
        if (!isConfigured) {
            result.error("ads_not_configured", "Free advertising IDs are missing.", null)
            return
        }
        UserMessagingPlatform.showPrivacyOptionsForm(activity) {
            finishPreparation(
                UserMessagingPlatform.getConsentInformation(activity),
                result,
            )
        }
    }

    private fun finishPreparation(
        consentInformation: ConsentInformation,
        result: MethodChannel.Result,
    ) {
        if (!consentInformation.canRequestAds()) {
            result.success(state(consentInformation))
            return
        }
        if (initialized.get()) {
            result.success(state(consentInformation))
            return
        }
        MobileAds.initialize(activity.applicationContext) {
            initialized.set(true)
            activity.runOnUiThread {
                result.success(state(consentInformation))
            }
        }
    }

    private fun state(consentInformation: ConsentInformation): Map<String, Boolean> = mapOf(
        "canRequestAds" to consentInformation.canRequestAds(),
        "privacyOptionsRequired" to
            (consentInformation.privacyOptionsRequirementStatus ==
                ConsentInformation.PrivacyOptionsRequirementStatus.REQUIRED),
        "sdkInitialized" to initialized.get(),
    )

    private val isConfigured: Boolean
        get() = BuildConfig.DEBUG || BuildConfig.ADMOB_BANNER_AD_UNIT_ID.isNotBlank()

    private companion object {
        const val ADVERTISING_CHANNEL = "com.windtorrent/advertising"
        const val LICENSING_CHANNEL = "com.windtorrent/licensing"
        const val BANNER_VIEW_TYPE = "com.windtorrent/overview-banner"
    }
}
