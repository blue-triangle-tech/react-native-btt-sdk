import BTTOptions from './BTTOptions';
import type { SdkConfiguration } from './BTTSdkConfiguration';

class BTTDM {
  public bttOptions?: BTTOptions;
  public sessionID?: string;
  public sdkConfiguration?: SdkConfiguration;

  private static _instance?: BTTDM = undefined;

  public static get instance() {
    return BTTDM._instance || (BTTDM._instance = new BTTDM());
  }

  private constructor() {}

  /**
   * `enableScreenTracking` from the native SDK's configuration. Until the first configuration
   * arrives (the first screen usually starts before it does), the `screenTracking` option decides.
   */
  public isScreenTrackingEnabled(): boolean {
    if (this.sdkConfiguration) {
      return this.sdkConfiguration.enableScreenTracking;
    }

    return this.bttOptions?.screenTracking ?? true;
  }

  /** `shouldNetworkCapture` (per-session sampling) from the native SDK. True until it arrives. */
  public shouldNetworkCapture(): boolean {
    return this.sdkConfiguration?.shouldNetworkCapture ?? true;
  }

  /** `enableScreenResponsiveness` (JS thread hang reporting) from the native SDK. True until it arrives. */
  public isScreenResponsivenessEnabled(): boolean {
    return this.sdkConfiguration?.enableScreenResponsiveness ?? true;
  }
}

export default BTTDM;
