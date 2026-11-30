import { NativeModules } from 'react-native';

export type LogLevel = 'debug' | 'info' | 'warn' | 'error';

/**
 * Debug logger of the JS SDK.
 *
 * Lines are sent to the native logger (`bttLog`), which writes them to the Xcode / logcat console
 * and forwards them back to the React Native console with the native SDK logs (BTTNativeLogger),
 * so every SDK log is printed in one place, in order, with one format:
 *
 *   BlueTriangle JS : BTTTimer "Cart": started, timerId 1234
 *
 * Nothing is logged unless `BTTOptions.debug` is true.
 */
class Logger {
  private static enabled = false;

  /** Set from `BTTOptions.debug` before the native SDK is configured. */
  static setEnabled(enabled: boolean) {
    Logger.enabled = enabled;
  }

  static debug(message: string) {
    Logger.write('debug', message);
  }

  static info(message: string) {
    Logger.write('info', message);
  }

  static warn(message: string) {
    Logger.write('warn', message);
  }

  static error(message: string) {
    Logger.write('error', message);
  }

  private static write(level: LogLevel, message: string) {
    if (!Logger.enabled) {
      return;
    }
    // Logging must never break the app.
    try {
      const nativeModule = NativeModules.BttSdk;
      if (typeof nativeModule?.bttLog === 'function') {
        nativeModule.bttLog(level, message);
        return;
      }
    } catch {
      // Falls back to the JS console below.
    }
    // Native module without `bttLog` (not linked or older version).
    console.log(`BlueTriangle JS : ${message}`);
  }
}

export default Logger;
