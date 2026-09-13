package com.hienao.windtorrent.edition

import android.content.Context
import android.util.Log
import android.view.View
import com.google.android.gms.ads.AdListener
import com.google.android.gms.ads.AdRequest
import com.google.android.gms.ads.AdSize
import com.google.android.gms.ads.AdView
import com.google.android.gms.ads.LoadAdError
import com.hienao.windtorrent.BuildConfig
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

class OverviewBannerViewFactory : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val parameters = args as? Map<*, *>
            ?: throw IllegalArgumentException("Overview banner parameters are required.")
        val width = parameters["width"] as? Int
            ?: throw IllegalArgumentException("Overview banner width is required.")
        return OverviewBannerPlatformView(context, width)
    }
}

private class OverviewBannerPlatformView(context: Context, width: Int) : PlatformView {
    private val adView = AdView(context).apply {
        adUnitId = if (BuildConfig.DEBUG) TEST_BANNER_AD_UNIT_ID else BuildConfig.ADMOB_BANNER_AD_UNIT_ID
        setAdSize(AdSize.getCurrentOrientationInlineAdaptiveBannerAdSize(context, width))
        adListener = object : AdListener() {
            override fun onAdFailedToLoad(error: LoadAdError) {
                Log.w(TAG, "Overview banner failed: ${error.code}: ${error.message}")
            }
        }
        loadAd(AdRequest.Builder().build())
    }

    override fun getView(): View = adView

    override fun dispose() {
        adView.destroy()
    }

    private companion object {
        const val TAG = "OverviewBanner"
        const val TEST_BANNER_AD_UNIT_ID = "ca-app-pub-3940256099942544/9214589741"
    }
}
