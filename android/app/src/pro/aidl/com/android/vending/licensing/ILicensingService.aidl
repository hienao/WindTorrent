package com.android.vending.licensing;

import com.android.vending.licensing.ILicenseResultListener;

oneway interface ILicensingService {
    void checkLicense(long nonce, String packageName, in ILicenseResultListener listener);
}
