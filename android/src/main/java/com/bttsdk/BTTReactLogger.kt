package com.bttsdk

import android.util.Log
import com.bluetriangle.analytics.Logger
import com.facebook.react.bridge.Arguments
import com.facebook.react.bridge.ReactApplicationContext

/**
 * Logger installed into the native SDK when `debug` is enabled.
 *
 * Every line from the native SDK and from this bridge is sent to JS as a [EVENT] event, where
 * `BTTNativeLogger` prints it to the React Native console. This lets customers debug without
 * Android Studio. React Native also copies that console line into logcat (tag `ReactNativeJS`),
 * so a line is written to logcat here only when it could not be sent to JS. Each line appears once.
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
        if (!emit(logLevel, text)) {
            Log.println(logLevel, TAG, text)
        }
    }

    /** Returns whether the line was sent to JS. */
    private fun emit(logLevel: Int, message: String): Boolean {
        // Logging must never break the app.
        return try {
            if (!reactContext.hasActiveReactInstance()) return false
            val log = Arguments.createMap().apply {
                putString("platform", "android")
                putString("level", levelName(logLevel))
                putString("message", message)
                putDouble("timestamp", System.currentTimeMillis().toDouble())
            }
            reactContext.emitDeviceEvent(EVENT, log)
            true
        } catch (e: Exception) {
            Log.w(TAG, "Unable to forward log to JS: ${e.message}")
            false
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
