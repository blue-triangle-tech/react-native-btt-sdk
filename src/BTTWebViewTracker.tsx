import packageJson from '../package.json';
import BTTDM from './BTTDM';
import BTTRemoteConfig from './BTTRemoteConfig';
import Logger from './Logger';

class BTTWebViewTracker {
  static injectSession() {
    const sessionId: string | undefined = BTTDM.instance.sessionID;
    const version: string = packageJson.version;
    const networkCaptureEnabled =
      BTTRemoteConfig.shouldNetworkCapture() ? 'on' : 'off';
    const sdkVersion = 'iOS_' + version + '';

    const expirationTime = new Date(new Date().getTime() + 1800000);
    const expires = expirationTime.getTime().toString();

    const injectScript =
      this.localStorageItem('BTT_X0siD', sessionId, expires) +
      this.localStorageItem('BTT_SDK_VER', sdkVersion, expires) +
      this.localStorageItem('BTT_WCD_Collect', networkCaptureEnabled, expires);

    Logger.debug(
      `BTTWebViewTracker: session injected, sessionId ${sessionId}, sdkVersion ${sdkVersion}, ` +
        `networkCapture ${networkCaptureEnabled}`
    );

    return injectScript;
  }

  private static localStorageItem(
    key: string,
    value: string | undefined,
    expires: string
  ) {
    const data = JSON.stringify({
      value,
      expires,
    });
    return `window.localStorage.setItem('${key}', '${data}');true;`;
  }
}

export default BTTWebViewTracker;
