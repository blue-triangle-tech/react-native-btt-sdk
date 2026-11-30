import { AppState } from 'react-native';
import BttSdk from './BttSdk';
import Logger from './Logger';

/** How often the JS thread is checked. */
const CHECK_INTERVAL_MS = 100;
/** A tick delayed this long or more is one hang (same threshold as the iOS and Android SDKs). */
const HANG_THRESHOLD_MS = 750;

/**
 * JS thread watchdog owned by one automatic screen. It runs from the screen's viewStart to its
 * viewingEnd and reports each hang to the native SDK as soon as it happens, with its duration
 * in milliseconds.
 */
class BTTJSHangTracker {
  private readonly pageName: string;
  private readonly pageId: string;
  private timeout: ReturnType<typeof setTimeout> | null = null;
  private lastTick = 0;
  private running = false;

  constructor(pageName: string, pageId: string) {
    this.pageName = pageName;
    this.pageId = pageId;
  }

  start() {
    if (this.running) return;
    this.running = true;
    this.scheduleNextTick();
  }

  /** Safe to call when not running. */
  stop() {
    this.running = false;
    if (this.timeout != null) {
      clearTimeout(this.timeout);
      this.timeout = null;
    }
  }

  private scheduleNextTick() {
    this.lastTick = Date.now();
    this.timeout = setTimeout(() => this.onTick(), CHECK_INTERVAL_MS);
  }

  private onTick() {
    this.timeout = null;
    if (!this.running) return;

    // How long the JS thread took to run this tick.
    const durationMs = Date.now() - this.lastTick;

    // A timer suspended while the app was in the background is not a hang.
    if (durationMs >= HANG_THRESHOLD_MS && AppState.currentState !== 'background') {
      this.report(durationMs);
    }
    this.scheduleNextTick();
  }

  private report(durationMs: number) {
    Logger.warn(
      `BTTJSHangTracker: JS thread blocked for ${durationMs} ms on "${this.pageName}" (${this.pageId})`
    );
    // Older native module without this method: nothing to report to.
    if (typeof BttSdk.reportJSHang !== 'function') return;
    try {
      BttSdk.reportJSHang(this.pageName, this.pageId, durationMs);
    } catch (e) {
      Logger.error(`BTTJSHangTracker: reportJSHang failed: ${e}`);
    }
  }
}

export default BTTJSHangTracker;
