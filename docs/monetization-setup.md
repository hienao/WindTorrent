# WindTorrent monetization setup

The app only enables monetization for the Android `play` flavor. GitHub builds
keep the Google Mobile Ads and Play Billing SDKs inactive.

## AdMob

1. Add package `com.hienao.windtorrent` to AdMob and link its public Google
   Play listing.
2. Create one banner ad unit for the overview inline placement.
3. Add these protected GitHub Environment secrets:
   - `ADMOB_ANDROID_APP_ID`
   - `ADMOB_OVERVIEW_AD_UNIT_ID`
4. In Firebase Remote Config, create boolean key `ads_enabled`. The in-app
   default is `true`; setting the remote value to `false` acts as a kill switch
   on the next fetch.
5. In AdMob Privacy & messaging, publish the applicable European regulations
   and US states messages. The app requests an update at launch and exposes the
   privacy-options entry point whenever UMP requires it.

Debug Play builds always use Google's inline-adaptive test ad unit. Release
Play builds fail before packaging when either required AdMob ID is missing.

## Permanent ad removal

Create a one-time, non-consumable Play product with product ID `remove_ads`.
To use a different product ID, build with:

```bash
--dart-define=REMOVE_ADS_PRODUCT_ID=your_product_id
```

The app reconciles the locally cached entitlement against Google Play's active
purchases at startup, when the app returns to the foreground, and when the user
requests purchase restoration. A successful query without `remove_ads` revokes
the cached entitlement; a failed query preserves the last known state instead
of treating a store error as a refund. Purchase delivery still verifies only
that Google Play classified the transaction as purchased/restored and that
receipt data is present. For stronger tamper resistance or near-real-time
revocation, replace `ReceiptPresencePurchaseVerifier` with server-side Google
Play Developer API verification and Real-time Developer Notifications.

## app-ads.txt and store declarations

1. Copy `firebase-hosting/public/app-ads.txt.example` to
   `firebase-hosting/public/app-ads.txt`.
2. Replace the placeholder publisher ID with the personalized AdMob line.
3. Deploy Firebase Hosting and verify
   `https://windtorrent-hienao.web.app/app-ads.txt` returns HTTP 200.
4. Use that Firebase Hosting origin as the developer website in the Play store
   listing.
5. Update Play Console's Ads declaration and Data safety answers before the
   first ad-enabled release.

Never commit service-account credentials, signing material, or any secret used
by release automation. AdMob app and unit IDs are identifiers rather than
credentials, but the workflow keeps release configuration centralized in the
protected environment.
