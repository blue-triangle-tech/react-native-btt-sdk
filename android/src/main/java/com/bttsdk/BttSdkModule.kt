package com.bttsdk

import com.facebook.react.bridge.ReactApplicationContext
import com.facebook.react.modules.core.DeviceEventManagerModule
import com.facebook.react.bridge.ReactContextBaseJavaModule
import com.facebook.react.bridge.ReactMethod
import com.facebook.react.bridge.Promise
import android.app.Application
import android.util.Log
import com.bluetriangle.analytics.BlueTriangleConfiguration
import com.bluetriangle.analytics.IConfigListener
import com.bluetriangle.analytics.SdkConfiguration
import com.bluetriangle.analytics.Timer
import com.bluetriangle.analytics.Tracker
import com.bluetriangle.analytics.event.CrashSource
import com.bluetriangle.analytics.networkcapture.CapturedRequest
import com.bluetriangle.analytics.networkcapture.RequestType
import com.facebook.react.bridge.Arguments
import com.facebook.react.bridge.ReadableMap
import com.facebook.react.bridge.WritableMap
import java.lang.Long.parseLong

class BttSdkModule(reactContext: ReactApplicationContext) :
    ReactContextBaseJavaModule(reactContext), IConfigListener {

    override fun getName() = NAME

    companion object {
        const val NAME = "BttSdk"
        const val SDK_CONFIGURATION_CHANGE = "SdkConfigurationChange"
    }

    @ReactMethod
    fun bttConfigure(dictionary: ReadableMap, promise: Promise) {
        val sessionID = dictionary.getString("btt_session_id")

        val config = BlueTriangleConfiguration()
        config.siteId = dictionary.getString("btt_site_id")
        config.isDebug = dictionary.getBoolean("debug")
        if (config.isDebug) {
            // Native SDK and bridge logs go to logcat and to the JS console (see BTTReactLogger).
            config.logger = BTTReactLogger(reactApplicationContext, config.debugLevel)
        }
        config.logger?.debug("bttConfigure: $dictionary")
        config.isTrackCrashesEnabled = dictionary.getString("crashLevel").let { !it.isNullOrEmpty() && it == "1" }
        config.isScreenTrackingEnabled = dictionary.getBoolean("screenTracking")
        config.isTrackAnrEnabled = dictionary.getBoolean("trackAnr")
        config.isPerformanceMonitorEnabled = dictionary.getBoolean("performanceMonitoring")
        config.performanceMonitorIntervalMs =
            dictionary.getDouble("performanceMonitoringInterval").toLong()
        config.isMemoryWarningEnabled = dictionary.getBoolean("memoryWarning")
        config.isTrackNetworkStateEnabled = dictionary.getBoolean("trackNetworkState")
        config.trackAnrIntervalSec = dictionary.getInt("trackAnrIntervalSec")
        config.networkSampleRate = dictionary.getDouble("networkSampleRate")
        config.cacheMemoryLimit = dictionary.getDouble("cacheMemoryLimit").toLong()
        config.cacheExpiryDuration = dictionary.getDouble("cacheExpiryDuration").toLong()
        config.isLaunchTimeEnabled = dictionary.getBoolean("launchTime")

        if (sessionID?.isNotEmpty() == true) {
            config.sessionId = sessionID
        }
        // Must be set before init: used in the User-Agent, config URL and payloads.
        val sdkId = dictionary.getString("sdkId")
        val sdkVersion = dictionary.getString("sdkVersion")
        if (!sdkId.isNullOrEmpty() && !sdkVersion.isNullOrEmpty()) {
            Tracker.setSdkInfo(Tracker.SdkInfo(sdkVersion = sdkVersion, sdkId = sdkId))
        }
        val tracker = Tracker.init(reactApplicationContext.applicationContext as Application, config)
        // On a JS reload, Tracker.init returns the existing tracker and ignores `config`.
        // Install the logger on the configuration the SDK actually uses, bound to this
        // React context (the previous one no longer reaches JS).
        val activeConfig = tracker?.configuration ?: config
        if (config.isDebug && activeConfig.isDebug) {
            activeConfig.logger = BTTReactLogger(reactApplicationContext, activeConfig.debugLevel)
        }

        // Static registration: works even when remote config has disabled tracking (Tracker.instance == null),
        // and immediately delivers the current session's configuration.
        Tracker.setConfigurationListener(this)
        activeConfig.logger?.debug("bttConfigure: done, session ID ${activeConfig.sessionId}")
        promise.resolve(activeConfig.sessionId)
    }

    @ReactMethod
    fun getSessionId(promise: Promise) {
        promise.resolve(Tracker.instance?.configuration?.sessionId)
    }

    //private var timer: Timer?=null
    private var timerMap: MutableMap<String, Timer> = mutableMapOf()
    private var networkTrackerMap: MutableMap<String, CapturedRequest> = mutableMapOf()
    private var screenTrackerMap: MutableMap<String, BTTScreenTracker> = mutableMapOf()

    /** Bridge log, printed with the native SDK logs (see BTTReactLogger). Only when `debug` is on. */
    private fun log(message: String) {
        Tracker.instance?.configuration?.logger?.debug(message)
    }

    fun generateRandomString(length: Int): String {
        val allowedChars = ('A'..'Z') + ('a'..'z') + ('0'..'9')
        return (1..length)
            .map { allowedChars.random() }
            .joinToString("")
    }

    @ReactMethod
    fun bttStartTimer(dictionary: ReadableMap, promise: Promise) {
        val bttPageName = dictionary.getString("btt_page_name")

        log("bttStartTimer: ${dictionary.toHashMap()}")
        val timer = Timer(bttPageName, "")
        timer.start()
        val timerID: String = generateRandomString(10)

        this.timerMap[timerID] = timer

        try {
            val outputMap: WritableMap = Arguments.createMap()
            outputMap.putString("btt_timer_id", timerID)
            promise.resolve(outputMap)
        } catch (e: Exception) {
            promise.reject("ERROR", e.message)
        }
    }

    @ReactMethod
    fun bttStopTimer(dictionary: ReadableMap) {
        log("bttStopTimer: ${dictionary.toHashMap()}")

        val timerID = dictionary.getString("btt_timer_id")

        val timer: Timer? = timerMap[timerID]

        timer?.apply {
            dictionary.runIfHasValue("cartValue", dictionary::getDouble, this::setCartValue)
            dictionary.runIfHasValue("orderTime", dictionary::getString) { setOrderTime(parseLong(it))}
            dictionary.runIfHasValue("orderNumber", dictionary::getString, this::setOrderNumber)
            dictionary.runIfHasValue("brandValue", dictionary::getDouble, this::setBrandValue)
            dictionary.runIfHasValue("cartCount", dictionary::getInt, this::setCartCount)
            dictionary.runIfHasValue("cartCountCheckout", dictionary::getInt, timer::setCartCountCheckout)
        }
        timer?.submit()
        timerMap.remove(timerID)
    }

    /**
     * If the corresponding key is present in the ReadableMap and it's @param retrieve function call's result not null it forwards it to the @param forward function
     */
    private fun <T, U> ReadableMap.runIfHasValue(key:String, retrieve:(String)->T?, forward: (T)-> U) {
        if(hasKey(key)) {
            val result = retrieve(key)
            if(result != null)
                forward(result)
        }
    }

    private fun getScreenTracker(page: String, pageId: String, automated: Boolean): BTTScreenTracker {
        // create a captured request object
        val tracker: BTTScreenTracker? = screenTrackerMap.get(pageId)
        if (tracker == null) {
            val newTracker = BTTScreenTracker(page, automated)
            this.screenTrackerMap[pageId] = newTracker
            return newTracker
        }
        return tracker
    }

    @ReactMethod
    fun loadStarted(page: String, pageId: String) {
        if (!RemoteConfig.enableScreenTracking) return
        val tracker: BTTScreenTracker? = getScreenTracker(page, pageId, true)
        tracker?.onLoadStarted()
        log("loadStarted: $page ($pageId)")
    }

    @ReactMethod
    fun loadFinish(page: String, pageId: String) {
        if (!RemoteConfig.enableScreenTracking) return
        val tracker: BTTScreenTracker? = getScreenTracker(page, pageId, true)
        tracker?.onLoadEnded()
        log("loadFinish: $page ($pageId)")
    }

    @ReactMethod
    fun viewStart(page: String, pageId: String) {
        if (!RemoteConfig.enableScreenTracking) return
        val tracker: BTTScreenTracker? = getScreenTracker(page, pageId, true)
        tracker?.onViewStarted()
        log("viewStart: $page ($pageId)")
    }

    @ReactMethod
    fun viewingEnd(page: String, pageId: String) {
        // Only end a screen that was started; never create a tracker just to end it
        // (its view was skipped while screen tracking was disabled).
        val tracker: BTTScreenTracker = screenTrackerMap[pageId] ?: return
        tracker.onViewEnded()
        log("viewingEnd: $page ($pageId)")
        screenTrackerMap.remove(pageId)
    }

    /** Records one JS thread hang, detected live by the JS watchdog, on an automatic screen. */
    @ReactMethod
    fun reportJSHang(page: String, pageId: String, durationMs: Double) {
        // Only a screen that was started; never create a tracker for a hang.
        val tracker: BTTScreenTracker = screenTrackerMap[pageId] ?: return
        tracker.reportJSHang(durationMs.toLong())
    }

    @ReactMethod
    fun viewingManualStart(page: String, pageId: String) {
        val tracker: BTTScreenTracker? = getScreenTracker(page, pageId, false)
        tracker?.onLoadStarted()
        tracker?.onLoadEnded()
        tracker?.onViewStarted()
        log("viewingManualStart: $page ($pageId)")
    }

     @ReactMethod
    fun viewingManualEnd(page: String, pageId: String) {
        val tracker: BTTScreenTracker? = getScreenTracker(page, pageId, false)
        tracker?.onViewEnded()
        log("viewingManualEnd: $page ($pageId)")
        screenTrackerMap.remove(pageId)
    }

    @ReactMethod
    fun networkTrackerStart(dictionary: ReadableMap, promise: Promise) {

        log("networkTrackerStart: ${dictionary.toHashMap()}")

        val networkUrl = dictionary.getString("networkUrl")
        val requestMethod = dictionary.getString("requestMethod")
        val bodyLength = dictionary.getString("bodyLength")

        // create a captured request object
        val capturedRequest = CapturedRequest()
        capturedRequest.url = networkUrl
        capturedRequest.method = requestMethod

        val networkTrackerID: String = generateRandomString(10)
        this.networkTrackerMap?.put(networkTrackerID, capturedRequest)

        // start timing the request
        capturedRequest.start()

        try {
            val dictionary: WritableMap = Arguments.createMap()

            dictionary.putString("networkTrackerID", networkTrackerID)
            promise.resolve(dictionary)
        } catch (e: Exception) {
            promise.reject("ERROR", e.message)
        }
    }

    @ReactMethod
    fun networkTrackerSubmit(dictionary: ReadableMap) {
        log("networkTrackerSubmit: ${dictionary.toHashMap()}")

        val networkTrackerID = dictionary.getString("networkTrackerID")
        val encodedBodySize = dictionary.getString("encodedBodySize")
        val requestType = dictionary.getString("requestType")
        var responseStatusCode = dictionary.getInt("responseStatusCode")
        if (responseStatusCode == 0) {
            responseStatusCode = 600
        }

        val capturedRequest: CapturedRequest = networkTrackerMap?.get(networkTrackerID) ?: return

        // JS sends "" when the response size is unknown; treat it as 0 (as iOS does).
        capturedRequest?.encodedBodySize = encodedBodySize?.toLongOrNull() ?: 0
        capturedRequest?.requestType = RequestType.fromFilePath(requestType)
        capturedRequest?.responseStatusCode = responseStatusCode

        capturedRequest?.stop()

        // submit the captured request to the tracker instance
        Tracker.instance?.submitCapturedRequest(capturedRequest)
        log("networkTrackerSubmit: statusCode $responseStatusCode, bodyLength ${capturedRequest.encodedBodySize}, requestType ${capturedRequest.requestType}")
        networkTrackerMap.remove(networkTrackerID)

        // Network error: no response (600) or HTTP error status, same rule as the native OkHttp tracking.
        // Sampling (nonFatalErrorSampleRate) and enablement are applied inside reportNetworkError.
        val errorMessage = if (dictionary.hasKey("errorMessage")) dictionary.getString("errorMessage") else null
        if (errorMessage != null || responseStatusCode >= 400) {
            Tracker.instance?.reportNetworkError(
                url = capturedRequest.url ?: "",
                method = capturedRequest.method ?: "",
                statusCode = responseStatusCode,
                statusText = errorMessage,
                source = CrashSource.ReactFetch
            )
        }

    }

    @ReactMethod
    fun setCustomVariable(name: String, value: String) {
        Tracker.instance?.setCustomVariable(name,value)
    }

    @ReactMethod
    fun getCustomVariable(name: String, promise: Promise) {
        promise.resolve(Tracker.instance?.getCustomVariable(name))
    }

    @ReactMethod
    fun getCustomVariables(promise: Promise) {
        val writableMap = Arguments.createMap()

        Tracker.instance?.getCustomVariables().apply {
            this?.forEach {
                writableMap.putString(it.key, it.value)
            }
            promise.resolve(writableMap)
        }
    }

    @ReactMethod
    fun setCustomVariables(variables: ReadableMap) {
        val cv = hashMapOf<String, String>()

        variables.toHashMap().forEach {
            cv[it.key] = it.value.toString()
        }
        Tracker.instance?.setCustomVariables(cv)
    }

    @ReactMethod
    fun clearCustomVariable(name: String){
        Tracker.instance?.clearCustomVariable(name)
    }

    @ReactMethod
    fun clearAllCustomVariables(){
        Tracker.instance?.clearAllCustomVariables()
    }

    @ReactMethod
    fun setAbTestID(value : String?){
        Tracker.instance?.setSessionAbTestIdentifier(value)
    }

    @ReactMethod
    fun setDataCenter(value : String?){
        Tracker.instance?.setSessionDataCenter(value)
    }

    @ReactMethod
    fun setGroupName(value : String?){
        value?.let { Tracker.instance?.setGroupName(it) }
    }

    @ReactMethod
    fun setCampaignName(value : String?){
        Tracker.instance?.setSessionCampaignName(value)
    }

    @ReactMethod
    fun setCampaignMedium(value : String?){
        Tracker.instance?.setSessionCampaignMedium(value)
    }

    @ReactMethod
    fun setCampaignSource(value : String?){
        Tracker.instance?.setSessionCampaignSource(value)
    }

    @ReactMethod
    fun setCustomCategory1(value : String?){
        Tracker.instance?.setCustomCategory1(value)
    }

    @ReactMethod
    fun setCustomCategory2(value : String?){
        Tracker.instance?.setCustomCategory2(value)
    }

    @ReactMethod
    fun setCustomCategory3(value : String?){
        Tracker.instance?.setCustomCategory3(value)
    }

    @ReactMethod
    fun setCustomCategory4(value : String?){
        Tracker.instance?.setCustomCategory4(value)
    }

    @ReactMethod
    fun setCustomCategory5(value : String?){
        Tracker.instance?.setCustomCategory5(value)
    }


    @ReactMethod
    fun trackJsError(title: String, stackTrace: String?, isFatal: Boolean) {
        Tracker.instance?.configuration?.logger?.error("trackJsError: fatal $isFatal, $title")
        Tracker.instance?.trackError(title, stackTrace?.takeIf { it.isNotBlank() })
    }

    /**
     * Log line from the JS SDK (src/Logger.tsx). Written to logcat and forwarded back to the
     * React Native console by [BTTReactLogger], like every other native log. The logger only
     * exists when `debug` is on (and the app is debuggable), so nothing is logged otherwise.
     *
     * @param level "debug", "info", "warn" or "error".
     */
    @ReactMethod
    fun bttLog(level: String, message: String) {
        val logger = Tracker.instance?.configuration?.logger ?: return
        val priority = when (level) {
            "error" -> Log.ERROR
            "warn" -> Log.WARN
            "info" -> Log.INFO
            else -> Log.DEBUG
        }
        logger.log(priority, "[JS] $message")
    }

    // region Remote config (applied by the native SDK for this session)

    /** Latest configuration from [onConfigurationChanged]. JS gets it through [SDK_CONFIGURATION_CHANGE]. */
    private object RemoteConfig {
        @Volatile
        var configuration: SdkConfiguration? = null

        // Gates the screen tracking calls. True until the first configuration arrives.
        val enableScreenTracking: Boolean get() = configuration?.enableScreenTracking ?: true
    }

    // endregion

    // Required by NativeEventEmitter (native log and configuration events).
    @ReactMethod
    fun addListener(eventName: String) {
    }

    @ReactMethod
    fun removeListeners(count: Int) {
    }

    override fun onConfigurationChanged(config: SdkConfiguration) {
        RemoteConfig.configuration = config
        sendConfigToReactNative(config)
    }

    private fun sendConfigToReactNative(config: SdkConfiguration) {
        val params = Arguments.createMap()

        params.putBoolean("enableAllTracking", config.enableAllTracking)
        params.putArray("ignoreScreens", Arguments.fromList(config.ignoreScreens))
        params.putBoolean("enableScreenTracking", config.enableScreenTracking)
        // TODO: Remove the comment once native SDK release
        // params.putDouble("networkSampleRateSDK", config.networkSampleRateSDK)
        params.putBoolean("enableGrouping", config.enableGrouping)
        params.putInt("groupingIdleTime", config.groupingIdleTime)
        params.putBoolean("enableCrashTracking", config.enableCrashTracking)
        params.putBoolean("enableANRTracking", config.enableANRTracking)
        params.putBoolean("enableMemoryWarning", config.enableMemoryWarning)
        params.putBoolean("enableLaunchTime", config.enableLaunchTime)
        params.putBoolean("enableWebViewStitching", config.enableWebViewStitching)
        params.putBoolean("enableNetworkStateTracking", config.enableNetworkStateTracking)
        params.putBoolean("enableGroupingTapDetection", config.enableGroupingTapDetection)
        params.putString("configKey", config.configKey)
        // TODO: Remove the comment once native SDK release
        /*
        params.putBoolean("checkoutTrackingEnabled", config.checkoutTrackingEnabled)
        params.putArray("checkoutClassName", Arguments.fromList(config.checkoutClassName))
        params.putString("checkoutURL", config.checkoutURL)
        params.putDouble("checkoutAmount", config.checkoutAmount)
        params.putInt("checkoutCartCount", config.checkoutCartCount)
        params.putInt("checkoutCartCountCheckout", config.checkoutCartCountCheckout)
        params.putString("checkoutOrderNumber", config.checkoutOrderNumber)
        params.putInt("checkoutTimeValue", config.checkoutTimeValue)
        params.putArray("ignoreBreadcrumbs", Arguments.fromList(config.ignoreBreadcrumbs))
        params.putBoolean("enableBreadcrumbs", config.enableBreadcrumbs)
        */
        params.putBoolean("enableAppInstall", config.enableAppInstall)
        params.putBoolean("enableForceRestart", config.enableForceRestart)
        params.putDouble("forceRestartDuration", config.forceRestartDuration)
        params.putBoolean("enableScreenResponsiveness", config.enableScreenResponsiveness)
        config.fatalErrorSampleRate?.let { params.putDouble("fatalErrorSampleRate", it) }
            ?: params.putDouble("fatalErrorSampleRate", 1.0)
        config.nonFatalErrorSampleRate?.let { params.putDouble("nonFatalErrorSampleRate", it) }
            ?: params.putDouble("nonFatalErrorSampleRate", 0.05)
        // TODO: Remove the comment once native SDK release
        params.putBoolean("shouldNetworkCapture", true) // config.shouldNetworkCapture
        params.putBoolean("shouldReportFatalErrors", true) // config.shouldReportFatalErrors
        params.putBoolean("shouldReportNonFatalErrors", true) // config.shouldReportNonFatalErrors

        sendEvent(SDK_CONFIGURATION_CHANGE, params)
    }

    private fun sendEvent(eventName: String, params: WritableMap) {
        if (!reactApplicationContext.hasActiveReactInstance()) return
        reactApplicationContext
            .getJSModule(DeviceEventManagerModule.RCTDeviceEventEmitter::class.java)
            .emit(eventName, params)
    }
}
