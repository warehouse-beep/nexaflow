const fs = require("fs");
const path = require("path");
const express = require("express");
const qrcode = require("qrcode-terminal");
const pino = require("pino");
const {
  default: makeWASocket,
  useMultiFileAuthState,
  DisconnectReason,
  fetchLatestBaileysVersion,
} = require("@whiskeysockets/baileys");

const PORT = Number(process.env.PORT || 3100);
const API_SECRET = (process.env.BRIDGE_SECRET || "").trim();
const AUTH_DIR = path.resolve("./wa_auth");

const app = express();
app.use(express.json({ limit: "1mb" }));
app.use((_req, res, next) => {
  res.header("Access-Control-Allow-Origin", "*");
  res.header(
    "Access-Control-Allow-Headers",
    "Origin, X-Requested-With, Content-Type, Accept, Authorization, x-api-key"
  );
  res.header("Access-Control-Allow-Methods", "GET, POST, OPTIONS");
  if (_req.method === "OPTIONS") return res.sendStatus(200);
  next();
});

let sock = null;
let connectionStatus = "connecting"; // connecting | waiting_qr | waiting_pairing | connected | disconnected
let latestQr = null;
let latestPairingCode = null;
let connectedPhone = null;
let connectedName = null;
let lastError = null;
let isStarting = false;

async function startWhatsApp({ resetAuth = false } = {}) {
  if (isStarting) return;
  isStarting = true;

  try {
    if (resetAuth) {
      try {
        if (sock) {
          sock.ev.removeAllListeners();
          sock.end(undefined);
        }
      } catch (_) {}
      sock = null;
      fs.rmSync(AUTH_DIR, { recursive: true, force: true });
      latestQr = null;
      latestPairingCode = null;
      connectedPhone = null;
      connectedName = null;
      lastError = null;
    }

    connectionStatus = "connecting";
    const { state, saveCreds } = await useMultiFileAuthState(AUTH_DIR);
    const { version } = await fetchLatestBaileysVersion();

    sock = makeWASocket({
      version,
      auth: state,
      logger: pino({ level: "silent" }),
      printQRInTerminal: false,
      browser: ["WarehouseOps", "Chrome", "1.0.0"],
    });

    sock.ev.on("creds.update", saveCreds);

    sock.ev.on("connection.update", async (update) => {
      const { connection, lastDisconnect, qr } = update;

      if (qr) {
        latestQr = qr;
        if (!latestPairingCode) {
          connectionStatus = "waiting_qr";
        }
        console.log("\nامسح رمز QR التالي من تطبيق واتساب (الأجهزة المرتبطة):\n");
        qrcode.generate(qr, { small: true });
      }

      if (connection === "open") {
        connectionStatus = "connected";
        latestQr = null;
        latestPairingCode = null;
        lastError = null;
        connectedPhone = sock?.user?.id ? String(sock.user.id).split(":")[0] : null;
        connectedName = sock?.user?.name || null;
        console.log("\n✅ تم الاتصال بواتساب بنجاح!", connectedPhone || "");

        try {
          const groups = await sock.groupFetchAllParticipating();
          console.log("\n📌 الجروبات المتاحة:");
          Object.values(groups).forEach((g) => {
            console.log(` - ${g.subject} => ${g.id}`);
          });
        } catch (e) {
          console.log("تعذر جلب قائمة الجروبات:", e.message);
        }
      }

      if (connection === "close") {
        const statusCode = lastDisconnect?.error?.output?.statusCode;
        const shouldReconnect = statusCode !== DisconnectReason.loggedOut;
        connectionStatus = "disconnected";
        connectedPhone = null;
        connectedName = null;
        lastError = lastDisconnect?.error?.message || null;
        console.log("انقطع الاتصال، إعادة المحاولة:", shouldReconnect, lastError || "");

        if (shouldReconnect) {
          setTimeout(() => startWhatsApp(), 3000);
        } else {
          latestQr = null;
          latestPairingCode = null;
          fs.rmSync(AUTH_DIR, { recursive: true, force: true });
          setTimeout(() => startWhatsApp(), 2000);
        }
      }
    });
  } catch (err) {
    lastError = err.message || String(err);
    connectionStatus = "disconnected";
    console.error("خطأ في تشغيل الواتساب:", lastError);
  } finally {
    isStarting = false;
  }
}

function checkAuth(req, res, next) {
  if (!API_SECRET) return next();
  const bearer = (req.headers.authorization || "").replace(/^Bearer\s+/i, "").trim();
  const apiKey = (req.headers["x-api-key"] || "").trim();
  if (bearer === API_SECRET || apiKey === API_SECRET) {
    return next();
  }
  return res.status(401).json({ error: "رمز الأمان غير صحيح" });
}

app.get("/health", (_req, res) => {
  res.json({
    status: connectionStatus,
    phone: connectedPhone,
    name: connectedName,
  });
});

app.get("/status", checkAuth, (_req, res) => {
  res.json({
    status: connectionStatus,
    qr: latestQr,
    pairingCode: latestPairingCode,
    phone: connectedPhone,
    name: connectedName,
    lastError,
  });
});

app.post("/pairing-code", checkAuth, async (req, res) => {
  try {
    const rawPhone = String(req.body?.phoneNumber || "");
    const digits = rawPhone.replace(/\D/g, "");
    if (digits.length < 8 || digits.length > 15) {
      return res.status(400).json({
        error: "أدخل رقم الهاتف بالصيغة الدولية بدون + أو مسافات (مثال: 201012345678).",
      });
    }

    if (connectionStatus === "connected") {
      return res.status(400).json({
        error: "الواتساب متصل بالفعل. استخدم زر قطع الربط أولاً إذا أردت ربط رقم آخر.",
      });
    }

    if (!sock || sock.authState?.creds?.registered) {
      await startWhatsApp({ resetAuth: true });
      await new Promise((r) => setTimeout(r, 1500));
    }

    if (!sock) {
      return res.status(503).json({ error: "تعذر تهيئة جلسة الواتساب حالياً، حاول بعد لحظات." });
    }

    const code = await sock.requestPairingCode(digits);
    const formatted =
      typeof code === "string" && code.length === 8
        ? `${code.slice(0, 4)}-${code.slice(4)}`
        : String(code);

    latestPairingCode = formatted;
    connectionStatus = "waiting_pairing";
    lastError = null;

    return res.json({
      ok: true,
      pairingCode: formatted,
      status: connectionStatus,
    });
  } catch (err) {
    lastError = err.message || String(err);
    return res.status(500).json({
      error: `تعذر استخراج رمز التأكيد: ${lastError}`,
    });
  }
});

app.post("/disconnect", checkAuth, async (_req, res) => {
  try {
    try {
      if (sock && connectionStatus === "connected") {
        await sock.logout();
      }
    } catch (_) {}

    await startWhatsApp({ resetAuth: true });
    return res.json({
      ok: true,
      status: connectionStatus,
    });
  } catch (err) {
    return res.status(500).json({ error: err.message || String(err) });
  }
});

app.get("/groups", checkAuth, async (_req, res) => {
  try {
    if (!sock || connectionStatus !== "connected") {
      return res.status(503).json({ error: "واتساب غير متصل بعد. امسح الباركود أو اربط برمز التأكيد أولاً." });
    }
    const groups = await sock.groupFetchAllParticipating();
    const list = Object.values(groups)
      .map((g) => ({
        jid: g.id,
        subject: g.subject || "جروب بدون اسم",
        participantsCount: g.participants?.length || 0,
      }))
      .sort((a, b) => a.subject.localeCompare(b.subject, "ar"));

    res.json({ groups: list });
  } catch (err) {
    res.status(500).json({ error: err.message || String(err) });
  }
});

app.post("/send-group-message", checkAuth, async (req, res) => {
  try {
    if (!sock || connectionStatus !== "connected") {
      return res.status(503).json({ error: "بوابة الواتساب غير متصلة حالياً" });
    }

    const { groupJid, message } = req.body || {};
    if (!groupJid || !message) {
      return res.status(400).json({ error: "يجب تحديد groupJid و message" });
    }

    await sock.sendMessage(groupJid, { text: String(message) });
    return res.json({ ok: true, groupJid });
  } catch (err) {
    return res.status(500).json({ error: err.message || String(err) });
  }
});

app.listen(PORT, () => {
  console.log(`🚀 خادم بوابة الواتساب يعمل على المنفذ ${PORT}`);
  startWhatsApp();
});
