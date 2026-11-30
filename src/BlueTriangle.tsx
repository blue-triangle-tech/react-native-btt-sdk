// BlueTriangle.tsx
import BttSdk from './BttSdk';
import Logger from './Logger';

class BlueTriangle {
   
    static setAbTestID(value?: String) {
        BttSdk.setAbTestID(value)
        Logger.debug(`BlueTriangle.setAbTestID: ${value}`);
    }

    static setCampaignMedium(value?: String) {
        BttSdk.setCampaignMedium(value)
        Logger.debug(`BlueTriangle.setCampaignMedium: ${value}`);
    }

    static setCampaignName(value?: String){
        BttSdk.setCampaignName(value)
        Logger.debug(`BlueTriangle.setCampaignName: ${value}`);
    }

    static setCampaignSource(value?: String) {
        BttSdk.setCampaignSource(value)
        Logger.debug(`BlueTriangle.setCampaignSource: ${value}`);
    }

    static setDataCenter(value?: String) {
         BttSdk.setDataCenter(value)
        Logger.debug(`BlueTriangle.setDataCenter: ${value}`);
    }

    static setCustomCategory1(value?: String) {
        BttSdk.setCustomCategory1(value)
        Logger.debug(`BlueTriangle.setCustomCategory1: ${value}`);
    }

    static setCustomCategory2(value?: String) {
         BttSdk.setCustomCategory2(value)
        Logger.debug(`BlueTriangle.setCustomCategory2: ${value}`);
    }

    static setCustomCategory3(value?: String) {
        BttSdk.setCustomCategory3(value)
        Logger.debug(`BlueTriangle.setCustomCategory3: ${value}`);
    }

    static setCustomCategory4(value?: String) {
         BttSdk.setCustomCategory4(value)
        Logger.debug(`BlueTriangle.setCustomCategory4: ${value}`);
    }

    static setCustomCategory5(value?: String) {
        BttSdk.setCustomCategory5(value)
        Logger.debug(`BlueTriangle.setCustomCategory5: ${value}`);
    }
}

export default BlueTriangle;