import BTTOptions, { CrashLevel } from './BTTOptions';
import setUpInterceptors from './networking/interceptors';
import BTTDM from './BTTDM';
import BttSdk from './BttSdk';
import Logger from './Logger';
import BTTCrashTracker from './BTTCrashTracker';
import type { SdkConfiguration } from './BTTSdkConfiguration';
import BTTSdkConfiguration from './BTTSdkConfiguration';
import BTTNativeLogger from './BTTNativeLogger';
import packageJson from '../package.json';

// Identifies React Native traffic in the native SDKs (User-Agent, payload sdkId / sdkVersion).
const SDK_ID = 'btt-react-native-sdk';

class BTTConfiguration {
  static async configure(siteId: String, bttOptions: BTTOptions) {
    const dictionary = {
      btt_site_id: siteId,
      trackAnr: bttOptions.trackAnr,
      performanceMonitoring: bttOptions.performanceMonitoring,
      performanceMonitoringInterval: bttOptions.performanceMonitoringInterval,
      memoryWarning: bttOptions.memoryWarning,
      debug: bttOptions.debug,
      launchTime: bttOptions.launchTime,
      screenTracking: bttOptions.screenTracking,
      trackNetworkState: bttOptions.trackNetworkState,
      trackAnrIntervalSec: bttOptions.trackAnrIntervalSec,
      networkSampleRate: bttOptions.networkSampleRate,
      cacheMemoryLimit: bttOptions.cacheMemoryLimit,
      cacheExpiryDuration: bttOptions.cacheExpiryDuration,
      crashLevel: bttOptions.crashLevel.toString(),
      sdkId: SDK_ID,
      sdkVersion: packageJson.version,
    };
    // Set before bttConfigure: native sends configuration events (logged via Logger, which checks
    // bttOptions.debug) while configure is still running.
    BTTDM.instance.bttOptions = bttOptions;
    setUpInterceptors();
    // SDK logs are printed only when `debug` is on; otherwise nothing is observed.
    // Set before bttConfigure, so native configuration logs are printed too.
    const printLogs = bttOptions.debug === true;
    Logger.setEnabled(printLogs);
    if (printLogs) {
      BTTNativeLogger.start();
    } else {
      BTTNativeLogger.stop();
    }
    // Subscribe before bttConfigure: native delivers the current configuration as soon as
    // the listener is registered during configure.
    BTTSdkConfiguration.startListening();
    const sessionId = await BttSdk.bttConfigure(dictionary);
    BTTDM.instance.sessionID = sessionId;
    Logger.info(
      `BTTConfiguration: configured, sessionId ${sessionId}, options ${JSON.stringify(dictionary)}`
    );

    if(bttOptions.crashLevel !== CrashLevel.None) {
      BTTCrashTracker.init();
    }
  }

  static getSessionId() {
    return BTTDM.instance.sessionID;
  }

  /**
   * Latest configuration received from the native SDK, including the current
   * session's sampling decisions. Undefined until the first configuration arrives.
   */
  static getSdkConfiguration(): SdkConfiguration | undefined {
    return BTTSdkConfiguration.current;
  }
}

export default BTTConfiguration;
