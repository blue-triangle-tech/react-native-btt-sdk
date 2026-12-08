import BlueTriangle

@objc(BttSdk)
class BttSdk: RCTEventEmitter {

    private var timer : BTTimer?
    private var timerDict = [String: BTTimer]()
    private var screenTrackerDict = [String: BTTScreenTracker]()
    private var networkTrackerDict = [String: NetworkCaptureTracker]()

    // Native log events (see "Native log forwarding" below).
    private let listenerLock = NSLock()
    private var hasListeners = false

    override init() {
        super.init()
        BttSdk.setActiveModule(self)
    }

    override static func requiresMainQueueSetup() -> Bool {
        return false
    }

    override func supportedEvents() -> [String]! {
        [BttSdk.nativeLogEvent, BttSdk.sdkConfigurationChange]
    }

    override func startObserving() {
        listenerLock.lock(); hasListeners = true; listenerLock.unlock()
    }

    override func stopObserving() {
        listenerLock.lock(); hasListeners = false; listenerLock.unlock()
    }

    @objc(bttConfigure:withResolver:withRejecter:)
    func bttConfigure(_ dictionary: [String: Any], resolve:RCTPromiseResolveBlock,reject:RCTPromiseRejectBlock) {

        BttSdk.setDebugLogging(dictionary["debug"] as? Bool ?? false)
        if dictionary["debug"] as? Bool ?? false {
            BttSdk.dropJSEchoFromXcodeConsole()
        }
        BttSdk.log("bttConfigure: \(dictionary)")
        // Before BlueTriangle.configure, so native SDK configuration logs are forwarded too.
        BttSdk.observeNativeSDKLogs(debug: dictionary["debug"] as? Bool ?? false)
        // Must be set before configure: used in the User-Agent, config URL and payloads.
        if let sdkId = dictionary["sdkId"] as? String, !sdkId.isEmpty {
            BlueTriangle.sdkId = sdkId
        }
        if let sdkVersion = dictionary["sdkVersion"] as? String, !sdkVersion.isEmpty {
            BlueTriangle.sdkVersion = sdkVersion
        }
        BlueTriangle.configure { config in
            
            if let siteID = dictionary["btt_site_id"] as? String {
                config.siteID = siteID
            }

            if let crashLevel = dictionary["crashLevel"] as? String {
                if crashLevel == "0"{
                     config.crashTracking = .none
                }else{
                     config.crashTracking  = .nsException
                }
            }
            
            if let trackAnr = dictionary["trackAnr"] as? Bool {
                config.ANRMonitoring = trackAnr
            }
            
            if let performanceMonitoring = dictionary["performanceMonitoring"] as? Bool {
                config.isPerformanceMonitorEnabled = performanceMonitoring
            }
            
            if let performanceMonitoringInterval = dictionary["performanceMonitoringInterval"] as? Double  {
                let secondsInInterval: Double = performanceMonitoringInterval / 1000
                config.performanceMonitorSampleRate = secondsInInterval
            }
            
            if let memoryWarning = dictionary["memoryWarning"] as? Bool {
                config.enableMemoryWarning = memoryWarning
            }
            
            if let debug = dictionary["debug"] as? Bool {
                config.enableDebugLogging = debug
            }
            
            if let screenTracking = dictionary["screenTracking"] as? Bool {
                config.enableScreenTracking = screenTracking
            }
            
            if let networkState = dictionary["trackNetworkState"] as? Bool {
                config.enableTrackingNetworkState = networkState
            }
            config.ignoreViewControllers = ["RNSScreen", "UIViewController", "RCTViewComponentView", "RCTView", "RCTTextView"]
            
            if let anrWarningTimeInterval = dictionary["trackAnrIntervalSec"] as? Double  {
                config.ANRWarningTimeInterval = anrWarningTimeInterval //config.ANRWarningTimeInterval = 1
            }
            
            if let networkSampleRate = dictionary["networkSampleRate"] as? Double  {
                config.networkSampleRate = networkSampleRate //config.networkSampleRate = 1
            }
           
            if let cacheMemoryLimit = dictionary["cacheMemoryLimit"] as? Double  {
                config.cacheMemoryLimit = UInt(cacheMemoryLimit) //config.cacheMemoryLimit = 20 * 1024
            }
            
            if let cacheExpiryDuration = dictionary["cacheExpiryDuration"] as? Double  {
                config.cacheExpiryDuration = Millisecond(cacheExpiryDuration) //config.cacheExpiryDuration = 5 * 60 * 1000
            }

            if let launchTime = dictionary["launchTime"] as? Bool {
                config.enableLaunchTime = launchTime
            }
        }
        // TODO: Remove the comment once native SDK release
        // BttSdk.observeRemoteConfig()
        let sessionID = BlueTriangle.sessionID
        BttSdk.log("bttConfigure: done, session ID \(sessionID)")
        resolve(String(sessionID))
    }
    
    @objc(getSessionId:withRejecter:)
    func getSessionId( resolve:RCTPromiseResolveBlock,reject:RCTPromiseRejectBlock) -> Void {
        let sessionID = BlueTriangle.sessionID
        resolve(String(sessionID))
    }
    
    @objc(bttStartTimer:withResolver:withRejecter:)
    func bttStartTimer(_ pageDict: [String: Any], resolve:RCTPromiseResolveBlock,reject:RCTPromiseRejectBlock) -> Void {
         
        BttSdk.log("bttStartTimer: \(pageDict)")

        guard let pageName = pageDict["btt_page_name"] as? String else {
            //reject
            return
        }
        let timer:BTTimer = BlueTriangle.startTimer(page: Page(pageName:pageName))
        
        let timerID = UUID().uuidString
        let dictionary: [String: Any] = [
               "btt_timer_id": timerID//TODO::
           ]
        timerDict[timerID] = timer
           resolve(dictionary)
       }
    
    @objc
    func bttStopTimer(_ dictionary: [String: Any]) {
        if let timerID = dictionary["btt_timer_id"] as? String{
            if let t = timerDict[timerID]{
                BttSdk.log("bttStopTimer: \(dictionary)")
                
                if let orderTime = dictionary["orderTime"] as? String{
                    let cartValue =  dictionary["cartValue"] as? Double ?? 0.0
                    let cartCount =  dictionary["cartCount"] as? Int ?? 0
                    let cartCountCheckout =  dictionary["cartCountCheckout"] as? Int ?? 0
                    let orderNumber =  dictionary["orderNumber"] as? String ?? ""
                    let purchaseConfirmation = PurchaseConfirmation.init(cartValue: Decimal(cartValue) ?? 0.0, cartCount: cartCount, cartCountCheckout:cartCountCheckout, orderNumber: orderNumber)
                    BlueTriangle.endTimer(t, purchaseConfirmation:purchaseConfirmation)
                }else{
                   BlueTriangle.endTimer(t) 
                }
                
                timer = nil
                timerDict.removeValue(forKey: timerID)
            }
        }
    }
    
    private func getScreenTracker(_ page : String, pageId : String, automated : Bool = true) -> BTTScreenTracker{
        if let screenTracker:BTTScreenTracker = screenTrackerDict[pageId]{
            return screenTracker
        }

        if automated {
            let screenTracker = BTTScreenTracker(page, type: ScreenType.ReactNative)
            screenTrackerDict[pageId] = screenTracker
            return screenTracker
        } else {
            let screenTracker = BTTScreenTracker(page, type: ScreenType.ReactNative)
            screenTrackerDict[pageId] = screenTracker
            return screenTracker
        }
    }
    
    @objc
    func loadStarted(_ page : String, pageId : String){
        BttSdk.log("loadStarted: \(page) (\(pageId))")
        guard BttSdk.enableScreenTracking else { return }
        let screenTracker:BTTScreenTracker = self.getScreenTracker(page, pageId: pageId)
        screenTracker.loadStarted()
    }
    
    @objc
    func loadFinish(_ page : String, pageId : String){
        BttSdk.log("loadFinish: \(page) (\(pageId))")
        guard BttSdk.enableScreenTracking else { return }
        let screenTracker:BTTScreenTracker = self.getScreenTracker(page, pageId: pageId)
        screenTracker.loadEnded()
    }
    
    @objc
    func viewStart(_ page : String, pageId : String){
        BttSdk.log("viewStart: \(page) (\(pageId))")
        guard BttSdk.enableScreenTracking else { return }

        let screenTracker:BTTScreenTracker = self.getScreenTracker(page, pageId: pageId)
        screenTracker.viewStart()
    }
    
    @objc
    func viewingEnd(_ page : String, pageId : String){
        BttSdk.log("viewingEnd: \(page) (\(pageId))")
        // Only end a screen that was started; never create a tracker just to end it
        // (its view was skipped while screen tracking was disabled).
        guard let screenTracker = screenTrackerDict[pageId] else { return }
        screenTracker.viewingEnd()
        screenTrackerDict.removeValue(forKey: pageId)
    }

    /// Records one JS thread hang, detected live by the JS watchdog, on an automatic screen.
    @objc
    func reportJSHang(_ page : String, pageId : String, durationMs : Double){
        // Only a screen that was started; never create a tracker for a hang.
        guard let screenTracker = screenTrackerDict[pageId] else { return }
        // TODO: Remove the comment once native SDK release
        // screenTracker.reportJSHang(durationMs: Int64(durationMs))
    }

    @objc
    func viewingManualStart(_ page : String, pageId : String){
        BttSdk.log("viewingManualStart: \(page) (\(pageId))")

        let screenTracker:BTTScreenTracker = self.getScreenTracker(page, pageId: pageId, automated: false)
        screenTracker.loadStarted()
        screenTracker.loadEnded()
        screenTracker.viewStart()
    }
    @objc
    func viewingManualEnd(_ page : String, pageId : String){
        BttSdk.log("viewingManualEnd: \(page) (\(pageId))")

        let screenTracker:BTTScreenTracker = self.getScreenTracker(page, pageId: pageId, automated: false)
        screenTracker.viewingEnd()
        screenTrackerDict.removeValue(forKey: pageId)
    }
    
    @objc(networkTrackerStart:withResolver:withRejecter:)
    func networkTrackerStart(_ dictionary: [String: Any], resolve:RCTPromiseResolveBlock,reject:RCTPromiseRejectBlock) -> Void {
        BttSdk.log("networkTrackerStart: \(dictionary)")
        var requestUrl = ""
        var requestMethod = ""
        var bodyLength = ""
        
        if let rUrl = dictionary["networkUrl"] as? String {
            requestUrl = rUrl
        }
        
        if let rMethod = dictionary["requestMethod"] as? String {
            requestMethod = rMethod
        }
        
        if let bLength = dictionary["bodyLength"] as? String {
            bodyLength = bLength
        }
        
        let tracker = NetworkCaptureTracker.init(url: requestUrl, method: requestMethod, requestBodylength: Int64(bodyLength) ?? 0)
        let networkTrackerID = UUID().uuidString
        let ntDict: [String: Any] = [
               "networkTrackerID": networkTrackerID
           ]
        networkTrackerDict[networkTrackerID] = tracker
        resolve(ntDict)
    }
    
    @objc
    func networkTrackerSubmit(_ dictionary: [String: Any]) {
        BttSdk.log("networkTrackerSubmit: \(dictionary)")
        if let networkTrackerID = dictionary["networkTrackerID"] as? String{
            if let tracker = networkTrackerDict[networkTrackerID]{
                
                var statusCode = 0
                var bodyLength = ""
                var requestType = ""
                
                if let sCode = dictionary["responseStatusCode"] as? Int {
                    statusCode = sCode
                }
                
                if statusCode == 0{
                    statusCode = 600
                }
                
                if let rBodyLength = dictionary["encodedBodySize"] as? String {
                    bodyLength = rBodyLength
                }
                
                if let rType = dictionary["requestType"] as? String {
                    requestType = rType
                }
                
                BttSdk.log("networkTrackerSubmit: statusCode \(statusCode) bodyLength \(bodyLength) requestType \(requestType)")
                
                if let errorMessage = dictionary["errorMessage"] as? String {
                    // Request failed without a response: captured with status 600 (networkSampleRate) and
                    // reported as a network error by NetworkErrorWatchDog (nonFatalErrorSampleRate).
                    let error = NSError(domain: "ReactNativeNetworkError", code: NSURLErrorUnknown, userInfo: [NSLocalizedDescriptionKey: errorMessage])
                    tracker.failled(error)
                } else {
                    tracker.submit(Int64(statusCode), responseBodyLength: Int64(bodyLength) ?? 0, contentType: requestType)
                }
                networkTrackerDict.removeValue(forKey: networkTrackerID)
            }
        }
    }


    @objc
    func setCustomVariable(_ name: String, value: String) {
        BlueTriangle.setCustomVariable(name, value: value)
    }
    
    @objc
    func getCustomVariable(_ name: String) -> String?{
        return BlueTriangle.getCustomVariable(name)
    }
    
    @objc
    func setCustomVariables(_ variables : [String: String] ) {
        BlueTriangle.setCustomVariables(variables)
    }

    @objc
    func getCustomVariables() -> [String: String] {
        return BlueTriangle.getCustomVariables()
    }
    
    @objc
    func clearCustomVariable(_ name : String){
        BlueTriangle.clearCustomVariable(name)
    }
    
    @objc
    func clearAllCustomVariables() {
        BlueTriangle.clearAllCustomVariables()
    }

    @objc
    func setAbTestID(_ value : String?){
        BlueTriangle.setAbTestID(value)
    }

    @objc
    func setDataCenter(_ value : String?){
        BlueTriangle.setDataCenter(value)
    }

    @objc
    func setCampaignName(_ value : String?){
        BlueTriangle.setCampaignName(value)
    }

    @objc
    func setCampaignMedium(_ value : String?){
        BlueTriangle.setCampaignMedium(value)
    }

    @objc
    func setCampaignSource(_ value : String?){
        BlueTriangle.setCampaignSource(value)
    }

    @objc
    func setCustomCategory1(_ value : String?){
        BlueTriangle.setCustomCategory1(value)
    }

    @objc
    func setCustomCategory2(_ value : String?){
        BlueTriangle.setCustomCategory2(value)
    }

    @objc
    func setCustomCategory3(_ value : String?){
        BlueTriangle.setCustomCategory3(value)
    }

    @objc
    func setCustomCategory4(_ value : String?){
        BlueTriangle.setCustomCategory4(value)
    }

     @objc
    func setCustomCategory5(_ value : String?){
        BlueTriangle.setCustomCategory5(value)
    }

    /// Reports a JS error captured by BTTCrashTracker.
    /// - Parameters:
    ///   - title: "<Name>: <message>~~<culprit frame>", sent as the error message.
    ///   - stackTrace: Structured JSON stack trace ({"meta":{"fVersion","symbolType"},"threads":[...]}), sent as `NATIVEAPP.stackTrace`.
    ///   - isFatal: `true` persists the error and reports it on next launch (like a native crash),
    ///     `false` uploads it immediately as a non-fatal error.
    @objc
    func trackJsError(_ title: String, stackTrace: String?, isFatal: Bool) {
        struct JsError: Error, CustomStringConvertible {
            let description: String
        }
        let trace = (stackTrace?.isEmpty ?? true) ? nil : stackTrace
        BlueTriangle.logError(JsError(description: title), isFatal: isFatal, stackTrace: trace)
    }

    /// Log line from the JS SDK (src/Logger.tsx). Written to the system log and forwarded back
    /// to the React Native console like every other native log. Only when `debug` is on.
    /// - Parameters:
    ///   - level: "debug", "info", "warn" or "error".
    ///   - message: Already prefixed with the JS component name.
    @objc(bttLog:message:)
    func bttLog(_ level: String, message: String) {
        BttSdk.log("[JS] \(message)", level: LogLevel(rawValue: level) ?? .debug)
    }

    @objc
    func setGroupName(_ value : String?){
        if let value = value {
            BlueTriangle.setGroupName(value)
        }
    }
}

// MARK: - Remote config
//
// Configuration the native SDK applies for the current session (remote config + per-session
// sampling), delivered through `BlueTriangle.onConfigurationChanged`. All remote-config decisions
// in the bridge read from here, so new fields only need an accessor in this section.
extension BttSdk {

    // TODO: Remove the comment once native SDK release
    /*
    private static let remoteConfigLock = NSLock()
    /// Nil until the native SDK applies its first configuration.
    private static var remoteConfig: SdkConfiguration?

    /// Starts listening. Called on every app launch / new session, and at once with the latest one.
    static func observeRemoteConfig() {
        BlueTriangle.onConfigurationChanged = { config in
            remoteConfigLock.lock()
            remoteConfig = config
            remoteConfigLock.unlock()
            let configJson = json(config)
            // The system log truncates messages over ~1 KB, so long JSON is logged in numbered parts.
            let parts = chunks(configJson, maxLength: 800)
            for (index, part) in parts.enumerated() {
                NSLog("BlueTriangle : React SDK remote config changed (%d/%d): %@", index + 1, parts.count, part)
            }
            // The JS console has no such limit (debug only).
            forwardToJS("React SDK remote config changed: \(configJson)", level: .info)
            // Always sent: BTTSdkConfiguration applies it to network and screen tracking.
            activeModuleForEvents()?.sendConfigToReactNative(config)
        }
    }

    /// Sends the configuration to JS as the `SdkConfigurationChange` event (src/BTTSdkConfiguration.ts).
    func sendConfigToReactNative(_ config: SdkConfiguration) {
        let params: [String: Any] = [
            "enableAllTracking": config.enableAllTracking,
            "ignoreScreens": config.ignoreScreens,
            "enableScreenTracking": config.enableScreenTracking,
            "networkSampleRateSDK": config.networkSampleRateSDK,
            "enableGrouping": config.enableGrouping,
            "groupingIdleTime": config.groupingIdleTime,
            "enableCrashTracking": config.enableCrashTracking,
            "enableANRTracking": config.enableANRTracking,
            "enableMemoryWarning": config.enableMemoryWarning,
            "enableLaunchTime": config.enableLaunchTime,
            "enableWebViewStitching": config.enableWebViewStitching,
            "enableNetworkStateTracking": config.enableNetworkStateTracking,
            "enableGroupingTapDetection": config.enableGroupingTapDetection,
            "configKey": config.configKey,
            "checkoutTrackingEnabled": config.checkoutTrackingEnabled,
            "checkoutClassName": config.checkoutClassName,
            "checkoutURL": config.checkoutURL,
            "checkoutAmount": config.checkoutAmount,
            "checkoutCartCount": config.checkoutCartCount,
            "checkoutCartCountCheckout": config.checkoutCartCountCheckout,
            "checkoutOrderNumber": config.checkoutOrderNumber,
            "checkoutTimeValue": config.checkoutTimeValue,
            "ignoreBreadcrumbs": config.ignoreBreadcrumbs,
            "enableBreadcrumbs": config.enableBreadcrumbs,
            "enableAppInstall": config.enableAppInstall,
            "enableForceRestart": config.enableForceRestart,
            "forceRestartDuration": config.forceRestartDuration,
            "enableScreenResponsiveness": config.enableScreenResponsiveness,
            "fatalErrorSampleRate": config.fatalErrorSampleRate as Any,
            "nonFatalErrorSampleRate": config.nonFatalErrorSampleRate as Any,
            "shouldNetworkCapture": config.shouldNetworkCapture,
            "shouldReportFatalErrors": config.shouldReportFatalErrors,
            "shouldReportNonFatalErrors": config.shouldReportNonFatalErrors,
        ]
        sendEventIfListening(BttSdk.sdkConfigurationChange, body: params)
    }

    /// Every field of the configuration as pretty JSON (read by reflection, so new fields are included).
    private static func json(_ config: SdkConfiguration) -> String {
        var fields = [String: Any]()
        for child in Mirror(reflecting: config).children {
            if let name = child.label { fields[name] = child.value }
        }
        guard JSONSerialization.isValidJSONObject(fields),
              let data = try? JSONSerialization.data(withJSONObject: fields, options: [.prettyPrinted, .sortedKeys])
        else { return config.description }
        return String(decoding: data, as: UTF8.self)
    }

    /// Splits text on line breaks into parts of at most `maxLength` characters.
    private static func chunks(_ text: String, maxLength: Int) -> [String] {
        var parts = [String]()
        var current = ""
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            if !current.isEmpty && current.count + line.count + 1 > maxLength {
                parts.append(current)
                current = ""
            }
            current += current.isEmpty ? String(line) : "\n" + line
        }
        if !current.isEmpty { parts.append(current) }
        return parts
    }

    private static func remoteValue<T>(_ keyPath: KeyPath<SdkConfiguration, T>, default defaultValue: T) -> T {
        remoteConfigLock.lock(); defer { remoteConfigLock.unlock() }
        return remoteConfig?[keyPath: keyPath] ?? defaultValue
    }
    */

    /// Gates the screen tracking calls. True until the first configuration arrives.
    static var enableScreenTracking: Bool {
        // TODO: Remove the comment once native SDK release
        true // remoteValue(\.enableScreenTracking, default: true)
    }
}

// MARK: - Native log forwarding
//
// When `debug` is on, bridge logs (and, once btt-swift-sdk releases `BlueTriangle.setLogListener`,
// native SDK logs) are sent to JS as `BttSdkNativeLog` events and printed to the React Native
// console by BTTNativeLogger, so customers can debug without Xcode.
extension BttSdk {

    /// Must match `NATIVE_LOG_EVENT` in src/BTTNativeLogger.tsx.
    static let nativeLogEvent = "BttSdkNativeLog"
    /// Must match `SDK_CONFIGURATION_CHANGE_EVENT` in src/BTTSdkConfiguration.ts and the Android module.
    static let sdkConfigurationChange = "SdkConfigurationChange"

    enum LogLevel: String {
        case verbose, debug, info, warn, error
    }

    private static let logStateLock = NSLock()
    private static var debugLogging = false
    /// The live module instance (a new one is created on every JS reload).
    private static weak var activeModule: BttSdk?

    static func setDebugLogging(_ enabled: Bool) {
        logStateLock.lock(); debugLogging = enabled; logStateLock.unlock()
    }

    private static var xcodeConsoleFilterInstalled = false

    /// The JS console prints every native line again (`BlueTriangle iOS : …`, `BlueTriangle JS : …`),
    /// and React Native copies each JS console line into the Xcode console, where the native line
    /// already is. Drops that copy, so each line shows once in Xcode. DevTools still gets them.
    static func dropJSEchoFromXcodeConsole() {
        logStateLock.lock(); defer { logStateLock.unlock() }
        guard !xcodeConsoleFilterInstalled else { return }
        xcodeConsoleFilterInstalled = true
        let previous = RCTGetLogFunction()
        RCTSetLogFunction { level, source, fileName, lineNumber, message in
            if source == .javaScript, let message,
               message.hasPrefix("BlueTriangle iOS : ") || message.hasPrefix("BlueTriangle JS : ") {
                return
            }
            previous?(level, source, fileName, lineNumber, message)
        }
    }

    fileprivate static func setActiveModule(_ module: BttSdk) {
        logStateLock.lock(); activeModule = module; logStateLock.unlock()
    }

    /// The live module instance, for events that are sent whether or not `debug` is on.
    static func activeModuleForEvents() -> BttSdk? {
        logStateLock.lock(); defer { logStateLock.unlock() }
        return activeModule
    }

    /// Bridge log: written to the Xcode console and forwarded to JS. Only when `debug` is on.
    static func log(_ message: @autoclosure () -> String, level: LogLevel = .debug) {
        logStateLock.lock()
        let enabled = debugLogging
        logStateLock.unlock()
        guard enabled else { return }
        let text = message()
        NSLog("BlueTriangle : %@", text)
        forwardToJS(text, level: level)
    }

    /// Sends a line to JS only, for lines already in the system log (native SDK, remote config).
    static func forwardToJS(_ message: String, level: LogLevel) {
        logStateLock.lock()
        let enabled = debugLogging
        let module = activeModule
        logStateLock.unlock()
        guard enabled, let module else { return }
        module.sendLog(message, level: level)
    }

    private func sendLog(_ message: String, level: LogLevel) {
        sendEventIfListening(BttSdk.nativeLogEvent, body: [
            "platform": "ios",
            "level": level.rawValue,
            "message": message,
            "timestamp": Date().timeIntervalSince1970 * 1000,
        ])
    }

    func sendEventIfListening(_ name: String, body: [String: Any]) {
        listenerLock.lock()
        let listening = hasListeners
        listenerLock.unlock()
        // No JS listener yet: dropping avoids RCTEventEmitter's "no listeners" warning.
        guard listening else { return }
        sendEvent(withName: name, body: body)
    }

    /// Forwards every native SDK log line (`BlueTriangle.setLogListener`) to JS when `debug` is on.
    /// The SDK still writes each line to the system log itself. Called before `BlueTriangle.configure`
    /// so configuration logs are included.
    static func observeNativeSDKLogs(debug: Bool) {
        // TODO: Remove the comment once native SDK release
        /*
        guard debug else {
            BlueTriangle.setLogListener(nil)
            return
        }
        BlueTriangle.setLogListener { level, message in
            forwardToJS(message, level: LogLevel(level))
        }
        */
    }
}

// TODO: Remove the comment once native SDK release
/*
private extension BttSdk.LogLevel {
    init(_ level: BTTLogLevel) {
        switch level {
        case .debug: self = .debug
        case .info, .default: self = .info
        case .error: self = .error
        }
    }
}
*/
