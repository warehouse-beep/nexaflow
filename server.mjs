import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';

const PORT = Number(process.env.PORT || 3000);
const HOST = '0.0.0.0';
const ROOT_DIR = process.cwd();

const MIME_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
};

function renderPreviewHtml() {
  return `<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>نظام إدارة عمليات المخازن — بستانا</title>
  <style>
    :root {
      --bg: #F4F6F9;
      --surface: #FFFFFF;
      --primary: #0F2942;
      --accent: #1E40AF;
      --success: #15803D;
      --text: #0F172A;
      --muted: #475569;
      --border: #E2E8F0;
    }
    * { box-sizing: border-box; }
    body {
      margin: 0;
      font-family: "Cairo", "Segoe UI", Tahoma, Arial, sans-serif;
      background: linear-gradient(180deg, #EAF0F6 0%, var(--bg) 280px);
      color: var(--text);
      min-height: 100vh;
      display: flex;
      justify-content: center;
      padding: 28px 16px 40px;
    }
    .container { width: 100%; max-width: 780px; }
    .card {
      background: var(--surface);
      border: 1px solid var(--border);
      border-radius: 18px;
      padding: 24px;
      box-shadow: 0 8px 24px rgba(15, 41, 66, 0.06);
      margin-bottom: 16px;
    }
    .hero { text-align: center; }
    .logo {
      width: 80px;
      height: 80px;
      border-radius: 18px;
      object-fit: cover;
      border: 1px solid var(--border);
      margin-bottom: 12px;
    }
    h1 { margin: 0 0 8px; font-size: 22px; color: var(--primary); }
    p { margin: 0; color: var(--muted); line-height: 1.7; font-size: 14.5px; }
    .actions {
      display: grid;
      grid-template-columns: repeat(auto-fit, minmax(220px, 1fr));
      gap: 12px;
      margin-top: 18px;
    }
    .btn {
      display: inline-flex;
      align-items: center;
      justify-content: center;
      padding: 13px 16px;
      border-radius: 12px;
      font-weight: 700;
      text-decoration: none;
      font-size: 14.5px;
      transition: opacity 0.15s ease;
    }
    .btn:hover { opacity: 0.92; }
    .btn-primary { background: var(--primary); color: #fff; }
    .btn-success { background: var(--success); color: #fff; }
    ul { margin: 10px 0 0; padding-right: 20px; color: var(--muted); line-height: 1.9; font-size: 14px; }
  </style>
</head>
<body>
  <main class="container">
    <section class="card hero">
      <img class="logo" src="/assets/images/logo.jpg" alt="شعار نظام إدارة المخازن" />
      <h1>نظام إدارة عمليات المخازن — بستانا</h1>
      <p>
        هذا المشروع مبني باستخدام <strong>Flutter + Supabase</strong> ويتم بناؤه ونشره تلقائياً عبر
        <strong>GitHub Actions</strong> على الأندرويد (APK) والويندوز (EXE) والويب (PWA).
      </p>
      <div class="actions">
        <a class="btn btn-primary" href="https://warehouse-beep.github.io/nexaflow/" target="_blank" rel="noopener">
          فتح تطبيق الويب المباشر
        </a>
        <a class="btn btn-success" href="https://warehouse-beep.github.io/nexaflow/download.html" target="_blank" rel="noopener">
          بوابة التحميل (Android / Windows / Web)
        </a>
        <a class="btn btn-primary" style="background:#B45309;grid-column:1 / -1;" href="/arena.html">
          تجربة لعبة الاستراحة (ساحة الإقصاء)
        </a>
      </div>
    </section>
    <section class="card">
      <h2 style="margin:0 0 8px;font-size:17px;color:var(--primary);">آخر التحديثات الجاهزة للنشر</h2>
      <ul>
        <li>تسمية القسم الرئيسي باسم <strong>بستانا</strong> وإضافة أقسام <strong>التحويل</strong> و<strong>المشتريات</strong> و<strong>المبيعات</strong>.</li>
        <li>نوع حركة مستقل <strong>«تحويل»</strong> لقسم التحويل في بستانا والغير.</li>
        <li>تصدير التقرير اليومي المجمع كملف <strong>PDF عربي منسق بجداول</strong> للواتساب.</li>
        <li>شاشة <strong>فحص الصنف بالباركود</strong> مع كروت إجمالية وتفصيل الحركات حسب الأقسام الفرعية.</li>
      </ul>
    </section>
  </main>
</body>
</html>`;
}

const OPEN_ROOMS = new Map();
const ROOM_TTL_MS = 120_000;

function pruneRooms() {
  const now = Date.now();
  for (const [id, room] of OPEN_ROOMS) {
    if (now - room.updatedAt > ROOM_TTL_MS) OPEN_ROOMS.delete(id);
  }
}

function readJsonBody(req) {
  return new Promise((resolve) => {
    let raw = '';
    req.on('data', (chunk) => {
      raw += chunk;
      if (raw.length > 8192) req.destroy();
    });
    req.on('end', () => {
      try {
        resolve(JSON.parse(raw || '{}'));
      } catch {
        resolve({});
      }
    });
    req.on('error', () => resolve({}));
  });
}

function sendJson(res, status, data) {
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'no-store',
  });
  res.end(JSON.stringify(data));
}

function cleanStr(val, maxLen, fallback = '') {
  return String(val ?? fallback).trim().slice(0, maxLen);
}

const server = http.createServer(async (req, res) => {
  const fullUrl = new URL(req.url || '/', `http://${req.headers.host || 'localhost'}`);
  const urlPath = fullUrl.pathname;

  if (urlPath === '/health') {
    sendJson(res, 200, { ok: true });
    return;
  }

  // Lightweight Open Rooms API (code-free lobby)
  if (urlPath === '/api/rooms' && req.method === 'GET') {
    pruneRooms();
    const list = Array.from(OPEN_ROOMS.values())
      .sort((a, b) => b.updatedAt - a.updatedAt)
      .slice(0, 30);
    sendJson(res, 200, { rooms: list });
    return;
  }

  if (urlPath === '/api/rooms' && req.method === 'POST') {
    pruneRooms();
    const body = await readJsonBody(req);
    const id = 'r_' + Date.now().toString(36) + '_' + Math.random().toString(36).slice(2, 6);
    const stageIdx = Math.max(0, Math.min(13, Number(body.stage) || 0));
    const maxPlayers = Math.max(2, Math.min(10, Number(body.maxPlayers) || 8));
    const room = {
      id,
      title: cleanStr(body.title, 40, 'غرفة بستانا'),
      hostName: cleanStr(body.hostName, 24, 'لاعب'),
      stage: stageIdx,
      category: ['warehouse', 'legends', 'funny', 'arabic'].includes(body.category) ? body.category : 'warehouse',
      lives: [3, 5, 7].includes(Number(body.lives)) ? Number(body.lives) : 3,
      duration: [120, 180, 300].includes(Number(body.duration)) ? Number(body.duration) : 180,
      difficulty: ['easy', 'medium', 'hard'].includes(body.difficulty) ? body.difficulty : 'medium',
      players: Math.max(1, Math.min(maxPlayers, Number(body.players) || 1)),
      maxPlayers,
      status: body.status === 'playing' ? 'playing' : 'waiting',
      updatedAt: Date.now(),
    };
    OPEN_ROOMS.set(id, room);
    sendJson(res, 201, { room });
    return;
  }

  const roomActionMatch = urlPath.match(/^\/api\/rooms\/([a-zA-Z0-9_-]{3,40})(?:\/(heartbeat|join))?$/);
  if (roomActionMatch) {
    pruneRooms();
    const [, roomId, action] = roomActionMatch;
    const room = OPEN_ROOMS.get(roomId);
    if (req.method === 'DELETE') {
      OPEN_ROOMS.delete(roomId);
      sendJson(res, 200, { ok: true });
      return;
    }
    if (!room) {
      sendJson(res, 404, { error: 'room_not_found' });
      return;
    }
    if (req.method === 'GET' && !action) {
      sendJson(res, 200, { room });
      return;
    }
    if (req.method === 'POST' && (action === 'heartbeat' || action === 'join')) {
      const body = await readJsonBody(req);
      if (action === 'join') {
        room.players = Math.min(room.maxPlayers, room.players + 1);
      } else if (typeof body.players === 'number') {
        room.players = Math.max(1, Math.min(room.maxPlayers, Math.floor(body.players)));
      }
      if (body.status === 'playing' || body.status === 'waiting') {
        room.status = body.status;
      }
      room.updatedAt = Date.now();
      sendJson(res, 200, { room });
      return;
    }
  }

  if (urlPath === '/' || urlPath === '/index.html') {
    res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
    res.end(renderPreviewHtml());
    return;
  }

  if (urlPath === '/assets/images/logo.jpg') {
    const logoPath = path.join(ROOT_DIR, 'nexaflow', 'assets', 'images', 'logo.jpg');
    if (fs.existsSync(logoPath)) {
      res.writeHead(200, { 'Content-Type': 'image/jpeg' });
      fs.createReadStream(logoPath).pipe(res);
      return;
    }
  }

  const safeRel = path.normalize(urlPath).replace(/^(\.\.[/\\])+/, '');
  const webFile = path.join(ROOT_DIR, 'nexaflow', 'web', safeRel);
  if (fs.existsSync(webFile) && fs.statSync(webFile).isFile()) {
    const ext = path.extname(webFile).toLowerCase();
    res.writeHead(200, { 'Content-Type': MIME_TYPES[ext] || 'application/octet-stream' });
    fs.createReadStream(webFile).pipe(res);
    return;
  }

  res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' });
  res.end('Not Found');
});

server.listen(PORT, HOST, () => {
  console.log(`Preview server listening on http://${HOST}:${PORT}`);
});
