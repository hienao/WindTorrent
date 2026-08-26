# WindTorrent purchase verifier

Stateless Cloudflare Worker that validates the `remove_ads` Google Play
purchase token. It stores no entitlement or order data and uses no KV, D1,
Durable Objects, Queues, or Cron Triggers.

## Configure and deploy

1. In Google Play Console, grant a dedicated service account access to the app
   and the permissions required to view orders and manage subscriptions/orders.
2. Download its JSON key without committing it to Git.
3. Install and validate the Worker:

   ```bash
   npm install
   npm test
   npm run check
   ```

4. Save the complete JSON file as an encrypted Worker secret:

   ```bash
   npx wrangler secret put GOOGLE_SERVICE_ACCOUNT_JSON < /secure/key.json
   ```

5. Deploy and note the resulting HTTPS URL:

   ```bash
   npm run deploy
   ```

The app endpoint is:

```text
https://<worker-host>/v1/purchases/remove-ads/verify
```

Set that full endpoint as the release build's `PURCHASE_VERIFICATION_URL`.

## Status policy

- `PURCHASED`: active, including a refund that has not been revoked.
- `CANCELLED`, invalid token, product mismatch, or pending: inactive.
- Google OAuth/API outage, permission error, quota error, or unknown enum:
  unknown. The app keeps its current local state and retries later.

The OAuth access token is cached only in Worker memory until shortly before it
expires. Purchase tokens and verification results are not persisted.
