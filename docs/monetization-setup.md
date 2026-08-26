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

Release builds verify the Google Play purchase token through the stateless
Cloudflare Worker in `cloudflare/purchase-verifier`. The Worker calls
`purchases.productsv2.getproductpurchasev2` and stores no entitlement, token,
or verification result. No D1, KV, Durable Objects, RTDN, or scheduled trigger
is required.

The app treats the Google purchase state as the source of truth:

- `PURCHASED` keeps ad removal active. A refund without revoke remains active.
- `CANCELLED`, an invalid token, a product mismatch, or `PENDING` removes or
  does not grant the entitlement.
- API, OAuth, permission, quota, and network failures produce `unknown`; the
  app preserves its last known state instead of treating the failure as a
  revocation.

Automatic checks at startup and when returning to the foreground are limited
to one attempt per device every 12 hours. The timestamp is written before the
attempt, so repeated failures are also throttled. Tapping Restore purchases and
receiving a purchased/restored event bypass the interval and update the
timestamp after starting their check.

### Deploy the Cloudflare Worker

1. Enable the Google Play Android Developer API in the Google Cloud project.
2. Create a dedicated service account, invite it in Play Console, grant access
   to `com.hienao.windtorrent`, and grant the order/financial permissions needed
   to read purchases.
3. Download its JSON key to a secure location. Never commit it.
4. From `cloudflare/purchase-verifier`, run:

   ```bash
   npm install
   npm test
   npm run check
   npx wrangler login
   npx wrangler secret put GOOGLE_SERVICE_ACCOUNT_JSON < /secure/key.json
   npm run deploy
   ```

5. Verify `GET https://<worker-host>/health` returns `{"status":"ok"}`.
6. Add the full endpoint below as the protected `google-play-internal` GitHub
   Environment variable `PURCHASE_VERIFICATION_URL`:

   ```text
   https://<worker-host>/v1/purchases/remove-ads/verify
   ```

The Play release workflow rejects an empty endpoint, and the app rejects a
non-HTTPS endpoint. Debug/test builds without this define retain the local
receipt-presence verifier so local development does not require the Worker.

At two automatic attempts per active device per day, the Worker remains within
Cloudflare's 100,000 requests/day free allowance up to roughly 50,000 daily
active devices before purchase and manual-restore traffic. Monitor both
Cloudflare request usage and Google Play Developer API quota as usage grows.

## app-ads.txt and store declarations

1. Copy `firebase-hosting/public/app-ads.txt.example` to
   `firebase-hosting/public/app-ads.txt`.
2. Replace the placeholder publisher ID with the personalized AdMob line.
3. Deploy Firebase Hosting and verify
   `https://windtorrent-hienao.web.app/app-ads.txt` returns HTTP 200.
4. Use that Firebase Hosting origin as the developer website in the Play store
   listing.
5. Update Play Console's Ads declaration and Data safety answers before the
   first ad-enabled release. Disclose purchase-token verification through the
   developer-operated Cloudflare endpoint and Google Play Developer API.

Never commit service-account credentials, signing material, or any secret used
by release automation. AdMob app and unit IDs are identifiers rather than
credentials, but the workflow keeps release configuration centralized in the
protected environment.
