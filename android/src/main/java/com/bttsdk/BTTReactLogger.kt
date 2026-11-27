package com.bttsdk

import android.util.Log
import com.bluetriangle.analytics.Logger
import com.facebook.react.bridge.Arguments
import com.facebook.react.bridge.ReactApplicationContext

/**
 * Logger installed into the native SDK when `debug` is enabled.
 *
 * Every line from the native SDK and from this bridge is written to logcat (as the SDK's own
 * logger does) and also sent to JS as a [EVENT] event, where `BTTNativeLogger` prints it to the
 * React Native / Metro console. This lets customers debug without Android Studio.
 *
 * The SDK drops the logger in non-debuggable (release) apps, so nothing is forwarded there.
 */
internal class BTTReactLogger(
    private val reactContext: ReactApplicationContext,
    private val minLevel: Int
) : Logger() {

    override fun log(logLevel: Int, message: String) = log(logLevel, null, message)

    override fun log(logLevel: Int, throwable: Throwable?, message: String) {
        if (logLevel < minLevel) return
        val text = if (throwable == null) message else "$message\n${Log.getStackTraceString(throwable)}"
        Log.println(logLevel, TAG, text)
        emit(logLevel, text)
    }

    private fun emit(logLevel: Int, message: String) {
        // Logging must never break the app.
        try {
            if (!reactContext.hasActiveReactInstance()) return
            val log = Arguments.createMap().apply {
                putString("platform", "android")
                putString("level", levelName(logLevel))
                putString("message", message)
                putDouble("timestamp", System.currentTimeMillis().toDouble())
            }
            reactContext.emitDeviceEvent(EVENT, log)
        } catch (e: Exception) {
            Log.w(TAG, "Unable to forward log to JS: ${e.message}")
        }
    }

    private fun levelName(logLevel: Int) = when (logLevel) {
        Log.VERBOSE -> "verbose"
        Log.INFO -> "info"
        Log.WARN -> "warn"
        Log.ERROR, Log.ASSERT -> "error"
        else -> "debug"
    }

    companion object {
        /** Must match `NATIVE_LOG_EVENT` in src/BTTNativeLogger.tsx. */
        const val EVENT = "BttSdkNativeLog"
        private const val TAG = "BlueTriangle"
    }
}
