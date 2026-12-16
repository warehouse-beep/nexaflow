import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
};

interface ServiceAccount {
  client_email: string;
  private_key: string;
  project_id?: string;
}

interface CachedToken {
  accessToken: string;
  expiresAtMs: number;
}

let cachedToken: CachedToken | null = null;

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...corsHeaders,
      "Content-Type": "application/json; charset=utf-8",
    },
  });
}

function base64UrlEncode(input: Uint8Array | string): string {
  const bytes =
    typeof input === "string" ? new TextEncoder().encode(input) : input;
  let binary = "";
  for (let i = 0; i < bytes.length; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function pemToArrayBuffer(pem: string): ArrayBuffer {
  const normalized = pem
    .replace(/\\n/g, "\n")
    .replace(/-----BEGIN PRIVATE KEY-----/g, "")
    .replace(/-----END PRIVATE KEY-----/g, "")
    .replace(/\s+/g, "");
  const binary = atob(normalized);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes.buffer;
}

function loadServiceAccount(): ServiceAccount {
  let raw =
    Deno.env.get("stoke-bostana") ??
    Deno.env.get("FIREBASE_SERVICE_ACCOUNT_JSON") ??
    Deno.env.get("STOKE_BOSTANA");

  if (!raw || raw.trim().length === 0) {
    throw new Error(
      "لم يتم العثور على سر Service Account في Supabase Edge Function Secrets (stoke-bostana)."
    );
  }

  raw = raw.replace(/^\uFEFF/, "").trim();

  // إذا كان النص محاطاً بعلامتي تنصيص إضافيتين عند النسخ
  if (
    (raw.startsWith("'") && raw.endsWith("'")) ||
    (raw.startsWith('"') && raw.endsWith('"'))
  ) {
    const inner = raw.slice(1, -1).trim();
    if (inner.startsWith("{") && inner.endsWith("}")) {
      raw = inner;
    }
  }

  let parsed: ServiceAccount | null = null;
  try {
    parsed = JSON.parse(raw) as ServiceAccount;
  } catch {
    // محاولة معالجة فواصل الأسطر الحقيقية إذا تم لصقها داخل قيم JSON
    try {
      const sanitized = raw.replace(/"([^"\\]*(\\.[^"\\]*)*)"/g, (match) =>
        match.replace(/\r?\n/g, "\\n")
      );
      parsed = JSON.parse(sanitized) as ServiceAccount;
    } catch {
      parsed = null;
    }
  }

  if (!parsed) {
    const startsWithBrace = raw.startsWith("{");
    const endsWithBrace = raw.endsWith("}");
    const hasEmail = raw.includes("client_email");
    const hasKey = raw.includes("private_key");
    throw new Error(
      `قيمة السر stoke-bostana ليست JSON صالحاً (${
        !startsWithBrace || !endsWithBrace
          ? "لا يبدأ بـ { وينتهي بـ }"
          : "تنسيق الأقواس أو الاقتباسات غير سليم"
      }${!hasEmail || !hasKey ? " — ينقص client_email أو private_key" : ""}). يرجى نسخ محتوى ملف الـ Service Account JSON المحمّل من Firebase بالكامل كما هو وإعادة حفظه.`
    );
  }

  if (!parsed.client_email || !parsed.private_key) {
    throw new Error(
      "ملف Service Account غير مكتمل (ينقص client_email أو private_key)."
    );
  }
  return parsed;
}

async function getFirebaseAccessToken(sa: ServiceAccount): Promise<string> {
  const nowMs = Date.now();
  if (cachedToken && cachedToken.expiresAtMs - 60_000 > nowMs) {
    return cachedToken.accessToken;
  }

  const nowSec = Math.floor(nowMs / 1000);
  const header = base64UrlEncode(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const payload = base64UrlEncode(
    JSON.stringify({
      iss: sa.client_email,
      scope:
        "https://www.googleapis.com/auth/userinfo.email https://www.googleapis.com/auth/firebase.database",
      aud: "https://oauth2.googleapis.com/token",
      iat: nowSec,
      exp: nowSec + 3600,
    })
  );

  const unsignedJwt = `${header}.${payload}`;
  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToArrayBuffer(sa.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"]
  );

  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    key,
    new TextEncoder().encode(unsignedJwt)
  );
  const assertion = `${unsignedJwt}.${base64UrlEncode(new Uint8Array(signature))}`;

  const tokenResp = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });

  if (!tokenResp.ok) {
    const errText = await tokenResp.text();
    throw new Error(`فشل توثيق Google Service Account: ${errText}`);
  }

  const tokenData = (await tokenResp.json()) as {
    access_token: string;
    expires_in?: number;
  };
  cachedToken = {
    accessToken: tokenData.access_token,
    expiresAtMs: nowMs + (tokenData.expires_in ?? 3600) * 1000,
  };
  return cachedToken.accessToken;
}

function getDbBaseUrl(sa: ServiceAccount): string {
  const configured = Deno.env.get("FIREBASE_DATABASE_URL")?.trim();
  if (configured && configured.length > 0) {
    return configured.replace(/\/+$/, "");
  }
  const project = sa.project_id?.trim() || "stoke-bostana";
  return `https://${project}-default-rtdb.firebaseio.com`;
}

async function fetchRtdbJson(
  dbBaseUrl: string,
  path: string,
  accessToken: string,
  shallow = false
): Promise<unknown> {
  const cleanPath = path.replace(/^\/+/, "");
  const query = shallow
    ? `shallow=true&access_token=${encodeURIComponent(accessToken)}`
    : `access_token=${encodeURIComponent(accessToken)}`;
  const url = `${dbBaseUrl}/${cleanPath}.json?${query}`;
  const resp = await fetch(url);
  if (!resp.ok) {
    const txt = await resp.text();
    throw new Error(`خطأ قراءة Firebase (${resp.status}): ${txt}`);
  }
  return await resp.json();
}

function sanitizeKeySegment(key: string): string {
  return key.replace(/[.#$\[\]/\?]/g, "");
}

function isPlainObject(v: unknown): v is Record<string, unknown> {
  return typeof v === "object" && v !== null && !Array.isArray(v);
}

function toArrayFromListOrMap(val: unknown): unknown[] {
  if (Array.isArray(val)) {
    return val.filter((item) => item !== null && item !== undefined);
  }
  if (isPlainObject(val)) {
    const entries = Object.entries(val).filter(
      ([, v]) => v !== null && v !== undefined
    );
    const allNumeric = entries.every(([k]) => /^\d+$/.test(k));
    if (allNumeric) {
      entries.sort(([a], [b]) => Number(a) - Number(b));
    }
    return entries.map(([, v]) => v);
  }
  return [];
}

interface NormalizedSheet {
  sheetKey: string;
  sheetName: string;
  columns: string[];
  rows: Record<string, unknown>[];
}

function normalizeSheetPayload(
  sheetKey: string,
  sheetName: string,
  payload: unknown
): NormalizedSheet {
  if (payload === null || payload === undefined) {
    return { sheetKey, sheetName, columns: [], rows: [] };
  }

  let headers: string[] = [];
  let rawRows: unknown[] = [];

  if (isPlainObject(payload)) {
    const maybeName =
      typeof payload.name === "string"
        ? payload.name
        : typeof payload.sheetName === "string"
        ? payload.sheetName
        : typeof payload.title === "string"
        ? payload.title
        : sheetName;
    sheetName = maybeName;

    const candidateHeaders = payload.headers ?? payload.columns ?? payload.cols;
    if (candidateHeaders !== undefined) {
      headers = toArrayFromListOrMap(candidateHeaders).map((h, i) => {
        const s = String(h ?? "").trim();
        return s.length > 0 ? s : `عمود ${i + 1}`;
      });
    }

    const candidateRows =
      payload.rows ?? payload.data ?? payload.records ?? payload.items;
    if (candidateRows !== undefined) {
      rawRows = toArrayFromListOrMap(candidateRows);
    } else {
      // Check if object values themselves are row records
      const entries = Object.entries(payload).filter(
        ([k]) =>
          ![
            "name",
            "sheetName",
            "title",
            "headers",
            "columns",
            "cols",
            "updatedAt",
            "uploadedAt",
            "meta",
          ].includes(k)
      );
      if (entries.length > 0) {
        const values = entries.map(([, v]) => v);
        if (values.every((v) => isPlainObject(v) || Array.isArray(v))) {
          rawRows = values;
        } else {
          // Single flat record
          rawRows = [payload];
        }
      }
    }
  } else if (Array.isArray(payload)) {
    rawRows = payload.filter((r) => r !== null && r !== undefined);
  }

  // Case 1: 2D array (rows are arrays)
  if (rawRows.length > 0 && Array.isArray(rawRows[0])) {
    const matrix = rawRows as unknown[][];
    let startIdx = 0;
    if (headers.length === 0 && matrix.length > 0) {
      headers = matrix[0].map((cell, i) => {
        const s = String(cell ?? "").trim();
        return s.length > 0 ? s : `عمود ${i + 1}`;
      });
      startIdx = 1;
    }

    const normalizedRows: Record<string, unknown>[] = [];
    for (let r = startIdx; r < matrix.length; r++) {
      const rowArr = Array.isArray(matrix[r]) ? matrix[r] : [matrix[r]];
      const obj: Record<string, unknown> = {};
      let hasValue = false;
      const maxCols = Math.max(headers.length, rowArr.length);
      for (let c = 0; c < maxCols; c++) {
        const colName = headers[c] ?? `عمود ${c + 1}`;
        if (!headers[c]) headers[c] = colName;
        const val = rowArr[c];
        if (val !== null && val !== undefined && String(val).trim() !== "") {
          hasValue = true;
        }
        obj[colName] = val ?? "";
      }
      if (hasValue) normalizedRows.push(obj);
    }
    return { sheetKey, sheetName, columns: headers, rows: normalizedRows };
  }

  // Case 2: Array of row objects
  const objectRows = rawRows.filter((r) => isPlainObject(r)) as Record<
    string,
    unknown
  >[];
  const colSet = new Set<string>(headers);
  for (const row of objectRows) {
    for (const k of Object.keys(row)) {
      colSet.add(k);
    }
  }

  return {
    sheetKey,
    sheetName,
    columns: Array.from(colSet),
    rows: objectRows,
  };
}

const META_KEYS = new Set([
  "name",
  "fileName",
  "filename",
  "title",
  "updatedAt",
  "uploadedAt",
  "createdAt",
  "uploadedBy",
  "meta",
  "metadata",
]);

function normalizeExcelFile(
  fileKey: string,
  rawFile: unknown
): {
  fileKey: string;
  displayName: string;
  updatedAt: string | null;
  sheets: NormalizedSheet[];
} {
  let displayName = fileKey;
  let updatedAt: string | null = null;
  const sheets: NormalizedSheet[] = [];

  if (Array.isArray(rawFile)) {
    sheets.push(normalizeSheetPayload("default", "البيانات", rawFile));
    return { fileKey, displayName, updatedAt, sheets };
  }

  if (!isPlainObject(rawFile)) {
    return { fileKey, displayName, updatedAt, sheets };
  }

  if (typeof rawFile.fileName === "string" && rawFile.fileName.trim()) {
    displayName = rawFile.fileName.trim();
  } else if (typeof rawFile.filename === "string" && rawFile.filename.trim()) {
    displayName = rawFile.filename.trim();
  } else if (typeof rawFile.name === "string" && rawFile.name.trim()) {
    displayName = rawFile.name.trim();
  } else if (typeof rawFile.title === "string" && rawFile.title.trim()) {
    displayName = rawFile.title.trim();
  }

  const rawDate = rawFile.updatedAt ?? rawFile.uploadedAt ?? rawFile.createdAt;
  if (typeof rawDate === "string" || typeof rawDate === "number") {
    updatedAt = String(rawDate);
  }

  // Shape A/B: rawFile.sheets exists
  if (isPlainObject(rawFile.sheets)) {
    for (const [sKey, sVal] of Object.entries(rawFile.sheets)) {
      sheets.push(normalizeSheetPayload(sKey, sKey, sVal));
    }
    return { fileKey, displayName, updatedAt, sheets };
  }

  if (Array.isArray(rawFile.sheets)) {
    rawFile.sheets.forEach((sVal, idx) => {
      const sKey = `sheet_${idx}`;
      const sName =
        isPlainObject(sVal) && typeof sVal.name === "string"
          ? sVal.name
          : `شيت ${idx + 1}`;
      sheets.push(normalizeSheetPayload(sKey, sName, sVal));
    });
    return { fileKey, displayName, updatedAt, sheets };
  }

  // Shape E: rawFile directly has headers/rows/data
  if (
    rawFile.rows !== undefined ||
    rawFile.data !== undefined ||
    rawFile.headers !== undefined
  ) {
    sheets.push(normalizeSheetPayload("default", displayName, rawFile));
    return { fileKey, displayName, updatedAt, sheets };
  }

  // Shape C: Each non-meta child key in rawFile is a sheet
  const candidateEntries = Object.entries(rawFile).filter(
    ([k, v]) => !META_KEYS.has(k) && v !== null && v !== undefined
  );

  // Check if all children are primitive scalars -> single-row file
  if (
    candidateEntries.length > 0 &&
    candidateEntries.every(([, v]) => !isPlainObject(v) && !Array.isArray(v))
  ) {
    sheets.push(normalizeSheetPayload("default", displayName, rawFile));
    return { fileKey, displayName, updatedAt, sheets };
  }

  for (const [sKey, sVal] of candidateEntries) {
    sheets.push(normalizeSheetPayload(sKey, sKey, sVal));
  }

  return { fileKey, displayName, updatedAt, sheets };
}

function isFilePermitted(scopes: string[], fileKey: string): boolean {
  if (scopes.includes("*")) return true;
  if (scopes.includes(fileKey)) return true;
  return scopes.some((s) => s.startsWith(`${fileKey}::`));
}

function isSheetPermitted(
  scopes: string[],
  fileKey: string,
  sheetKey: string
): boolean {
  if (scopes.includes("*")) return true;
  if (scopes.includes(fileKey)) return true;
  return scopes.includes(`${fileKey}::${sheetKey}`);
}

async function discoverCatalog(
  dbBaseUrl: string,
  accessToken: string
): Promise<
  Array<{
    fileKey: string;
    displayName: string;
    updatedAt: string | null;
    sheets: Array<{ sheetKey: string; sheetName: string }>;
  }>
> {
  const shallowRoot = await fetchRtdbJson(
    dbBaseUrl,
    "excel_data",
    accessToken,
    true
  );

  if (!isPlainObject(shallowRoot)) {
    return [];
  }

  const fileKeys = Object.keys(shallowRoot);

  const catalog = await Promise.all(
    fileKeys.map(async (fileKey) => {
      const encodedFile = encodeURIComponent(fileKey);
      const fileShallow = await fetchRtdbJson(
        dbBaseUrl,
        `excel_data/${encodedFile}`,
        accessToken,
        true
      );

      let displayName = fileKey;
      let updatedAt: string | null = null;
      const sheets: Array<{ sheetKey: string; sheetName: string }> = [];

      if (isPlainObject(fileShallow)) {
        const keys = Object.keys(fileShallow);

        for (const nameKey of ["fileName", "filename", "name", "title"]) {
          if (keys.includes(nameKey)) {
            const val = await fetchRtdbJson(
              dbBaseUrl,
              `excel_data/${encodedFile}/${nameKey}`,
              accessToken,
              false
            );
            if (typeof val === "string" && val.trim()) {
              displayName = val.trim();
              break;
            }
          }
        }

        for (const dateKey of ["updatedAt", "uploadedAt", "createdAt"]) {
          if (keys.includes(dateKey)) {
            const val = await fetchRtdbJson(
              dbBaseUrl,
              `excel_data/${encodedFile}/${dateKey}`,
              accessToken,
              false
            );
            if (typeof val === "string" || typeof val === "number") {
              updatedAt = String(val);
              break;
            }
          }
        }

        if (keys.includes("sheets")) {
          const sheetsShallow = await fetchRtdbJson(
            dbBaseUrl,
            `excel_data/${encodedFile}/sheets`,
            accessToken,
            true
          );
          if (isPlainObject(sheetsShallow)) {
            for (const sKey of Object.keys(sheetsShallow)) {
              sheets.push({ sheetKey: sKey, sheetName: sKey });
            }
          }
        } else if (
          keys.includes("rows") ||
          keys.includes("data") ||
          keys.includes("headers")
        ) {
          sheets.push({ sheetKey: "default", sheetName: displayName });
        } else {
          const sheetKeys = keys.filter((k) => !META_KEYS.has(k));
          // If keys look like row indices "0", "1", "2"... treat as single sheet
          if (
            sheetKeys.length > 0 &&
            sheetKeys.every((k) => /^\d+$/.test(k))
          ) {
            sheets.push({ sheetKey: "default", sheetName: displayName });
          } else {
            for (const sKey of sheetKeys) {
              sheets.push({ sheetKey: sKey, sheetName: sKey });
            }
          }
        }
      } else {
        sheets.push({ sheetKey: "default", sheetName: displayName });
      }

      return { fileKey, displayName, updatedAt, sheets };
    })
  );

  return catalog;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) {
      return jsonResponse({ error: "يجب تسجيل الدخول أولاً." }, 401);
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
    const supabase = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: authHeader } },
    });

    const {
      data: { user },
      error: userError,
    } = await supabase.auth.getUser();

    if (userError || !user) {
      return jsonResponse({ error: "جلسة المستخدم غير صالحة." }, 401);
    }

    const { data: profile, error: profileError } = await supabase
      .from("profiles")
      .select("role, is_active, can_view_reports, allowed_report_scopes")
      .eq("id", user.id)
      .single();

    if (profileError || !profile) {
      return jsonResponse({ error: "تعذر قراءة صلاحيات المستخدم." }, 403);
    }

    if (!profile.is_active) {
      return jsonResponse({ error: "تم إيقاف هذا الحساب." }, 403);
    }

    const isAdmin = profile.role === "admin";
    const canViewReports = isAdmin || profile.can_view_reports === true;

    if (!canViewReports) {
      return jsonResponse(
        { error: "ليس لديك صلاحية للاطلاع على الأرصدة والتقارير." },
        403
      );
    }

    const scopes: string[] = isAdmin
      ? ["*"]
      : Array.isArray(profile.allowed_report_scopes)
      ? profile.allowed_report_scopes.map((e: unknown) => String(e))
      : [];

    const body =
      req.method === "POST"
        ? await req.json().catch(() => ({}))
        : {};
    const action = typeof body?.action === "string" ? body.action : "list_catalog";

    const sa = loadServiceAccount();
    const accessToken = await getFirebaseAccessToken(sa);
    const dbBaseUrl = getDbBaseUrl(sa);

    if (action === "list_all_scopes") {
      if (!isAdmin) {
        return jsonResponse(
          { error: "هذه العملية متاحة لمدير النظام فقط." },
          403
        );
      }
      const catalog = await discoverCatalog(dbBaseUrl, accessToken);
      return jsonResponse({ files: catalog });
    }

    if (action === "list_catalog") {
      const catalog = await discoverCatalog(dbBaseUrl, accessToken);
      const permitted = catalog
        .filter((f) => isFilePermitted(scopes, f.fileKey))
        .map((f) => ({
          ...f,
          sheets: f.sheets.filter((s) =>
            isSheetPermitted(scopes, f.fileKey, s.sheetKey)
          ),
        }))
        .filter((f) => f.sheets.length > 0 || scopes.includes("*") || scopes.includes(f.fileKey));

      return jsonResponse({ files: permitted });
    }

    if (action === "get_file") {
      const rawFileKey = typeof body?.fileKey === "string" ? body.fileKey : "";
      const fileKey = sanitizeKeySegment(rawFileKey);
      if (!fileKey) {
        return jsonResponse({ error: "يرجى تحديد اسم الملف المطلوب." }, 400);
      }

      if (!isFilePermitted(scopes, fileKey)) {
        return jsonResponse(
          { error: "ليس لديك صلاحية للاطلاع على هذا الملف." },
          403
        );
      }

      const rawFile = await fetchRtdbJson(
        dbBaseUrl,
        `excel_data/${encodeURIComponent(fileKey)}`,
        accessToken,
        false
      );

      if (rawFile === null) {
        return jsonResponse(
          { error: "لم يتم العثور على الملف في قاعدة البيانات (ربما تم حذفه)." },
          404
        );
      }

      const normalized = normalizeExcelFile(fileKey, rawFile);
      const filteredSheets = normalized.sheets.filter((s) =>
        isSheetPermitted(scopes, fileKey, s.sheetKey)
      );

      return jsonResponse({
        fileKey: normalized.fileKey,
        displayName: normalized.displayName,
        updatedAt: normalized.updatedAt,
        sheets: filteredSheets,
      });
    }

    return jsonResponse({ error: "عملية غير معروفة." }, 400);
  } catch (err) {
    const message = err instanceof Error ? err.message : String(err);
    return jsonResponse({ error: message }, 500);
  }
});
