// GoalAdvent backend - free Cloudflare Worker.
// Free tier: Cloudflare Workers + D1 (SQLite). No paid server, no card needed.
//
// SETUP (one time):
// 1. Cloudflare dashboard -> Workers & Pages -> D1 -> Create database (e.g. goalmas).
// 2. Run this schema in the D1 console:
//
//    CREATE TABLE IF NOT EXISTS players (
//      account_id TEXT PRIMARY KEY,
//      name TEXT NOT NULL,
//      points INTEGER NOT NULL DEFAULT 0,
//      bounties INTEGER NOT NULL DEFAULT 0,
//      badges TEXT NOT NULL DEFAULT '[]',
//      bests TEXT NOT NULL DEFAULT '{}'
//    );
//    CREATE TABLE IF NOT EXISTS bounties (
//      day INTEGER PRIMARY KEY,
//      cp INTEGER NOT NULL,
//      ms INTEGER NOT NULL DEFAULT 0,
//      holder TEXT NOT NULL
//    );
//    CREATE TABLE IF NOT EXISTS events (
//      id INTEGER PRIMARY KEY AUTOINCREMENT,
//      msg TEXT NOT NULL,
//      created_at INTEGER NOT NULL
//    );
//
// 3. Create a Worker, paste this file, add binding: D1 database -> variable name DB.
// 4. Optionally add a secret DISCORD_WEBHOOK_URL for live announcements.
// 5. Set the Worker URL in the plugin setting "Worker URL".

// Rest days: Tuesdays without a Goal Hunt (Pursuit on ManiaPlanet).
// This is the 2026 schedule and the static fallback; the live schedule is
// resolved per request by resolveOffDays() so later years need no code change.
// Must match the client's built-in default g_offDays in Calendar.as.
const TUESDAY_OFF_DAYS = [1, 8, 15, 22];

// Season year of a date: January still belongs to the previous December.
// Mirrors EventYear() in src/Calendar.as.
function seasonYear(now) {
  const month = now.getUTCMonth() + 1;
  return month < 2 ? now.getUTCFullYear() - 1 : now.getUTCFullYear();
}

// Tuesdays that fall inside 1-25 December of the given year. For 2026 this is
// exactly [1, 8, 15, 22]; 2027 gives [7, 14, 21] and 2028 gives [5, 12, 19].
function decemberTuesdays(year) {
  const dec1Weekday = new Date(Date.UTC(year, 11, 1)).getUTCDay(); // 0 = Sunday
  const firstTuesday = 1 + ((2 - dec1Weekday + 7) % 7);            // Tuesday = 2
  const days = [];
  for (let d = firstTuesday; d <= DAY_COUNT; d += 7) days.push(d);
  return days;
}

// Resolve the rest-day schedule for one season year. The OFF_DAYS env var
// ("7,14,21") pins a custom list; otherwise the real December Tuesdays of the
// given year are used. An invalid OFF_DAYS list falls back to the calendar.
function resolveOffDays(env, year) {
  const raw = env && env.OFF_DAYS ? String(env.OFF_DAYS) : "";
  if (raw.trim()) {
    const parsed = raw
      .split(",")
      .map((s) => parseInt(s.trim(), 10))
      .filter((n) => Number.isInteger(n) && n >= 1 && n <= DAY_COUNT && n !== DAY_COUNT);
    if (parsed.length) return Array.from(new Set(parsed));
  }
  return decemberTuesdays(year);
}

// Community badges by account id (MP4 player Login). Optional.
const COMMUNITY_BADGES = {
  // "player-login": ["PURSUIT", "MP-GALAXY", "DUMMY-CH"]
};

const DAY_COUNT = 25;
const BEST_OF_DAYS = 15;   // must match BEST_OF_DAYS in src/Config.as
const GOAL_CP = 10;
const OWNER_ACCOUNT_ID = "tomek_k.";   // only this account may be admin-reset
const BASE_POINTS = 100;
const FINALE_POINTS = 300;
const BASE_BOUNTY_POINTS = 150;
const BASE_BOUNTY_CP = 15;
const SILVER_CP = 15;   // day-colour lock threshold (silver tier CP); cosmetic, not used by scoring
const STARTER_BADGE = "GOALMAS-2026";
const MAX_EVENTS = 15;
const ELF_VETERAN_DAYS = 10;   // must match ELF_VETERAN_DAYS in src/Config.as
const MAX_CP = 500;   // reject forged/huge values without imposing a real limit
// Event days roll at 02:00 UTC, not at midnight. A run at 01:59 UTC belongs to
// the previous bucket; 02:00 UTC starts a fresh one. Must match
// DAY_ROLLOVER_HOUR_UTC in src/Config.as.
const DAY_ROLLOVER_HOUR_UTC = 2;
// Cheap anti-spam gate: one accepted submit per account per second. The check
// is an atomic conditional upsert on meta, so racing requests cannot both pass.
const SUBMIT_COOLDOWN_MS = 1000;
const MAX_NAME_LEN = 60;   // display only - identity always comes from accountId
const MIN_MS_PER_CP = 1000; // realism floor: at most one CP per second of run time
const BOT_HOLDER_ID = "grinchbot";   // pseudo-account for the starting record
// The first season lives in the original un-suffixed tables, so all 2026 data
// and older clients keep working untouched. Later seasons (2027, ...) get
// fresh <table>_s<year> tables: a finished season is archived and a new one
// starts with an empty leaderboard, bounties and bucket counters.
const LEGACY_SEASON = "2026";

// Season comes from the client (its Event year setting). Anything missing or
// malformed resolves to the legacy 2026 season, so old plugin versions and
// hand-written requests keep reading the original leaderboard.
// Seasons are bounded to the supported range: the first season is 2026. The
// year math itself stays valid forever; this fixed window only caps how many
// per-season table sets an unauthenticated /state?season=... can force into
// existence (table names cannot be bound parameters). Extend the upper bound
// when a new season is actually planned.
const MIN_SEASON_YEAR = 2026;
const MAX_SEASON_YEAR = 2035;
function resolveSeason(value) {
  const s = String(value == null ? "" : value).trim();
  if (!/^20\d{2}$/.test(s)) return LEGACY_SEASON;
  const y = Number(s);
  if (y < MIN_SEASON_YEAR || y > MAX_SEASON_YEAR) return LEGACY_SEASON;
  return s;
}

// Physical table names for one season. Season is validated digits, so the
// suffix is injection-safe even though table names cannot be bound parameters.
function seasonTables(season) {
  if (season === LEGACY_SEASON) {
    return {
      players: "players",
      bounties: "bounties",
      bountyBonus: "bounty_bonus",
      dayCp: "day_cp",
      dayColours: "day_colours",
      events: "events"
    };
  }
  const suffix = "_s" + season;
  return {
    players: "players" + suffix,
    bounties: "bounties" + suffix,
    bountyBonus: "bounty_bonus" + suffix,
    dayCp: "day_cp" + suffix,
    dayColours: "day_colours" + suffix,
    events: "events" + suffix
  };
}

// Reset epoch is global meta, but one counter per season so resetting 2027
// never makes 2026 clients wipe their archived progress. The legacy key keeps
// its original name for the 2026 season.
function resetEpochKey(season) {
  return season === LEGACY_SEASON ? "reset_epoch" : "reset_epoch:" + season;
}

const seasonSchemaReady = new Set();
async function ensureSeasonSchema(env, t) {
  // The legacy tables are created/migrated by ensureSchema().
  if (t.players === "players" || seasonSchemaReady.has(t.players)) return;
  await env.DB.prepare(
    "CREATE TABLE IF NOT EXISTS " + t.players + " (" +
    "account_id TEXT PRIMARY KEY, name TEXT NOT NULL, " +
    "points INTEGER NOT NULL DEFAULT 0, bounties INTEGER NOT NULL DEFAULT 0, " +
    "badges TEXT NOT NULL DEFAULT '[]', bests TEXT NOT NULL DEFAULT '{}')"
  ).run();
  await env.DB.prepare(
    "CREATE TABLE IF NOT EXISTS " + t.bounties + " (" +
    "day INTEGER PRIMARY KEY, cp INTEGER NOT NULL DEFAULT 0, " +
    "ms INTEGER NOT NULL DEFAULT 0, holder TEXT NOT NULL, " +
    "holder_id TEXT NOT NULL DEFAULT '')"
  ).run();
  await env.DB.prepare(
    "CREATE TABLE IF NOT EXISTS " + t.bountyBonus + " (" +
    "day INTEGER NOT NULL, account_id TEXT NOT NULL, " +
    "created_at INTEGER NOT NULL, PRIMARY KEY (day, account_id))"
  ).run();
  await env.DB.prepare(
    "CREATE TABLE IF NOT EXISTS " + t.dayCp + " (" +
    "bucket_date TEXT NOT NULL, account_id TEXT NOT NULL, day INTEGER NOT NULL, " +
    "cp INTEGER NOT NULL DEFAULT 0, updated_at INTEGER NOT NULL, " +
    "PRIMARY KEY (bucket_date, account_id, day))"
  ).run();
  await env.DB.prepare(
    "CREATE TABLE IF NOT EXISTS " + t.dayColours + " (" +
    "day INTEGER PRIMARY KEY, colour_index INTEGER NOT NULL, " +
    "holder_id TEXT NOT NULL, set_at INTEGER NOT NULL)"
  ).run();
  // Per-season live feed: a new season starts with an empty feed while the
  // legacy events table keeps the finished 2026 history.
  await env.DB.prepare(
    "CREATE TABLE IF NOT EXISTS " + t.events + " (" +
    "id INTEGER PRIMARY KEY AUTOINCREMENT, msg TEXT NOT NULL, " +
    "created_at INTEGER NOT NULL)"
  ).run();
  seasonSchemaReady.add(t.players);
}

// Older D1 databases had only (day, ms, holder). Add cp idempotently at runtime.
// Cache per isolate so /admin and /state do not re-run DDL on every request.
let schemaReady = null;
async function ensureSchema(env) {
  if (!schemaReady) {
    schemaReady = (async () => {
      await env.DB.prepare(
        "CREATE TABLE IF NOT EXISTS bounties (day INTEGER PRIMARY KEY, " +
        "cp INTEGER NOT NULL DEFAULT 0, ms INTEGER NOT NULL DEFAULT 0, " +
        "holder TEXT NOT NULL, holder_id TEXT NOT NULL DEFAULT '')"
      ).run();
      const info = await env.DB.prepare("PRAGMA table_info(bounties)").all();
      if (!(info.results || []).some(col => col.name === "cp")) {
        await env.DB.prepare("ALTER TABLE bounties ADD COLUMN cp INTEGER NOT NULL DEFAULT 0").run();
      }
      // The display name is mutable, so the record owner is stored as the
      // stable account id. Older rows keep an empty id until their next submit.
      if (!(info.results || []).some(col => col.name === "holder_id")) {
        await env.DB.prepare(
          "ALTER TABLE bounties ADD COLUMN holder_id TEXT NOT NULL DEFAULT ''"
        ).run();
      }
      await env.DB.prepare(
        "CREATE TABLE IF NOT EXISTS map_days (uid TEXT PRIMARY KEY, day INTEGER NOT NULL, " +
        "first_seen INTEGER NOT NULL)"
      ).run();
      // One bounty bonus per player per day. The primary key makes the grant
      // race-free: exactly one of two simultaneous submissions can insert.
      await env.DB.prepare(
        "CREATE TABLE IF NOT EXISTS bounty_bonus (day INTEGER NOT NULL, " +
        "account_id TEXT NOT NULL, created_at INTEGER NOT NULL, " +
        "PRIMARY KEY (day, account_id))"
      ).run();
      // Monotonic reset counter. A new value tells every client to drop its
      // local save after an admin reset without touching other players.
      await env.DB.prepare(
        "CREATE TABLE IF NOT EXISTS day_cp (bucket_date TEXT NOT NULL, " +
        "account_id TEXT NOT NULL, day INTEGER NOT NULL, " +
        "cp INTEGER NOT NULL DEFAULT 0, updated_at INTEGER NOT NULL, " +
        "PRIMARY KEY (bucket_date, account_id, day))"
      ).run();
      // The first player to reach the 15 CP milestone on a day locks its
      // colour for the rest of the event. Only the server may decide it.
      await env.DB.prepare(
        "CREATE TABLE IF NOT EXISTS day_colours (day INTEGER PRIMARY KEY, " +
        "colour_index INTEGER NOT NULL, holder_id TEXT NOT NULL, " +
        "set_at INTEGER NOT NULL)"
      ).run();
      await env.DB.prepare(
        "CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)"
      ).run();
    })();
  }
  return schemaReady;
}

function normalizeBest(value) {
  if (!value) return { cp: 0, ms: 0, pts: 0, b: 0 };
  if (typeof value === "number") return { cp: 0, ms: value, pts: 0, b: 0 }; // legacy
  return {
    cp: Number(value.cp) || 0,
    ms: Number(value.ms) || 0,
    pts: Number(value.pts) || 0,
    b: value.b ? 1 : 0
  };
}

// Only the best 15 of days 1-24 count; the finale always counts. Keeps the
// server leaderboard identical to the plugin's local "BEST 15" number.
function scoreFromBests(bests) {
  const vals = [];
  for (let d = 1; d <= 24; d++) {
    const b = bests[d];
    if (b && (b.cp || 0) >= GOAL_CP && (b.pts || 0) > 0) vals.push(b.pts);
  }
  vals.sort((a, b) => b - a);
  let total = vals.slice(0, BEST_OF_DAYS).reduce((a, b) => a + b, 0);
  const finale = bests[DAY_COUNT];
  if (finale && (finale.cp || 0) >= GOAL_CP) total += (finale.pts || FINALE_POINTS);
  return total;
}

function normalizeBests(raw) {
  const out = {};
  const src = raw && typeof raw === "object" ? raw : {};
  for (const key of Object.keys(src)) {
    const b = normalizeBest(src[key]);
    // Legacy rows had no per-day pts; reconstruct the base so a returning
    // player does not lose completed days when the best-15 rule takes over.
    if (!b.pts && b.cp >= GOAL_CP) {
      b.pts = (Number(key) === DAY_COUNT ? FINALE_POINTS : BASE_POINTS);
    }
    out[key] = b;
  }
  return out;
}

function safeParse(text, fallback) {
  if (!text) return fallback;
  try {
    return JSON.parse(text);
  } catch (e) {
    return fallback;
  }
}

function badgesFor(id, stored, season) {
  const owned = Array.isArray(stored) ? stored : [];
  const extra = COMMUNITY_BADGES[id] || [];
  // The starter badge carries the season year. The legacy 2026 season keeps
  // the exact historical GOALMAS-2026 code (STARTER_BADGE).
  const starter = season && season !== LEGACY_SEASON ? "GOALMAS-" + season : STARTER_BADGE;
  return Array.from(new Set([starter, ...owned, ...extra]));
}

// Game nicknames are player-controlled and reach Discord: neutralize mention
// injection (@everyone/@here) and cap length before they leave the worker.
function discordSafe(text) {
  return String(text == null ? "" : text)
    .replace(/@(everyone|here)/gi, "@\\u200b$1")
    .slice(0, 200);
}

async function pushEvent(env, eventsTable, msg, extra) {
  await env.DB.prepare("INSERT INTO " + eventsTable + " (msg, created_at) VALUES (?, ?)")
    .bind(msg, Date.now())
    .run();
  await env.DB.prepare(
    "DELETE FROM " + eventsTable + " WHERE id NOT IN " +
    "(SELECT id FROM " + eventsTable + " ORDER BY id DESC LIMIT ?)"
  )
    .bind(MAX_EVENTS)
    .run();

  const hook = env.DISCORD_WEBHOOK_URL;
  if (!hook) return;
  try {
    // A Discord embed reads better than a wall of bold text and lets the
    // bounty takeovers stand out in #goalmas-leaderboard.
    const embed = extra
      ? {
          title: extra.bounty
            ? "\uD83C\uDFAF Bounty taken - day " + extra.day
            : "\uD83C\uDF81 Day " + extra.day + " completed",
          description: discordSafe(msg),
          color: extra.bounty ? 0xd9a441 : 0x4fa3d1,
          fields: [
            { name: "Player", value: discordSafe(extra.name || "Player"), inline: true },
            { name: "Checkpoints", value: String(extra.cp || 0), inline: true },
            { name: "Points", value: "+" + String(extra.gained || 0), inline: true }
          ],
          footer: { text: "GoalAdvent" },
          timestamp: new Date().toISOString()
        }
      : null;
    await fetch(hook, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(embed
        ? { embeds: [embed] }
        : { content: "\uD83C\uDF84 **" + discordSafe(msg) + "**" })
    });
  } catch (e) {
    // Discord is optional - never fail a result because of it.
  }
}

// Shift UTC back by the rollover hour: the shifted calendar day is the event
// bucket. Returns both the bucket day (0 outside the event) and its date key,
// which is the primary key for the per-day checkpoint counter in D1.
function eventBucket(now) {
  const shifted = new Date(now.getTime() - DAY_ROLLOVER_HOUR_UTC * 3600 * 1000);
  const month = shifted.getUTCMonth() + 1;
  const date = shifted.getUTCDate();
  const inEvent = month === 12 && date >= 1 && date <= DAY_COUNT;
  return {
    month,
    date,
    day: inEvent ? date : 0,
    key: shifted.toISOString().slice(0, 10)
  };
}

function isPremiere(day, now) {
  return eventBucket(now).day === day;
}

// The event calendar is decided by the server clock, never by a client clock.
// The strict 1-25 December window is applied to the *bucket*, so 01:59 UTC on
// 26 December still belongs to day 25 and closes only at 02:00 UTC. A day from
// the future is refused, and nothing is accepted after the final bucket.
// The old January catch-up window was removed on purpose. A server-side
// QA_ALLOW_OFFSEASON secret (value "1") is the only off-season escape hatch;
// it is never exposed to clients and must not be set for the live event.
function dayAllowedByServer(day, now, env) {
  if (env && env.QA_ALLOW_OFFSEASON === "1") return true;
  const bucketDay = eventBucket(now).day;
  if (bucketDay === 0) return false;
  return day <= bucketDay;
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    await ensureSchema(env);

    if (request.method === "GET" && url.pathname === "/") {
      return Response.json({ ok: true, service: "goalmas", goalCp: GOAL_CP, days: DAY_COUNT });
    }

    // Admin-only reset of the owner's test data. Needs the secret token AND a
    // fixed owner account, so no player can wipe anyone else's progress.
    if (request.method === "POST" && url.pathname === "/admin/reset") {
      if (!env.ADMIN_TOKEN || url.searchParams.get("token") !== env.ADMIN_TOKEN) {
        return new Response("Not found", { status: 404 });
      }
      let body;
      try {
        body = await request.json();
      } catch (e) {
        return new Response("Bad JSON", { status: 400 });
      }
      const accountId = String(body.accountId || "");
      if (accountId !== OWNER_ACCOUNT_ID || body.confirm !== "RESET") {
        return Response.json({ ok: false, error: "not-allowed" }, { status: 403 });
      }
      const season = resolveSeason(body.season);
      const t = seasonTables(season);
      await ensureSeasonSchema(env, t);
      const player = await env.DB.prepare(
        "SELECT name FROM " + t.players + " WHERE account_id = ?"
      )
        .bind(accountId)
        .first();
      // Unix seconds on purpose: the plugin stores this in an AngelScript int.
      const epoch = String(Math.floor(Date.now() / 1000));
      const batch = [
        env.DB.prepare("DELETE FROM " + t.players + " WHERE account_id = ?").bind(accountId),
        env.DB.prepare("DELETE FROM " + t.bountyBonus + " WHERE account_id = ?").bind(accountId),
        env.DB.prepare("DELETE FROM " + t.dayCp + " WHERE account_id = ?").bind(accountId),
        env.DB.prepare("DELETE FROM " + t.dayColours + " WHERE holder_id = ?").bind(accountId),
        env.DB.prepare(
          "INSERT INTO meta (key, value) VALUES (?, ?) " +
          "ON CONFLICT(key) DO UPDATE SET value = excluded.value"
        ).bind(resetEpochKey(season), epoch)
      ];
      if (player && player.name) {
        batch.push(
          env.DB.prepare(
            "UPDATE " + t.bounties + " SET cp = ?, ms = 0, holder = ?, holder_id = ? " +
            "WHERE holder_id = ? OR (holder_id = '' AND holder = ?)"
          )
            .bind(BASE_BOUNTY_CP, "MoonBot", BOT_HOLDER_ID, accountId, player.name)
        );
        batch.push(
          env.DB.prepare("DELETE FROM " + t.events + " WHERE msg LIKE ?")
            .bind("%" + player.name + "%")
        );
      }
      // Clear the submit cooldown so QA can submit again immediately.
      batch.push(
        env.DB.prepare("DELETE FROM meta WHERE key = ?").bind("submit:" + accountId)
      );
      await env.DB.batch(batch);
      return Response.json({ ok: true, accountId, resetEpoch: Number(epoch) });
    }

    // Small read-only admin page. Requires the ADMIN_TOKEN secret as ?token=...
    // Without the secret the route does not exist, so the data stays private.
    if (request.method === "GET" && url.pathname === "/admin") {
      if (!env.ADMIN_TOKEN || url.searchParams.get("token") !== env.ADMIN_TOKEN) {
        return new Response("Not found", { status: 404 });
      }
      const adminSeason = resolveSeason(url.searchParams.get("season"));
      const at = seasonTables(adminSeason);
      await ensureSeasonSchema(env, at);
      const [players, bounties, events, maps] = await Promise.all([
        env.DB.prepare("SELECT account_id, name, points, bounties, badges, bests FROM " + at.players + " ORDER BY points DESC LIMIT 50").all(),
        env.DB.prepare("SELECT day, cp, ms, holder, holder_id FROM " + at.bounties + " ORDER BY day").all(),
        env.DB.prepare("SELECT msg, created_at FROM " + at.events + " ORDER BY id DESC LIMIT " + MAX_EVENTS).all(),
        env.DB.prepare("SELECT uid, day, first_seen FROM map_days ORDER BY day").all()
      ]);
      const seasonLink = (s) =>
        `<a href="/admin?token=${encodeURIComponent(env.ADMIN_TOKEN)}&season=${s}">${s}</a>`;
      const seasonSwitch = "Season: <strong>" + adminSeason + "</strong> &middot; " +
        seasonLink("2026") + " | " + seasonLink("2027") + " | " + seasonLink("2028");
      const esc = (v) => String(v == null ? "" : v).replace(/[&<>\"]/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
      const rows = (items, cols) => (items.results || []).map(r =>
        "<tr>" + cols.map(c => "<td>" + esc(r[c]) + "</td>").join("") + "</tr>").join("");
      const html = `<!doctype html><html><head><meta charset="utf-8"><title>GoalAdvent D1</title>
<style>body{background:#141519;color:#e8e9ee;font:13px monospace;margin:24px}
h1{color:#ffd166;font-size:20px}h2{color:#9fb4d0;font-size:14px;margin-top:28px}
table{border-collapse:collapse;width:100%}td,th{border:1px solid #333642;padding:4px 7px;text-align:left}
th{background:#242733}tr:nth-child(even){background:#1b1d24}a{color:#9ecbff}</style></head><body>
<h1>GoalAdvent D1 | live data</h1>
<p>${seasonSwitch}</p>
<p><a href="/admin?token=${encodeURIComponent(env.ADMIN_TOKEN)}&season=${adminSeason}">Refresh</a> &middot;
<a href="https://dash.cloudflare.com/2975602b6ae7dc883884858d1b5ce4bf/database/d1">Cloudflare D1 dashboard</a></p>
<p>Discord webhook: <strong>${env.DISCORD_WEBHOOK_URL ? "configured" : "not set"}</strong></p>
<p><button id="resetOwner">Reset owner test data (${adminSeason})</button> <span id="resetMsg"></span></p>
<script>
const ADMIN_SEASON = ${JSON.stringify(adminSeason)};
document.getElementById("resetOwner").onclick = async () => {
  if (!confirm("Reset all owner test data for season " + ADMIN_SEASON + "?")) return;
  const r = await fetch("/admin/reset?token=" + ${JSON.stringify(env.ADMIN_TOKEN)}, {
    method: "POST", headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ accountId: ${JSON.stringify(OWNER_ACCOUNT_ID)}, confirm: "RESET", season: ADMIN_SEASON })
  });
  const j = await r.json().catch(() => ({}));
  document.getElementById("resetMsg").textContent = r.ok
    ? "Reset done. Clients will clear their local save on next sync."
    : "Reset failed: " + JSON.stringify(j);
};
</script>
<h2>Players (${(players.results || []).length} of ${(players.results || []).length})</h2>
<table><tr><th>account</th><th>name</th><th>pts</th><th>bounties</th><th>badges</th><th>bests</th></tr>
${rows(players, ["account_id", "name", "points", "bounties", "badges", "bests"])}</table>
<h2>Bounties</h2><table><tr><th>day</th><th>cp</th><th>ms</th><th>holder</th><th>holder id</th></tr>
${rows(bounties, ["day", "cp", "ms", "holder", "holder_id"])}</table>
<h2>Map UID -&gt; day (learned)</h2><table><tr><th>uid</th><th>day</th><th>first seen</th></tr>
${rows(maps, ["uid", "day", "first_seen"])}</table>
<h2>Recent events</h2><table><tr><th>time</th><th>message</th></tr>
${rows(events, ["created_at", "msg"])}</table></body></html>`;
      return new Response(html, {
        headers: { "Content-Type": "text/html; charset=utf-8", "Cache-Control": "no-store" }
      });
    }

    if (request.method === "GET" && url.pathname === "/state") {
      const accountId = url.searchParams.get("accountId") || "";
      const season = resolveSeason(url.searchParams.get("season"));
      const t = seasonTables(season);
      await ensureSeasonSchema(env, t);
      const me = await env.DB.prepare("SELECT * FROM " + t.players + " WHERE account_id = ?")
        .bind(accountId)
        .first();

      const bountyRows = await env.DB.prepare("SELECT * FROM " + t.bounties).all();
      const bounties = {};
      for (const row of bountyRows.results || []) bounties[row.day] = row;

      const bests = me ? normalizeBests(safeParse(me.bests, {})) : {};
      const stateNow = new Date();
      // Calendar metadata follows the requested season; the bucket clock below
      // stays the real server clock and is the only unlock authority.
      const eventYear = Number(season) || seasonYear(stateNow);
      const offDays = resolveOffDays(env, eventYear);
      const days = [];
      for (let d = 1; d <= DAY_COUNT; d++) {
        const bounty = bounties[d] || {
          cp: BASE_BOUNTY_CP, ms: 0, holder: "MoonBot", holder_id: BOT_HOLDER_ID
        };
        const best = bests[d] || { cp: 0, ms: 0 };
        days.push({
          day: d,
          isOffDay: offDays.includes(d) && d !== DAY_COUNT,
          goalCp: GOAL_CP,
          bountyCp: bounty.cp || BASE_BOUNTY_CP,
          bountyMs: bounty.ms || 0,
          bountyHolder: bounty.holder || "MoonBot",
          // Canonical, mutable-name-proof owner. The display name above is kept
          // for older clients; the identity is this account id (or "" for a
          // legacy row that never stored one).
          bountyHolderAccountId: bounty.holder_id ||
            (bounty.holder === "MoonBot" ? BOT_HOLDER_ID : ""),
          completed: (best.cp || 0) >= GOAL_CP,
          myBestCp: best.cp || 0,
          myBestMs: best.ms || 0
        });
      }

      const top = await env.DB.prepare(
        "SELECT account_id, name, points, bounties, badges FROM " + t.players +
        " ORDER BY points DESC LIMIT 50"
      ).all();
      const leaderboard = (top.results || []).map((p) => ({
        accountId: p.account_id,
        name: p.name,
        points: p.points,
        bounties: p.bounties,
        badges: badgesFor(p.account_id, safeParse(p.badges, []), season)
      }));

      const events = await env.DB.prepare(
        "SELECT msg FROM " + t.events + " ORDER BY id DESC LIMIT ?"
      )
        .bind(MAX_EVENTS)
        .all();

      const mapRows = await env.DB.prepare("SELECT uid, day FROM map_days").all();
      const mapDays = {};
      for (const row of (mapRows.results || [])) mapDays[row.uid] = row.day;

      const epochRow = await env.DB.prepare("SELECT value FROM meta WHERE key = ?")
        .bind(resetEpochKey(season))
        .first();
      const colourRows = await env.DB.prepare(
        "SELECT day, colour_index FROM " + t.dayColours
      ).all();
      const dayColours = {};
      for (const row of (colourRows.results || [])) dayColours[row.day] = row.colour_index;

      // Server clock mirror for the tiles. The submit route re-checks the same
      // bucket, so editing the PC clock changes nothing that counts.
      // serverMonth/serverDate are the bucket's date (UTC shifted by two hours)
      // for backward compatibility with clients that still read them.
      const bucket = eventBucket(stateNow);
      const serverMonth = bucket.month;
      const serverDate = bucket.date;
      // Strict 1-25 December: outside the bucket window serverDay is 0, so
      // tiles stay locked. serverCatchUp is kept only for older clients and is
      // always false now.
      const serverCatchUp = false;
      const serverDay = bucket.day;
      const dayCpRow = await env.DB.prepare(
        "SELECT cp FROM " + t.dayCp + " WHERE bucket_date = ? AND account_id = ? AND day = ?"
      )
        .bind(bucket.key, accountId, bucket.day)
        .first();

      return Response.json({
        bucketDate: bucket.key,
        bucketHourUtc: DAY_ROLLOVER_HOUR_UTC,
        season,
        eventYear,
        offDays,
        dayColours,
        dayCp: Number((dayCpRow && dayCpRow.cp) || 0),
        points: me ? me.points : 0,
        bounties: me ? me.bounties : 0,
        badges: badgesFor(accountId, me ? safeParse(me.badges, []) : [], season),
        resetEpoch: Number((epochRow && epochRow.value) || 0),
        serverMonth,
        serverDate,
        serverDay,
        serverCatchUp,
        days,
        leaderboard,
        mapDays,
        events: (events.results || []).map((row) => row.msg)
      });
    }

    if (request.method === "POST" && url.pathname === "/submit") {
      let body;
      try {
        body = await request.json();
      } catch (e) {
        return new Response("Bad JSON", { status: 400 });
      }

      const { accountId, name, mapUid = "" } = body;
      const day = Number(body.day);
      const submittedCp = Number(body.cpCount);
      let cpCount = submittedCp;
      const timeMs = Number(body.timeMs) || 0;
      if (typeof accountId !== "string" || accountId.length === 0 ||
          !Number.isInteger(day) || day < 1 || day > DAY_COUNT ||
          !Number.isInteger(submittedCp) || submittedCp <= 0 || submittedCp > MAX_CP) {
        return new Response("Bad Request", { status: 400 });
      }

      // Every score, bounty, bonus and bucket counter belongs to one season.
      const season = resolveSeason(body.season);
      const t = seasonTables(season);
      await ensureSeasonSchema(env, t);

      // Realism gate: a run cannot produce more CP than time allows. The client
      // sends the wall-clock duration of the run; 0 (unknown / joined mid-round)
      // skips the check. MIN_MS_PER_CP is a generous floor (one CP per second).
      if (timeMs > 0) {
        const maxCp = Math.floor(timeMs / MIN_MS_PER_CP);
        if (maxCp < 1 || submittedCp > maxCp) {
          return Response.json({ ok: false, error: "unrealistic" }, { status: 400 });
        }
      }

      // The server clock decides which days exist. Changing the PC clock may
      // unlock tiles in the UI, but it can never publish a future day.
      const now = new Date();
      if (!dayAllowedByServer(day, now, env)) {
        return Response.json({ ok: false, error: "day-not-open" }, { status: 403 });
      }
      // Any open day may be submitted. Tuesday nights are a Pursuit bonus in
      // the calendar UI, but a Goal Hunt run actually played on that day must
      // count - rejecting it here produced HTTP 403 in test runs.

      // Cheap per-account rate limit, checked before any state write. The
      // conditional upsert is atomic: of two racing submits exactly one can
      // move the timestamp, so a spammer cannot send arbitrary values in a
      // burst and a rejected request leaves players/bounties untouched.
      const nowMs = Date.now();
      const rate = await env.DB.prepare(
        "INSERT INTO meta (key, value) VALUES (?, ?) " +
        "ON CONFLICT(key) DO UPDATE SET value = excluded.value " +
        "WHERE CAST(meta.value AS INTEGER) + ? <= ?"
      )
        .bind("submit:" + accountId, String(nowMs), SUBMIT_COOLDOWN_MS, nowMs)
        .run();
      if (!rate.meta || rate.meta.changes === 0) {
        return Response.json(
          { ok: false, error: "rate-limited", retryAfterMs: SUBMIT_COOLDOWN_MS },
          { status: 429 }
        );
      }

      // Whole-day checkpoint total for this 02:00 UTC bucket. The plugin sends
      // the cumulative count for the day, so a later session cannot erase an
      // earlier one; MAX keeps a stale/replayed client from lowering it.
      const bucket = eventBucket(now);
      await env.DB.prepare(
        "INSERT INTO " + t.dayCp + " (bucket_date, account_id, day, cp, updated_at) " +
        "VALUES (?, ?, ?, ?, ?) ON CONFLICT(bucket_date, account_id, day) " +
        "DO UPDATE SET cp = MAX(cp, excluded.cp), " +
        "updated_at = excluded.updated_at"
      )
        .bind(bucket.key, accountId, day, submittedCp, nowMs)
        .run();
      const dayCpRow = await env.DB.prepare(
        "SELECT cp FROM " + t.dayCp + " WHERE bucket_date = ? AND account_id = ? AND day = ?"
      )
        .bind(bucket.key, accountId, day)
        .first();
      const dayCp = Math.max(submittedCp, Number((dayCpRow && dayCpRow.cp) || 0));
      cpCount = dayCp;

      // First player to reach the silver milestone locks this day's colour.
      // The colour index is bounded and stored only once (INSERT OR IGNORE).
      if (cpCount >= SILVER_CP) {
        const requested = Number(body.colourIndex);
        const colourIndex = Number.isInteger(requested) && requested >= 1 && requested <= DAY_COUNT
          ? requested : day;
        await env.DB.prepare(
          "INSERT OR IGNORE INTO " + t.dayColours + " (day, colour_index, holder_id, set_at) " +
          "VALUES (?, ?, ?, ?)"
        )
          .bind(day, colourIndex, accountId, nowMs)
          .run();
      }

      // Learn the UID<->day pair only from a completed run. Debug submits with
      // a handful of CP must not poison detection for every other player.
      if (mapUid && cpCount >= GOAL_CP) {
        await env.DB.prepare(
          "INSERT INTO map_days (uid, day, first_seen) VALUES (?, ?, ?) " +
          "ON CONFLICT(uid) DO UPDATE SET day = excluded.day"
        ).bind(mapUid, day, Date.now()).run();
      }

      const player = await env.DB.prepare("SELECT * FROM " + t.players + " WHERE account_id = ?")
        .bind(accountId)
        .first();
      // Identity comes from accountId; the nickname is display-only and is
      // reused from the stored row once it exists so a client cannot rename
      // itself on every submit.
      const displayName = player && player.name
        ? String(player.name).slice(0, MAX_NAME_LEN)
        : String(name || "Player").slice(0, MAX_NAME_LEN);
      const bests = player ? normalizeBests(safeParse(player.bests, {})) : {};
      const badges = new Set(badgesFor(accountId, player ? safeParse(player.badges, []) : [], season));
// Anyone who actually plays (submits a run) earns the participation badge.
badges.add("GOALMAS-PARTICIPANT");

      const mult = isPremiere(day, now) ? 2 : 1;
      const isFinale = day === DAY_COUNT;

      const prev = bests[day] || { cp: 0, ms: 0, pts: 0, b: 0 };
      let gained = 0;
      let dayPts = prev.pts || 0;

      // Day completed for the first time.
      if ((prev.cp || 0) < GOAL_CP && cpCount >= GOAL_CP) {
        gained += (isFinale ? FINALE_POINTS : BASE_POINTS) * mult;
        dayPts += gained;
        badges.add("GOALMAS-PLAYER");
      }

      // Personal best: more checkpoints, or the same count in less time.
      const betterPersonal =
        cpCount > (prev.cp || 0) ||
        (cpCount === (prev.cp || 0) && timeMs > 0 && (!prev.ms || timeMs < prev.ms));
      const bestCp = Math.max(prev.cp || 0, cpCount);
      const bestMs = betterPersonal ? timeMs : (prev.ms || 0);

      // Bounty: the player with the most checkpoints on that day. Bonus points
      // are granted at most once per day, so a player cannot farm the record.
      const bountyRow = await env.DB.prepare("SELECT * FROM " + t.bounties + " WHERE day = ?")
        .bind(day)
        .first();
      const currentCp = bountyRow ? bountyRow.cp || BASE_BOUNTY_CP : BASE_BOUNTY_CP;
      const currentMs = bountyRow ? bountyRow.ms || 0 : 0;
      const previousHolder = bountyRow ? bountyRow.holder || "MoonBot" : "MoonBot";
      const previousHolderId = bountyRow ? bountyRow.holder_id || "" : "";
      const beatsBounty =
        cpCount > currentCp ||
        (cpCount === currentCp && timeMs > 0 && (!currentMs || timeMs < currentMs));

      let bountyWon = false;
      let holderIdNow = previousHolderId;
      if (beatsBounty) {
        await env.DB.prepare(
          "INSERT INTO " + t.bounties + " (day, cp, ms, holder, holder_id) VALUES (?, ?, ?, ?, ?) " +
            "ON CONFLICT(day) DO UPDATE SET " +
            "cp = MAX(bounties.cp, excluded.cp), " +
            "ms = CASE WHEN excluded.cp > bounties.cp OR " +
            "(excluded.cp = bounties.cp AND excluded.ms < bounties.ms) " +
            "THEN excluded.ms ELSE bounties.ms END, " +
            "holder = CASE WHEN excluded.cp > bounties.cp OR " +
            "(excluded.cp = bounties.cp AND excluded.ms < bounties.ms) " +
            "THEN excluded.holder ELSE bounties.holder END, " +
            "holder_id = CASE WHEN excluded.cp > bounties.cp OR " +
            "(excluded.cp = bounties.cp AND excluded.ms < bounties.ms) " +
            "THEN excluded.holder_id ELSE bounties.holder_id END"
        )
          .bind(day, cpCount, timeMs, displayName, accountId)
          .run();

        // Exactly one request can claim the bonus for a (day, player) pair.
        // The insert is ignored when the same player already claimed it, so a
        // double submit or two players racing cannot grant it twice.
        const claim = await env.DB.prepare(
          "INSERT OR IGNORE INTO " + t.bountyBonus + " (day, account_id, created_at) VALUES (?, ?, ?)"
        )
          .bind(day, accountId, Date.now())
          .run();
        if (claim.meta && claim.meta.changes > 0) {
          gained += BASE_BOUNTY_POINTS * mult;
          dayPts += BASE_BOUNTY_POINTS * mult;
          bountyWon = true;
        }
        badges.add("BOUNTY-HUNTER");

        // Read the record back: with two simultaneous submits the stored row
        // (highest CP, then lowest time) decides who actually holds it.
        const settled = await env.DB.prepare("SELECT * FROM " + t.bounties + " WHERE day = ?")
          .bind(day)
          .first();
        if (settled) {
          holderIdNow = settled.holder_id || "";
        }
      }

      bests[day] = {
        cp: bestCp,
        ms: bestMs,
        pts: dayPts,
        b: prev.b || bountyWon ? 1 : 0
      };

      // Two submits from the same player can overlap (a debounce retry next to
      // the next run). Re-read the row and keep the better of both snapshots so
      // neither write can silently drop the other run or a badge.
      const latest = await env.DB.prepare("SELECT * FROM " + t.players + " WHERE account_id = ?")
        .bind(accountId)
        .first();
      if (latest) {
        for (const storedBadge of safeParse(latest.badges, [])) badges.add(storedBadge);
        const stored = normalizeBests(safeParse(latest.bests, {}));
        for (const key of Object.keys(stored)) {
          const theirs = stored[key];
          const mine = bests[key];
          if (!mine) {
            bests[key] = theirs;
            continue;
          }
          const theirsBetter = (theirs.cp || 0) > (mine.cp || 0);
          bests[key] = {
            cp: Math.max(theirs.cp || 0, mine.cp || 0),
            ms: theirsBetter ? (theirs.ms || 0) : (mine.ms || 0),
            pts: Math.max(theirs.pts || 0, mine.pts || 0),
            b: theirs.b || mine.b ? 1 : 0
          };
        }
      }

      const completedDays = Object.keys(bests).filter(
        (key) => (bests[key].cp || 0) >= GOAL_CP
      ).length;
      if (completedDays >= ELF_VETERAN_DAYS) badges.add("ELF-VETERAN");
      if (completedDays >= DAY_COUNT - 1) badges.add("GOALMAS-24");
      if (completedDays >= DAY_COUNT) badges.add("FINALIST");

      // Legacy rows have no per-day pts; keep their old total until they next
      // submit, then the best-15 rule takes over.
      const hasDayPoints = Object.keys(bests).some(k => (bests[k].pts || 0) > 0);
      const totalPoints = hasDayPoints
        ? scoreFromBests(bests)
        : ((player ? player.points : 0) + gained);
      const totalBounties = (player ? player.bounties : 0) + (bountyWon ? 1 : 0);

      await env.DB.prepare(
        "INSERT INTO " + t.players + " (account_id, name, points, bounties, badges, bests) " +
          "VALUES (?, ?, ?, ?, ?, ?) ON CONFLICT(account_id) DO UPDATE SET " +
          "name = excluded.name, points = excluded.points, bounties = excluded.bounties, " +
          "badges = excluded.badges, bests = excluded.bests"
      )
        .bind(
          accountId,
          displayName,
          totalPoints,
          totalBounties,
          JSON.stringify(Array.from(badges)),
          JSON.stringify(bests)
        )
        .run();

      // Repeated +0 submits must not flood the 15-line feed or Discord.
      const timeInfo = timeMs > 0 ? " (" + (timeMs / 1000).toFixed(3) + "s)" : "";
      // Announce a takeover only when the stored record really points at this
      // run. With simultaneous submits the higher CP (or lower time) wins and
      // the loser stays silent instead of announcing a bounty it does not hold.
      const bountyChanged = beatsBounty && holderIdNow === accountId &&
                            holderIdNow !== previousHolderId;
      if (bountyChanged) {
        await pushEvent(
          env,
          t.events,
          displayName + " took the day " + day + " bounty from " +
            previousHolder + " with " + cpCount + " CP" + timeInfo +
            (bountyWon ? " (+" + BASE_BOUNTY_POINTS * mult + " pts)" : ""),
          {
            bounty: true,
            day,
            name: displayName,
            cp: cpCount,
            gained: bountyWon ? BASE_BOUNTY_POINTS * mult : 0
          }
        );
      } else if (gained > 0) {
        await pushEvent(
          env,
          t.events,
          displayName + " reached " + cpCount + " CP on day " + day + " (+" + gained + " pts)",
          { bounty: false, day, name: displayName, cp: cpCount, gained }
        );
      }

      return Response.json({
        ok: true, points: totalPoints, bountyWon, gained,
        bucketDate: bucket.key, day, dayCp, season
      });
    }

    return new Response("Not Found", { status: 404 });
  }
};
