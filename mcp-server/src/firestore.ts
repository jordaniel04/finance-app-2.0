export interface ServiceAccount {
  client_email: string;
  private_key: string;
  project_id?: string;
}

export interface Env {
  FIREBASE_PROJECT_ID: string;
  FIREBASE_SERVICE_ACCOUNT_JSON: string;
  MCP_AUTH_TOKEN?: string;
  DEFAULT_USER_ID?: string;
}

type FirestoreValue =
  | { nullValue: null }
  | { booleanValue: boolean }
  | { integerValue: string }
  | { doubleValue: number }
  | { timestampValue: string }
  | { stringValue: string }
  | { arrayValue: { values?: FirestoreValue[] } }
  | { mapValue: { fields?: Record<string, FirestoreValue> } };

export interface FirestoreDoc<T = Record<string, unknown>> {
  id: string;
  data: T;
}

let cachedToken: { token: string; expiresAt: number; email: string } | null = null;

function base64UrlEncode(input: Uint8Array | string): string {
  const bytes = typeof input === "string" ? new TextEncoder().encode(input) : input;
  let binary = "";
  for (let i = 0; i < bytes.length; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function pemToArrayBuffer(pem: string): ArrayBuffer {
  const clean = pem
    .replace(/-----BEGIN PRIVATE KEY-----/g, "")
    .replace(/-----END PRIVATE KEY-----/g, "")
    .replace(/\\n/g, "")
    .replace(/\s+/g, "");
  const binary = atob(clean);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes.buffer;
}

async function getAccessToken(sa: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cachedToken && cachedToken.email === sa.client_email && cachedToken.expiresAt > now + 60) {
    return cachedToken.token;
  }

  const header = base64UrlEncode(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const payload = base64UrlEncode(
    JSON.stringify({
      iss: sa.client_email,
      sub: sa.client_email,
      aud: "https://oauth2.googleapis.com/token",
      scope: "https://www.googleapis.com/auth/datastore",
      iat: now,
      exp: now + 3600,
    }),
  );

  const signingInput = `${header}.${payload}`;
  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToArrayBuffer(sa.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sig = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    key,
    new TextEncoder().encode(signingInput),
  );
  const jwt = `${signingInput}.${base64UrlEncode(new Uint8Array(sig))}`;

  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: jwt,
    }),
  });

  if (!res.ok) {
    throw new Error(`Error OAuth2 Google (${res.status}): ${await res.text()}`);
  }

  const json = (await res.json()) as { access_token: string; expires_in: number };
  cachedToken = {
    token: json.access_token,
    expiresAt: now + (json.expires_in ?? 3600),
    email: sa.client_email,
  };
  return cachedToken.token;
}

export function fromFirestoreValue(val: FirestoreValue): unknown {
  if ("nullValue" in val) return null;
  if ("booleanValue" in val) return val.booleanValue;
  if ("integerValue" in val) return Number(val.integerValue);
  if ("doubleValue" in val) return val.doubleValue;
  if ("timestampValue" in val) return val.timestampValue;
  if ("stringValue" in val) return val.stringValue;
  if ("arrayValue" in val) {
    return (val.arrayValue.values ?? []).map(fromFirestoreValue);
  }
  if ("mapValue" in val) {
    return fromFirestoreFields(val.mapValue.fields ?? {});
  }
  return null;
}

export function fromFirestoreFields(fields: Record<string, FirestoreValue>): Record<string, unknown> {
  const out: Record<string, unknown> = {};
  for (const [k, v] of Object.entries(fields)) {
    out[k] = fromFirestoreValue(v);
  }
  return out;
}

export function toFirestoreValue(val: unknown): FirestoreValue {
  if (val === null || val === undefined) return { nullValue: null };
  if (val instanceof Date) return { timestampValue: val.toISOString() };
  if (typeof val === "boolean") return { booleanValue: val };
  if (typeof val === "number") {
    return Number.isInteger(val) ? { integerValue: String(val) } : { doubleValue: val };
  }
  if (typeof val === "string") return { stringValue: val };
  if (Array.isArray(val)) {
    return { arrayValue: { values: val.map(toFirestoreValue) } };
  }
  if (typeof val === "object") {
    return { mapValue: { fields: toFirestoreFields(val as Record<string, unknown>) } };
  }
  return { stringValue: String(val) };
}

export function toFirestoreFields(obj: Record<string, unknown>): Record<string, FirestoreValue> {
  const fields: Record<string, FirestoreValue> = {};
  for (const [k, v] of Object.entries(obj)) {
    if (v !== undefined) {
      fields[k] = toFirestoreValue(v);
    }
  }
  return fields;
}

export class FirestoreClient {
  private projectId: string;
  private sa: ServiceAccount;

  constructor(env: Env) {
    if (!env.FIREBASE_SERVICE_ACCOUNT_JSON) {
      throw new Error("Falta la variable secreta FIREBASE_SERVICE_ACCOUNT_JSON.");
    }
    this.sa = JSON.parse(env.FIREBASE_SERVICE_ACCOUNT_JSON) as ServiceAccount;
    this.projectId = env.FIREBASE_PROJECT_ID || this.sa.project_id || "";
    if (!this.projectId) {
      throw new Error("Falta FIREBASE_PROJECT_ID.");
    }
  }

  private get baseUrl(): string {
    return `https://firestore.googleapis.com/v1/projects/${this.projectId}/databases/(default)/documents`;
  }

  async listCollection<T = Record<string, unknown>>(
    collection: string,
    pageSize = 300,
  ): Promise<FirestoreDoc<T>[]> {
    const token = await getAccessToken(this.sa);
    const docs: FirestoreDoc<T>[] = [];
    let pageToken: string | undefined;

    do {
      const url = new URL(`${this.baseUrl}/${collection}`);
      url.searchParams.set("pageSize", String(pageSize));
      if (pageToken) url.searchParams.set("pageToken", pageToken);

      const res = await fetch(url.toString(), {
        headers: { Authorization: `Bearer ${token}` },
      });
      if (!res.ok) {
        throw new Error(`Firestore list ${collection} (${res.status}): ${await res.text()}`);
      }

      const json = (await res.json()) as {
        documents?: Array<{ name: string; fields?: Record<string, FirestoreValue> }>;
        nextPageToken?: string;
      };

      for (const doc of json.documents ?? []) {
        const id = doc.name.split("/").pop() ?? "";
        docs.push({
          id,
          data: fromFirestoreFields(doc.fields ?? {}) as T,
        });
      }
      pageToken = json.nextPageToken;
    } while (pageToken);

    return docs;
  }

  async createDocument<T = Record<string, unknown>>(
    collection: string,
    data: Record<string, unknown>,
  ): Promise<FirestoreDoc<T>> {
    const token = await getAccessToken(this.sa);
    const res = await fetch(`${this.baseUrl}/${collection}`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ fields: toFirestoreFields(data) }),
    });

    if (!res.ok) {
      throw new Error(`Firestore create ${collection} (${res.status}): ${await res.text()}`);
    }

    const doc = (await res.json()) as { name: string; fields?: Record<string, FirestoreValue> };
    return {
      id: doc.name.split("/").pop() ?? "",
      data: fromFirestoreFields(doc.fields ?? {}) as T,
    };
  }

  async getDocument<T = Record<string, unknown>>(
    collection: string,
    docId: string,
  ): Promise<FirestoreDoc<T> | null> {
    const token = await getAccessToken(this.sa);
    const res = await fetch(`${this.baseUrl}/${collection}/${encodeURIComponent(docId)}`, {
      headers: { Authorization: `Bearer ${token}` },
    });
    if (res.status === 404) return null;
    if (!res.ok) {
      throw new Error(`Firestore get ${collection}/${docId} (${res.status}): ${await res.text()}`);
    }
    const doc = (await res.json()) as { name: string; fields?: Record<string, FirestoreValue> };
    return {
      id: doc.name.split("/").pop() ?? docId,
      data: fromFirestoreFields(doc.fields ?? {}) as T,
    };
  }

  async setDocument<T = Record<string, unknown>>(
    collection: string,
    docId: string,
    data: Record<string, unknown>,
  ): Promise<FirestoreDoc<T>> {
    const token = await getAccessToken(this.sa);
    const res = await fetch(`${this.baseUrl}/${collection}/${encodeURIComponent(docId)}`, {
      method: "PATCH",
      headers: {
        Authorization: `Bearer ${token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ fields: toFirestoreFields(data) }),
    });

    if (!res.ok) {
      throw new Error(`Firestore set ${collection}/${docId} (${res.status}): ${await res.text()}`);
    }

    const doc = (await res.json()) as { name: string; fields?: Record<string, FirestoreValue> };
    return {
      id: doc.name.split("/").pop() ?? docId,
      data: fromFirestoreFields(doc.fields ?? {}) as T,
    };
  }
}
