import {
  NativeEventEmitter,
  NativeModules,
  type EmitterSubscription,
} from 'react-native';

/** Must match BTTReactLogger.EVENT (Android) and BttSdk.nativeLogEvent (iOS). */
const NATIVE_LOG_EVENT = 'BttSdkNativeLog';

/** Native `bttLog` prefixes JS SDK lines with this (see src/Logger.tsx). */
const JS_LOG_PREFIX = '[JS] ';

export type BTTNativeLogLevel = 'verbose' | 'debug' | 'info' | 'warn' | 'error';

export interface BTTNativeLog {
  platform: 'ios' | 'android';
  level: BTTNativeLogLevel;
  message: string;
  /** Milliseconds since epoch, when the native side logged the line. */
  timestamp: number;
}

/**
 * Prints logs from the native SDKs and the native bridge to the React Native / Metro console,
 * so customers can debug without running the app from Xcode or Android Studio.
 *
 * Only observes when `BTTOptions.debug` is on. Otherwise it is stopped and the native side,
 * having no listener, sends nothing.
 */
class BTTNativeLogger {
  private static subscription?: EmitterSubscription;

  /** Starts printing native logs. Must run before `bttConfigure` to include configuration logs. */
  static start() {
    if (this.subscription || !NativeModules.BttSdk) {
      return;
    }
    try {
      const emitter = new NativeEventEmitter(NativeModules.BttSdk);
      this.subscription = emitter.addListener(NATIVE_LOG_EVENT, (log) =>
        BTTNativeLogger.print(log as BTTNativeLog)
      );
    } catch (e) {
      console.log(`BlueTriangle JS : unable to listen for native logs: ${e}`);
    }
  }

  static stop() {
    this.subscription?.remove();
    this.subscription = undefined;
  }

  /** "BlueTriangle JS : ..." for JS SDK lines, "BlueTriangle iOS / Android : ..." for native ones. */
  private static print(log: BTTNativeLog) {
    const isJS = log.message.startsWith(JS_LOG_PREFIX);
    const source = isJS ? 'JS' : log.platform === 'ios' ? 'iOS' : 'Android';
    const message = isJS ? log.message.slice(JS_LOG_PREFIX.length) : log.message;
    const line = `BlueTriangle ${source} : ${message}`;
    // console.error would open LogBox in the host app on every SDK error line.
    if (log.level === 'warn' || log.level === 'error') {
      console.warn(line);
    } else {
      console.log(line);
    }
  }
}

export default BTTNativeLogger;
