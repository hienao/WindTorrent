import {
  evaluatePurchase,
  type GoogleProductPurchaseV2,
  type VerificationResult,
} from "./purchase-state";

interface Env {
  GOOGLE_SERVICE_ACCOUNT_JSON: string;
  PACKAGE_NAME: string;
  PRODUCT_ID: string;
}

interface ServiceAccountCredentials {
  client_email: string;
  private_key: string;
  token_uri?: string;
}

interface GoogleAccessTokenResponse {
  access_token: string;
  expires_in: number;
}

interface VerifyRequest {
  purchaseToken: string;
}

interface CachedAccessToken {
  value: string;
  expiresAt: number;
}

const androidPublisherScope =
  "https://www.googleapis.com/auth/androidpublisher";
const defaultTokenUri = "https://oauth2.googleapis.com/token";
const maximumRequestBytes = 16 * 1024;
const maximumPurchaseTokenLength = 4096;

let cachedAccessToken: CachedAccessToken | undefined;
let accessTokenRequest: Promise<CachedAccessToken> | undefined;

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);

    if (request.method === "GET" && url.pathname === "/health") {
      return jsonResponse({ status: "ok" }, 200);
    }

    if (
      request.method !== "POST" ||
      url.pathname !== "/v1/purchases/remove-ads/verify"
    ) {
      return jsonResponse({ error: "not_found" }, 404);
    }

    const contentLength = Number(request.headers.get("content-length") ?? "0");
    if (contentLength > maximumRequestBytes) {
      return jsonResponse({ error: "request_too_large" }, 413);
    }

    let body: VerifyRequest;
    try {
      const rawBody = await request.text();
      if (new TextEncoder().encode(rawBody).byteLength > maximumRequestBytes) {
        return jsonResponse({ error: "request_too_large" }, 413);
      }
      body = JSON.parse(rawBody) as VerifyRequest;
    } catch {
      return jsonResponse({ error: "invalid_json" }, 400);
    }

    if (
      typeof body.purchaseToken !== "string" ||
      body.purchaseToken.length === 0 ||
      body.purchaseToken.length > maximumPurchaseTokenLength
    ) {
      return jsonResponse({ error: "invalid_purchase_token" }, 400);
    }

    try {
      const result = await verifyPurchase(body.purchaseToken, env);
      return jsonResponse(result, 200);
    } catch (error) {
      console.error("Purchase verification temporarily unavailable", error);
      return jsonResponse(
        { state: "unknown", reason: "verification_unavailable" },
        503,
      );
    }
  },
} satisfies ExportedHandler<Env>;

async function verifyPurchase(
  purchaseToken: string,
  env: Env,
): Promise<VerificationResult> {
  const accessToken = await getGoogleAccessToken(env.GOOGLE_SERVICE_ACCOUNT_JSON);
  const endpoint =
    "https://androidpublisher.googleapis.com/androidpublisher/v3/applications/" +
    `${encodeURIComponent(env.PACKAGE_NAME)}/purchases/productsv2/tokens/` +
    encodeURIComponent(purchaseToken);
  const response = await fetch(endpoint, {
    headers: { authorization: `Bearer ${accessToken}` },
  });

  if (
    response.status === 400 ||
    response.status === 404 ||
    response.status === 410
  ) {
    return { state: "inactive", reason: "invalid_purchase_token" };
  }
  if (!response.ok) {
    throw new Error(`Google Play Developer API returned ${response.status}.`);
  }

  const purchase = (await response.json()) as GoogleProductPurchaseV2;
  return evaluatePurchase(purchase, env.PRODUCT_ID);
}

async function getGoogleAccessToken(
  rawCredentials: string,
): Promise<string> {
  const now = Date.now();
  if (cachedAccessToken && cachedAccessToken.expiresAt - now > 5 * 60 * 1000) {
    return cachedAccessToken.value;
  }

  accessTokenRequest ??= requestGoogleAccessToken(rawCredentials).finally(() => {
    accessTokenRequest = undefined;
  });
  cachedAccessToken = await accessTokenRequest;
  return cachedAccessToken.value;
}

async function requestGoogleAccessToken(
  rawCredentials: string,
): Promise<CachedAccessToken> {
  const credentials = JSON.parse(rawCredentials) as ServiceAccountCredentials;
  if (!credentials.client_email || !credentials.private_key) {
    throw new Error("Google service account credentials are incomplete.");
  }

  const issuedAt = Math.floor(Date.now() / 1000);
  const tokenUri = credentials.token_uri ?? defaultTokenUri;
  const assertion = await createSignedJwt(credentials, tokenUri, issuedAt);
  const response = await fetch(tokenUri, {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });

  if (!response.ok) {
    throw new Error(`Google OAuth returned ${response.status}.`);
  }
  const token = (await response.json()) as GoogleAccessTokenResponse;
  if (!token.access_token || !token.expires_in) {
    throw new Error("Google OAuth response is incomplete.");
  }

  return {
    value: token.access_token,
    expiresAt: Date.now() + token.expires_in * 1000,
  };
}

async function createSignedJwt(
  credentials: ServiceAccountCredentials,
  audience: string,
  issuedAt: number,
): Promise<string> {
  const header = encodeJson({ alg: "RS256", typ: "JWT" });
  const claims = encodeJson({
    iss: credentials.client_email,
    scope: androidPublisherScope,
    aud: audience,
    iat: issuedAt,
    exp: issuedAt + 3600,
  });
  const unsignedToken = `${header}.${claims}`;
  const privateKey = await crypto.subtle.importKey(
    "pkcs8",
    pemToArrayBuffer(credentials.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    privateKey,
    new TextEncoder().encode(unsignedToken),
  );
  return `${unsignedToken}.${base64Url(new Uint8Array(signature))}`;
}

function encodeJson(value: object): string {
  return base64Url(new TextEncoder().encode(JSON.stringify(value)));
}

function pemToArrayBuffer(pem: string): ArrayBuffer {
  const base64 = pem
    .replace("-----BEGIN PRIVATE KEY-----", "")
    .replace("-----END PRIVATE KEY-----", "")
    .replace(/\s/g, "");
  const bytes = Uint8Array.from(atob(base64), (character) =>
    character.charCodeAt(0),
  );
  return bytes.buffer;
}

function base64Url(bytes: Uint8Array): string {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary)
    .replace(/=/g, "")
    .replace(/\+/g, "-")
    .replace(/\//g, "_");
}

function jsonResponse(body: object, status: number): Response {
  return Response.json(body, {
    status,
    headers: {
      "cache-control": "no-store",
      "content-type": "application/json; charset=utf-8",
    },
  });
}
