package com.hienao.windtorrent.edition

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.util.Base64
import com.android.vending.licensing.ILicenseResultListener
import com.android.vending.licensing.ILicensingService
import java.nio.charset.StandardCharsets
import java.security.KeyFactory
import java.security.PublicKey
import java.security.SecureRandom
import java.security.Signature
import java.security.spec.X509EncodedKeySpec
import java.util.concurrent.atomic.AtomicBoolean

enum class PlayLicenseResult(val wireValue: String) {
    Licensed("licensed"),
    NotLicensed("notLicensed"),
    NotMarketManaged("notMarketManaged"),
    ServiceUnavailable("serviceUnavailable"),
    InvalidResponse("notLicensed"),
    InvalidPublicKey("misconfigured"),
}

class PlayLicenseVerifier(context: Context) {
    private val appContext = context.applicationContext

    fun check(
        publicKeyBase64: String,
        packageName: String,
        versionCode: String,
        callback: (PlayLicenseResult) -> Unit,
    ) {
        val publicKey = decodePublicKey(publicKeyBase64)
        if (publicKey == null) {
            callback(PlayLicenseResult.InvalidPublicKey)
            return
        }

        val nonce = SecureRandom().nextInt().toLong()
        val finished = AtomicBoolean(false)
        var bound = false
        lateinit var connection: ServiceConnection
        val handler = Handler(Looper.getMainLooper())

        fun complete(result: PlayLicenseResult) {
            if (!finished.compareAndSet(false, true)) return
            handler.removeCallbacksAndMessages(null)
            if (bound) runCatching { appContext.unbindService(connection) }
            handler.post { callback(result) }
        }

        val listener = object : ILicenseResultListener.Stub() {
            override fun verifyLicense(responseCode: Int, signedData: String?, signature: String?) {
                complete(
                    validateResponse(
                        publicKey,
                        nonce,
                        packageName,
                        versionCode,
                        responseCode,
                        signedData,
                        signature,
                    ),
                )
            }
        }
        connection = object : ServiceConnection {
            override fun onServiceConnected(name: ComponentName?, service: IBinder?) {
                runCatching {
                    ILicensingService.Stub.asInterface(service)
                        .checkLicense(nonce, packageName, listener)
                }.onFailure { complete(PlayLicenseResult.ServiceUnavailable) }
            }

            override fun onServiceDisconnected(name: ComponentName?) = Unit
            override fun onBindingDied(name: ComponentName?) = complete(PlayLicenseResult.ServiceUnavailable)
            override fun onNullBinding(name: ComponentName?) = complete(PlayLicenseResult.ServiceUnavailable)
        }

        val intent = Intent(LICENSING_SERVICE_ACTION).setPackage(PLAY_STORE_PACKAGE)
        bound = runCatching {
            appContext.bindService(intent, connection, Context.BIND_AUTO_CREATE)
        }.getOrDefault(false)
        if (!bound) {
            complete(PlayLicenseResult.ServiceUnavailable)
            return
        }
        handler.postDelayed(
            { complete(PlayLicenseResult.ServiceUnavailable) },
            TIMEOUT_MILLIS,
        )
    }

    private fun validateResponse(
        publicKey: PublicKey,
        nonce: Long,
        packageName: String,
        versionCode: String,
        responseCode: Int,
        signedData: String?,
        signature: String?,
    ): PlayLicenseResult {
        if (responseCode == RESPONSE_NOT_MARKET_MANAGED) return PlayLicenseResult.NotMarketManaged
        if (responseCode !in SIGNED_RESPONSE_CODES) return PlayLicenseResult.ServiceUnavailable
        if (signedData.isNullOrBlank() || signature.isNullOrBlank()) return PlayLicenseResult.InvalidResponse

        val signatureValid = runCatching {
            Signature.getInstance("SHA1withRSA").run {
                initVerify(publicKey)
                update(signedData.toByteArray(StandardCharsets.UTF_8))
                verify(Base64.decode(signature, Base64.DEFAULT))
            }
        }.getOrDefault(false)
        if (!signatureValid) return PlayLicenseResult.InvalidResponse

        val fields = signedData.substringBefore(':').split('|')
        if (fields.size < 6) return PlayLicenseResult.InvalidResponse
        val returnedCode = fields[0].toIntOrNull() ?: return PlayLicenseResult.InvalidResponse
        val returnedNonce = fields[1].toLongOrNull() ?: return PlayLicenseResult.InvalidResponse
        if (
            returnedCode != responseCode ||
            returnedNonce != nonce ||
            fields[2] != packageName ||
            fields[3] != versionCode ||
            fields[4].isBlank()
        ) return PlayLicenseResult.InvalidResponse

        return if (responseCode == RESPONSE_LICENSED || responseCode == RESPONSE_LICENSED_OLD_KEY) {
            PlayLicenseResult.Licensed
        } else {
            PlayLicenseResult.NotLicensed
        }
    }

    private fun decodePublicKey(value: String): PublicKey? = runCatching {
        KeyFactory.getInstance("RSA").generatePublic(
            X509EncodedKeySpec(Base64.decode(value, Base64.DEFAULT)),
        )
    }.getOrNull()

    private companion object {
        const val TIMEOUT_MILLIS = 10_000L
        const val LICENSING_SERVICE_ACTION = "com.android.vending.licensing.ILicensingService"
        const val PLAY_STORE_PACKAGE = "com.android.vending"
        const val RESPONSE_LICENSED = 0
        const val RESPONSE_NOT_LICENSED = 1
        const val RESPONSE_LICENSED_OLD_KEY = 2
        const val RESPONSE_NOT_MARKET_MANAGED = 3
        val SIGNED_RESPONSE_CODES = setOf(
            RESPONSE_LICENSED,
            RESPONSE_NOT_LICENSED,
            RESPONSE_LICENSED_OLD_KEY,
        )
    }
}
