import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type, x-cron-secret",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
};

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...corsHeaders,
      "Content-Type": "application/json; charset=utf-8",
    },
  });
}

function getLocalDateParts(timeZone: string, date = new Date()) {
  const formatter = new Intl.DateTimeFormat("en-CA", {
    timeZone,
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
    hour12: false,
  });
  const parts = formatter.formatToParts(date);
  const map: Record<string, string> = {};
  for (const p of parts) {
    if (p.type !== "literal") map[p.type] = p.value;
  }
  const dateStr = `${map.year}-${map.month}-${map.day}`;
  const timeStr = `${map.hour}:${map.minute}`;
  return { dateStr, timeStr };
}

function formatQty(q: number): string {
  return Number.isInteger(q) ? String(q) : q.toFixed(2).replace(/\.?0+$/, "");
}

function truncateCell(value: string, maxLen: number): string {
  const clean = value.replace(/\s+/g, " ").trim();
  if (clean.length <= maxLen) return clean;
  return `${clean.slice(0, Math.max(1, maxLen - 1))}…`;
}

function formatMonospaceTable(
  headers: string[],
  rows: string[][],
  maxColWidth = 18
): string {
  const widths = headers.map((h, idx) => {
    let w = truncateCell(h, maxColWidth).length;
    for (const r of rows) {
      const len = truncateCell(r[idx] ?? "", maxColWidth).length;
      if (len > w) w = len;
    }
    return w;
  });

  const padRow = (cols: string[]) =>
    cols
      .map((c, idx) => truncateCell(c, maxColWidth).padEnd(widths[idx], " "))
      .join(" | ");

  const headerLine = padRow(headers);
  const sepLine = widths.map((w) => "-".repeat(w)).join("-+-");
  const bodyLines = rows.map(padRow);

  return ["```", headerLine, sepLine, ...bodyLines, "```"].join("\n");
}

interface LogRow {
  main_category: string;
  sub_category: string;
  movement_type: string;
  from_warehouse: string | null;
  to_warehouse: string | null;
  quantity: number;
  unit: string;
  created_by: string;
  items: { name?: string; sku_barcode?: string } | null;
  profiles: { full_name?: string; employee_code?: string } | null;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";

    if (!supabaseUrl || !serviceRoleKey) {
      return jsonResponse({ error: "إعدادات Supabase غير مكتملة." }, 500);
    }

    const body =
      req.method === "POST" ? await req.json().catch(() => ({})) : {};
    const mode = typeof body?.mode === "string" ? body.mode : "manual";
    const action = typeof body?.action === "string" ? body.action : "send_report";
    const cronSecret = Deno.env.get("WHATSAPP_CRON_SECRET") ?? "";
    const incomingCron = req.headers.get("x-cron-secret") ?? "";

    const adminClient = createClient(supabaseUrl, serviceRoleKey);

    let authorized = false;
    let isAdmin = false;
    if (mode === "cron" && cronSecret && incomingCron === cronSecret) {
      authorized = true;
    } else {
      const authHeader = req.headers.get("Authorization");
      if (authHeader) {
        const userClient = createClient(supabaseUrl, anonKey, {
          global: { headers: { Authorization: authHeader } },
        });
        const {
          data: { user },
        } = await userClient.auth.getUser();
        if (user) {
          const { data: prof } = await adminClient
            .from("profiles")
            .select("role, is_active")
            .eq("id", user.id)
            .single();
          if (prof?.is_active && prof.role === "admin") {
            authorized = true;
            isAdmin = true;
          }
        }
      }
    }

    if (!authorized) {
      return jsonResponse(
        { error: "غير مصرح بتشغيل بوابة الواتساب أو التقرير المجدول." },
        403
      );
    }

    const { data: settings, error: settingsErr } = await adminClient
      .from("whatsapp_report_settings")
      .select("*")
      .eq("id", "default")
      .single();

    if (settingsErr || !settings) {
      return jsonResponse(
        { error: "لم يتم العثور على إعدادات تقرير الواتساب." },
        404
      );
    }

    const effectiveGatewayUrl = String(
      body?.gatewayUrl ?? settings.gateway_url ?? ""
    )
      .trim()
      .replace(/\/+$/, "");
    const effectiveGatewayToken = String(
      body?.gatewayToken ?? settings.gateway_token ?? ""
    ).trim();

    const buildBridgeHeaders = (): Record<string, string> => {
      const h: Record<string, string> = { "Content-Type": "application/json" };
      if (effectiveGatewayToken) {
        h["Authorization"] = `Bearer ${effectiveGatewayToken}`;
        h["x-api-key"] = effectiveGatewayToken;
      }
      return h;
    };

    // أوامر ربط البوابة المباشرة للأدمن (QR / رمز تأكيد / جلب الجروبات / قطع الربط)
    if (action !== "send_report") {
      if (!isAdmin) {
        return jsonResponse(
          { error: "إدارة ربط الواتساب متاحة لمدير النظام فقط." },
          403
        );
      }
      if (!effectiveGatewayUrl) {
        return jsonResponse(
          { error: "يرجى إدخال رابط بوابة الواتساب (Gateway URL) أولاً." },
          400
        );
      }

      if (action === "bridge_status") {
        const r = await fetch(`${effectiveGatewayUrl}/status`, {
          headers: buildBridgeHeaders(),
        });
        const data = await r.json().catch(() => ({}));
        return jsonResponse(data, r.status);
      }

      if (action === "request_pairing_code") {
        const phoneNumber = String(body?.phoneNumber ?? "").trim();
        const r = await fetch(`${effectiveGatewayUrl}/pairing-code`, {
          method: "POST",
          headers: buildBridgeHeaders(),
          body: JSON.stringify({ phoneNumber }),
        });
        const data = await r.json().catch(() => ({}));
        return jsonResponse(data, r.status);
      }

      if (action === "bridge_groups") {
        const r = await fetch(`${effectiveGatewayUrl}/groups`, {
          headers: buildBridgeHeaders(),
        });
        const data = await r.json().catch(() => ({}));
        return jsonResponse(data, r.status);
      }

      if (action === "bridge_disconnect") {
        const r = await fetch(`${effectiveGatewayUrl}/disconnect`, {
          method: "POST",
          headers: buildBridgeHeaders(),
          body: JSON.stringify({}),
        });
        const data = await r.json().catch(() => ({}));
        return jsonResponse(data, r.status);
      }

      return jsonResponse({ error: `إجراء غير معروف: ${action}` }, 400);
    }

    const tz = settings.timezone || "Africa/Cairo";
    const nowLocal = getLocalDateParts(tz);

    if (mode === "cron") {
      if (!settings.enabled) {
        return jsonResponse({ skipped: true, reason: "الجدولة غير مفعلة" });
      }
      if (settings.send_time !== nowLocal.timeStr) {
        return jsonResponse({
          skipped: true,
          reason: `الوقت الحالي ${nowLocal.timeStr} لا يطابق وقت الإرسال ${settings.send_time}`,
        });
      }
      if (settings.last_sent_at) {
        const lastSentLocal = getLocalDateParts(
          tz,
          new Date(settings.last_sent_at)
        );
        if (lastSentLocal.dateStr === nowLocal.dateStr) {
          return jsonResponse({
            skipped: true,
            reason: "تم إرسال تقرير اليوم مسبقاً",
          });
        }
      }
    }

    const targetDate =
      typeof body?.date === "string" && /^\d{4}-\d{2}-\d{2}$/.test(body.date)
        ? body.date
        : nowLocal.dateStr;

    const startUtc = new Date(`${targetDate}T00:00:00+02:00`).toISOString();
    const endUtc = new Date(`${targetDate}T23:59:59+02:00`).toISOString();

    const { data: logsData, error: logsErr } = await adminClient
      .from("warehouse_logs")
      .select(
        "main_category, sub_category, movement_type, from_warehouse, to_warehouse, quantity, unit, created_by, items(name, sku_barcode), profiles(full_name, employee_code)"
      )
      .gte("created_at", startUtc)
      .lte("created_at", endUtc)
      .order("created_at", { ascending: false });

    if (logsErr) throw logsErr;
    const logs = (logsData ?? []) as unknown as LogRow[];

    const lines: string[] = [];
    lines.push(`📊 *التقرير اليومي المجمع للمخازن*`);
    lines.push(`📅 التاريخ: *${targetDate}*`);
    lines.push(`📦 إجمالي الحركات: *${logs.length}*`);
    lines.push("━━━━━━━━━━━━━━━━━━");

    const departments = ["بستانا", "الشحن", "الغير"];
    for (const dept of departments) {
      const deptLogs = logs.filter((l) => l.main_category === dept);
      lines.push(`\n🔹 *قسم ${dept}* (${deptLogs.length} حركة)`);
      if (deptLogs.length === 0) {
        lines.push("• لا توجد حركات مسجلة في هذا القسم.");
        continue;
      }

      const grouped = new Map<
        string,
        { sub: string; mov: string; item: string; unit: string; qty: number; count: number }
      >();
      for (const l of deptLogs) {
        const baseName = l.items?.name ?? "صنف";
        const route =
          l.from_warehouse && l.to_warehouse
            ? ` (من ${l.from_warehouse} إلى ${l.to_warehouse})`
            : "";
        const itemName = `${baseName}${route}`;
        const key = `${l.sub_category}|${l.movement_type}|${itemName}|${l.unit}`;
        const existing = grouped.get(key);
        if (existing) {
          existing.qty += Number(l.quantity);
          existing.count += 1;
        } else {
          grouped.set(key, {
            sub: l.sub_category,
            mov: l.movement_type,
            item: itemName,
            unit: l.unit,
            qty: Number(l.quantity),
            count: 1,
          });
        }
      }

      const tableRows = Array.from(grouped.values()).map((entry) => [
        entry.sub,
        entry.mov,
        entry.item,
        `${formatQty(entry.qty)} ${entry.unit}`,
        String(entry.count),
      ]);

      lines.push(
        formatMonospaceTable(
          ["الفرعي", "الحركة", "الصنف", "الكمية", "العدد"],
          tableRows,
          16
        )
      );
    }

    if (settings.include_work_orders) {
      const { data: openOrders } = await adminClient
        .from("work_orders_summary")
        .select("order_number, client_name, item_name, progress_percentage, status")
        .in("status", ["pending", "in_progress", "ready_for_export"])
        .limit(10);

      if (openOrders && openOrders.length > 0) {
        lines.push("\n━━━━━━━━━━━━━━━━━━");
        lines.push(`🚚 *أوامر الشغل النشطة (${openOrders.length})*`);
        const woRows = openOrders.map((o) => [
          `#${o.order_number}`,
          String(o.client_name ?? ""),
          String(o.item_name ?? ""),
          `${Math.round(Number(o.progress_percentage ?? 0))}%`,
        ]);
        lines.push(
          formatMonospaceTable(["الأمر", "العميل", "الصنف", "الإنجاز"], woRows, 14)
        );
      }
    }

    if (settings.include_engagement_summary) {
      const { data: events } = await adminClient
        .from("user_activity_events")
        .select("user_id, event_type")
        .gte("created_at", startUtc)
        .lte("created_at", endUtc);

      const userStats = new Map<
        string,
        { name: string; logs: number; visits: number }
      >();

      for (const l of logs) {
        const name = l.profiles?.full_name ?? "موظف";
        const cur = userStats.get(l.created_by) ?? { name, logs: 0, visits: 0 };
        cur.logs += 1;
        userStats.set(l.created_by, cur);
      }

      const missingUserIds = Array.from(
        new Set(
          (events ?? [])
            .map((e) => e.user_id)
            .filter((uid) => !userStats.has(uid))
        )
      );
      const profileNameMap = new Map<string, string>();
      if (missingUserIds.length > 0) {
        const { data: extraProfiles } = await adminClient
          .from("profiles")
          .select("id, full_name")
          .in("id", missingUserIds);
        for (const ep of extraProfiles ?? []) {
          profileNameMap.set(ep.id, ep.full_name);
        }
      }

      for (const ev of events ?? []) {
        if (ev.event_type === "login" || ev.event_type === "app_open") {
          const cur = userStats.get(ev.user_id) ?? {
            name: profileNameMap.get(ev.user_id) ?? "موظف",
            logs: 0,
            visits: 0,
          };
          cur.visits += 1;
          userStats.set(ev.user_id, cur);
        }
      }

      const sortedUsers = Array.from(userStats.values()).sort(
        (a, b) => b.logs - a.logs || b.visits - a.visits
      );

      lines.push("\n━━━━━━━━━━━━━━━━━━");
      lines.push(`👥 *ملخص تفاعل الفريق اليوم (${sortedUsers.length})*`);
      if (sortedUsers.length > 0) {
        const engRows = sortedUsers
          .slice(0, 10)
          .map((u) => [u.name, String(u.logs), String(u.visits)]);
        lines.push(
          formatMonospaceTable(["الموظف", "التسجيلات", "الزيارات"], engRows, 16)
        );
      }
    }

    const messageText = lines.join("\n");

    if (body?.previewOnly === true) {
      return jsonResponse({ sent: false, messageText });
    }

    const groupJid = String(settings.group_jid ?? "").trim();

    if (!effectiveGatewayUrl || !groupJid) {
      return jsonResponse(
        {
          error:
            "يرجى إدخال رابط بوابة الواتساب (Gateway URL) واختيار الجروب (Group JID) في إعدادات الاستديو أولاً.",
          messageText,
        },
        400
      );
    }

    const gwResp = await fetch(`${effectiveGatewayUrl}/send-group-message`, {
      method: "POST",
      headers: buildBridgeHeaders(),
      body: JSON.stringify({
        groupJid,
        groupName: settings.group_name,
        message: messageText,
      }),
    });

    if (!gwResp.ok) {
      const errText = await gwResp.text();
      await adminClient
        .from("whatsapp_report_settings")
        .update({ last_status: `فشل الإرسال: ${errText}` })
        .eq("id", "default");
      return jsonResponse(
        { error: `فشل الإرسال عبر بوابة الواتساب: ${errText}` },
        502
      );
    }

    await adminClient
      .from("whatsapp_report_settings")
      .update({
        last_sent_at: new Date().toISOString(),
        last_status: `تم الإرسال بنجاح (${nowLocal.dateStr} ${nowLocal.timeStr})`,
      })
      .eq("id", "default");

    return jsonResponse({ sent: true, messageText });
  } catch (err) {
    const message = err instanceof Error ? err.message : String(err);
    return jsonResponse({ error: message }, 500);
  }
});
