import { AppState } from 'react-native';
import BTTScreenTracker from './BTTScreenTracker';
import BTTRemoteConfig from './BTTRemoteConfig';

let trackerName = '';
let trackerID = '';

interface NavigationRef {
  getCurrentRoute(): Route;
}

interface Route {
  key: string;
  name: string;
}

class BTTNavigationContainerTracker {

  private static isListenerAttached: Boolean = false

  static applicationDidEnterBackground(navigationRef: NavigationRef) {
    // Automatic screen tracking disabled by the native SDK's configuration.
    if (!BTTRemoteConfig.enableScreenTracking()) return;

    const route = navigationRef?.getCurrentRoute?.();

    if (!route) return;

    const currentKey = route?.key;
    const currentName = route?.name;

    if (currentName && currentKey) {
      BTTScreenTracker.viewingEnd(currentName, currentKey);
    }
    // Forget the ended screen so it is started again when the app returns to the foreground.
    trackerName = '';
    trackerID = '';
  }
  
  static onContainerStateChange(navigationRef: NavigationRef) {
    // Automatic screen tracking disabled by the native SDK's configuration.
    if (!BTTRemoteConfig.enableScreenTracking()) return;

    const route = navigationRef?.getCurrentRoute?.();

    if (!route) return;

    const currentKey = route?.key;
    const currentName = route?.name;

    // Extra safety
    if (!currentKey || !currentName) return;

    if (!this.isListenerAttached) {
      this.attachBackgroundListener(navigationRef);
      this.isListenerAttached = true;
    }

    const previousRouteName = trackerName;
    const previousRouteId = trackerID;

    // First screen load, return from background, or route change
    if (previousRouteId !== currentKey) {
      // End screen A (and its hang tracker) before starting screen B.
      if (previousRouteName && previousRouteId) {
        BTTScreenTracker.viewingEnd(previousRouteName, previousRouteId);
      }

      BTTScreenTracker.viewStart(currentName, currentKey);

      trackerName = currentName;
      trackerID = currentKey;
    }
  }

  private static attachBackgroundListener(navigationRef: NavigationRef) {
    console.log("Attached Background Listener..")
    AppState.addEventListener('change', (state) => {
      if (state === 'active') {
        console.log("App moved to foreground")
        // do this
        BTTNavigationContainerTracker.onContainerStateChange(navigationRef);
      } else if (state === 'background') {
        console.log("App moved to background")
        // do that
        BTTNavigationContainerTracker.applicationDidEnterBackground(navigationRef);
      }
    });
  }
}

export default BTTNavigationContainerTracker;
