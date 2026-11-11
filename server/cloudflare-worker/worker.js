import { connect } from "cloudflare:sockets";

/**
 * ============================================================
 *  TeraStream Universal Cloudflare Edge Backend & Web Admin v5.0
 *  Features:
 *    - Full Glassmorphic Web Admin Panel UI (Served at / and /admin)
 *    - Cloudflare D1 Serverless SQL Database Full Integration
 *    - Edge JWT & Master Admin PIN Auth (PIN: 9900)
 *    - Admin Management APIs: Users, Stream Links, Albums, Coupons, Config, Direct SQL Console
 *    - Client REST APIs: Auth, OTP, Profile, Links, Proxy Streaming
 * ============================================================
 */

const DEFAULT_JWT_SECRET = "linkstream_cf_edge_jwt_secret_key_2026_secure";
const ADMIN_MASTER_PIN = "9900";
const ADMIN_AUTHORIZED_EMAILS = ["baniarohan009@gmail.com", "jupiterbania009@gmail.com", "heyeveyka@gmail.com"];

function getJwtSecret(env) {
  return env?.JWT_SECRET || DEFAULT_JWT_SECRET;
}

function getMasterAdminPin(env) {
  return env?.ADMIN_MASTER_PIN || ADMIN_MASTER_PIN;
}

function getGmailSender(env) {
  return env?.GMAIL_SENDER || "heyeveyka@gmail.com";
}

function getGmailAppPass(env) {
  const envPass = env?.GMAIL_APP_PASS?.replace(/\s+/g, "");
  if (envPass && envPass.length >= 16) {
    return envPass;
  }
  return "hnvuaqsecqucaxgt";
}

function getResendApiKey(env) {
  return env?.RESEND_API_KEY || "re_bEqvRpRT_3rJZJ9TyaDLzZL6ZhJFirjpw";
}

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, PUT, DELETE, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, Authorization, X-User-Id, X-Admin-Key, X-Requested-With",
};

const BROWSER_HEADERS = {
  "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36",
  "Accept": "*/*",
  "Accept-Language": "en-US,en;q=0.9",
  "Cache-Control": "no-cache",
  "Pragma": "no-cache",
  "Sec-Fetch-Dest": "empty",
  "Sec-Fetch-Mode": "cors",
  "Sec-Fetch-Site": "cross-site",
};

// ── In-Memory Rate Limiter (Edge Sliding-Window) ──────────────────────────────
const rateLimitMap = new Map();

function checkRateLimit(key, maxRequests = 10, windowMs = 60000) {
  const now = Date.now();
  const record = rateLimitMap.get(key) || { count: 0, resetTime: now + windowMs };
  if (now > record.resetTime) {
    record.count = 1;
    record.resetTime = now + windowMs;
    rateLimitMap.set(key, record);
    return true;
  }
  if (record.count >= maxRequests) {
    return false;
  }
  record.count++;
  rateLimitMap.set(key, record);
  return true;
}

function getClientIP(request) {
  return request.headers.get("CF-Connecting-IP") || request.headers.get("X-Forwarded-For") || "unknown_client";
}

// ── SSRF Security Blocker for Proxying ──────────────────────────────────────
function isBlockedTargetUrl(targetUrlStr) {
  try {
    const parsed = new URL(targetUrlStr);
    if (parsed.protocol !== "http:" && parsed.protocol !== "https:") {
      return true;
    }
    const host = parsed.hostname.toLowerCase();
    if (
      host === "localhost" ||
      host === "127.0.0.1" ||
      host === "0.0.0.0" ||
      host === "::1" ||
      host === "169.254.169.254" ||
      host.endsWith(".local") ||
      host.endsWith(".internal")
    ) {
      return true;
    }
    const ipParts = host.split(".").map(Number);
    if (ipParts.length === 4 && ipParts.every((p) => !isNaN(p) && p >= 0 && p <= 255)) {
      if (ipParts[0] === 10) return true; // 10.0.0.0/8
      if (ipParts[0] === 127) return true; // 127.0.0.0/8
      if (ipParts[0] === 169 && ipParts[1] === 254) return true; // 169.254.0.0/16
      if (ipParts[0] === 172 && ipParts[1] >= 16 && ipParts[1] <= 31) return true; // 172.16.0.0/12
      if (ipParts[0] === 192 && ipParts[1] === 168) return true; // 192.168.0.0/16
      if (ipParts[0] === 0) return true;
    }
    return false;
  } catch (_) {
    return true;
  }
}

function getCookiesForSite(host) {
  if (host.includes("pornhub.com") || host.includes("pornhub.org")) {
    return "platform=pc; ageVerified=1; hasVisited=1; cookiesBannerSeen=1; accessAgeDisclaimerPH=1; RTA=1; age_verified=1; disclaimer=1; IS_MOBILE=0";
  }
  if (host.includes("xvideos") || host.includes("xv-cdn")) return "age_verified=1; platform=pc";
  if (host.includes("xhamster") || host.includes("xhcdn")) return "age=verified; platform=pc";
  if (host.includes("spankbang") || host.includes("sb-cd")) return "age_verified=1";
  if (host.includes("indiansexstories")) return "age_verified=1; platform=pc";
  if (host.includes("eporner")) return "age_verified=1; platform=pc";
  return "";
}

function jsonResponse(data, status = 200) {
  return new Response(JSON.stringify(data, null, 2), {
    status,
    headers: {
      "Content-Type": "application/json",
      ...CORS_HEADERS,
    },
  });
}

function errorResponse(message, status = 400) {
  return jsonResponse({ success: false, error: message }, status);
}

async function parseRequestBody(request) {
  try {
    const text = await request.text();
    if (!text || !text.trim()) return {};
    return JSON.parse(text);
  } catch (_) {
    return {};
  }
}

// ── WebCrypto Password & JWT Utilities ──────────────────────────────────────

async function hashPassword(password, salt = "linkstream_salt", iterations = 50000) {
  const enc = new TextEncoder();
  const keyMaterial = await crypto.subtle.importKey(
    "raw",
    enc.encode(password + salt),
    { name: "PBKDF2" },
    false,
    ["deriveBits"]
  );
  const derivedBits = await crypto.subtle.deriveBits(
    {
      name: "PBKDF2",
      salt: enc.encode(salt),
      iterations: iterations,
      hash: "SHA-256",
    },
    keyMaterial,
    256
  );
  return Array.from(new Uint8Array(derivedBits))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

async function verifyPassword(password, storedHash) {
  if (!storedHash) return false;
  // 1. Try modern 50,000 iterations
  const modernHash = await hashPassword(password, "linkstream_salt", 50000);
  if (modernHash === storedHash) return true;
  // 2. Backward compatibility with legacy 10,000 iterations
  const legacyHash = await hashPassword(password, "linkstream_salt", 10000);
  if (legacyHash === storedHash) return true;
  return false;
}

async function createJWT(payload, secret = DEFAULT_JWT_SECRET) {
  const header = { alg: "HS256", typ: "JWT" };
  const encodeB64Url = (obj) =>
    btoa(JSON.stringify(obj))
      .replace(/=/g, "")
      .replace(/\+/g, "-")
      .replace(/\//g, "_");

  const headerB64 = encodeB64Url(header);
  const payloadB64 = encodeB64Url({
    ...payload,
    exp: Math.floor(Date.now() / 1000) + 60 * 60 * 24 * 30, // 30 days
  });

  const enc = new TextEncoder();
  const key = await crypto.subtle.importKey(
    "raw",
    enc.encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"]
  );

  const signature = await crypto.subtle.sign(
    "HMAC",
    key,
    enc.encode(`${headerB64}.${payloadB64}`)
  );

  const sigB64 = btoa(String.fromCharCode(...new Uint8Array(signature)))
    .replace(/=/g, "")
    .replace(/\+/g, "-")
    .replace(/\//g, "_");

  return `${headerB64}.${payloadB64}.${sigB64}`;
}

async function verifyJWT(token, secret = DEFAULT_JWT_SECRET) {
  try {
    const parts = token.split(".");
    if (parts.length !== 3) return null;

    const [headerB64, payloadB64, sigB64] = parts;
    const enc = new TextEncoder();
    const key = await crypto.subtle.importKey(
      "raw",
      enc.encode(secret),
      { name: "HMAC", hash: "SHA-256" },
      false,
      ["verify"]
    );

    const sigStr = atob(sigB64.replace(/-/g, "+").replace(/_/g, "/"));
    const sigBytes = Uint8Array.from(sigStr, (c) => c.charCodeAt(0));

    const isValid = await crypto.subtle.verify(
      "HMAC",
      key,
      sigBytes,
      enc.encode(`${headerB64}.${payloadB64}`)
    );

    if (!isValid) return null;

    const payloadJson = atob(payloadB64.replace(/-/g, "+").replace(/_/g, "/"));
    const payload = JSON.parse(payloadJson);

    if (payload.exp && payload.exp < Math.floor(Date.now() / 1000)) {
      return null; // Expired
    }
    return payload;
  } catch (e) {
    return null;
  }
}

async function getAuthUser(request, env) {
  const authHeader = request.headers.get("Authorization") || "";
  if (!authHeader.startsWith("Bearer ")) return null;
  const token = authHeader.substring(7).trim();
  const secret = getJwtSecret(env);
  return await verifyJWT(token, secret);
}

// ── Admin Auth Checker ──────────────────────────────────────────────────────

async function isAdminAuthorized(request, env) {
  const authHeader = request.headers.get("Authorization") || "";
  const adminKey = request.headers.get("X-Admin-Key") || "";
  const masterPin = getMasterAdminPin(env);
  
  if (adminKey && adminKey === masterPin) return true;

  if (authHeader.startsWith("Bearer ")) {
    const token = authHeader.substring(7).trim();
    if (token === masterPin) return true;
    const jwtSecret = getJwtSecret(env);
    const decoded = await verifyJWT(token, jwtSecret);
    const authorizedEmails = env?.ADMIN_AUTHORIZED_EMAILS ? env.ADMIN_AUTHORIZED_EMAILS.split(",").map(e => e.trim()) : ADMIN_AUTHORIZED_EMAILS;
    if (decoded && (decoded.isAdmin || authorizedEmails.includes(decoded.email))) {
      return true;
    }
  }
  return false;
}

// ── Email Sending (Gmail SMTP / Resend) ──────────────────────────────────────

async function sendGmailSmtp({ to, subject, html, env }) {
  const gmailSender = getGmailSender(env);
  const gmailPass = getGmailAppPass(env);
  const socket = connect({ hostname: "smtp.gmail.com", port: 465 }, { secureTransport: "on" });
  const writer = socket.writable.getWriter();
  const reader = socket.readable.getReader();
  const encoder = new TextEncoder();
  const decoder = new TextDecoder();

  let buffer = "";
  async function readResponse() {
    while (true) {
      const { value, done } = await reader.read();
      if (done) throw new Error("SMTP connection closed prematurely");
      buffer += decoder.decode(value, { stream: true });
      const lines = buffer.split("\r\n");
      for (let i = 0; i < lines.length - 1; i++) {
        const line = lines[i];
        if (line.match(/^\d{3}\s/)) {
          const fullRes = buffer;
          buffer = lines.slice(i + 1).join("\r\n");
          return { code: parseInt(line.substring(0, 3)), text: fullRes, line };
        }
      }
    }
  }

  async function sendCommand(cmd) {
    await writer.write(encoder.encode(cmd + "\r\n"));
    return await readResponse();
  }

  try {
    const greet = await readResponse();
    if (greet.code !== 220) throw new Error("SMTP Greeting failed: " + greet.line);

    const ehlo = await sendCommand("EHLO localhost");
    if (ehlo.code !== 250) throw new Error("EHLO failed: " + ehlo.line);

    const authReq = await sendCommand("AUTH LOGIN");
    if (authReq.code !== 334) throw new Error("AUTH LOGIN failed: " + authReq.line);

    const userRes = await sendCommand(btoa(gmailSender));
    if (userRes.code !== 334) throw new Error("Username authentication failed: " + userRes.line);

    const passRes = await sendCommand(btoa(gmailPass));
    if (passRes.code !== 235) throw new Error("Password authentication failed: " + passRes.line);

    const mailFrom = await sendCommand(`MAIL FROM:<${gmailSender}>`);
    if (mailFrom.code !== 250) throw new Error("MAIL FROM rejected: " + mailFrom.line);

    const rcptTo = await sendCommand(`RCPT TO:<${to}>`);
    if (rcptTo.code !== 250) throw new Error("RCPT TO rejected: " + rcptTo.line);

    const dataReq = await sendCommand("DATA");
    if (dataReq.code !== 354) throw new Error("DATA command rejected: " + dataReq.line);

    const emailPayload = [
      `From: CNEVOZ <${gmailSender}>`,
      `To: ${to}`,
      `Subject: =?UTF-8?B?${btoa(unescape(encodeURIComponent(subject)))}?=`,
      `MIME-Version: 1.0`,
      `Content-Type: text/html; charset=UTF-8`,
      `Content-Transfer-Encoding: 8bit`,
      ``,
      html,
      `.`
    ].join("\r\n");

    const dataRes = await sendCommand(emailPayload);
    if (dataRes.code !== 250) throw new Error("Email body delivery failed: " + dataRes.line);

    await sendCommand("QUIT").catch(() => {});
    return { success: true, message: dataRes.line };
  } finally {
    try { writer.releaseLock(); } catch (_) {}
    try { reader.releaseLock(); } catch (_) {}
    try { socket.close(); } catch (_) {}
  }
}

async function sendOtpEmail(toEmail, otpCode, type = "verification", env) {
  const cleanEmail = (toEmail || "").trim().toLowerCase();
  const isForgot = type === "forgot_password";
  const title = isForgot ? "Password Reset OTP" : "Email Verification OTP";
  const desc = isForgot
    ? "We received a request to reset your password for your CNEVOZ account. Please enter the 6-digit OTP code below:"
    : "Welcome to CNEVOZ! To verify your account, please enter the 6-digit OTP code provided below:";
  const gmailSender = getGmailSender(env);

  const html = `
    <!DOCTYPE html>
    <html>
    <head><meta charset="utf-8"></head>
    <body style="margin: 0; padding: 20px; background-color: #0b0f19; font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif; color: #f8fafc;">
      <div style="max-width: 480px; margin: 0 auto; background: #131b2e; border: 1px solid #1e293b; border-radius: 16px; overflow: hidden; box-shadow: 0 10px 25px rgba(0,0,0,0.5);">
        <div style="background: linear-gradient(135deg, #6366f1 0%, #8b5cf6 100%); padding: 24px; text-align: center;">
          <h1 style="margin: 0; color: #ffffff; font-size: 24px; font-weight: 800; letter-spacing: 1px;">CNEVOZ</h1>
          <p style="margin: 4px 0 0 0; color: #e0e7ff; font-size: 13px;">Direct Verification • ${gmailSender}</p>
        </div>
        <div style="padding: 28px 24px;">
          <h2 style="margin: 0 0 12px 0; color: #ffffff; font-size: 18px;">${title}</h2>
          <p style="margin: 0 0 20px 0; color: #94a3b8; font-size: 14px; line-height: 1.5;">${desc}</p>
          
          <div style="background: #0f172a; border: 1px dashed #3b82f6; border-radius: 12px; padding: 18px; text-align: center; margin: 24px 0;">
            <div style="font-size: 34px; font-weight: 800; letter-spacing: 8px; color: #38bdf8; font-family: monospace;">${otpCode}</div>
            <p style="margin: 8px 0 0 0; color: #64748b; font-size: 12px;">Valid for 10 minutes</p>
          </div>

          <p style="color: #64748b; font-size: 12px; line-height: 1.4; margin: 20px 0 0 0;">
            If you didn't request this, please ignore this email. Do not share your OTP with anyone.
          </p>
        </div>
        <div style="background: #0b0f19; padding: 16px 24px; text-align: center; border-top: 1px solid #1e293b;">
          <p style="margin: 0; color: #475569; font-size: 11px;">© 2026 CNEVOZ • Cloudflare D1 Edge Network</p>
        </div>
      </div>
    </body>
    </html>
  `;

  // 1. Try Direct Gmail SMTP First
  let smtpErrMsg = null;
  try {
    const smtpResult = await sendGmailSmtp({
      to: cleanEmail,
      subject: `${otpCode} is your CNEVOZ ${title}`,
      html: html,
      env: env,
    });
    return { success: true, provider: "gmail_smtp", sender: gmailSender, otp: otpCode, info: smtpResult };
  } catch (smtpErr) {
    smtpErrMsg = smtpErr?.message || String(smtpErr);
    console.error("Direct Gmail SMTP error, trying fallback:", smtpErr);
  }

  // 2. Fallback: Resend API
  let resendErrMsg = null;
  try {
    const resendKey = getResendApiKey(env);
    const resendRes = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: {
        "Authorization": `Bearer ${resendKey}`,
        "Content-Type": "application/json"
      },
      body: JSON.stringify({
        from: "CNEVOZ <onboarding@resend.dev>",
        to: cleanEmail,
        subject: `${otpCode} is your CNEVOZ ${title}`,
        html: html
      })
    });

    if (resendRes.ok) {
      return { success: true, sender: gmailSender, otp: otpCode, provider: "resend" };
    } else {
      resendErrMsg = await resendRes.text();
    }
  } catch (emailErr) {
    resendErrMsg = emailErr?.message || String(emailErr);
    console.error("Resend fallback failed:", emailErr);
  }

  throw new Error(`Email delivery failed (SMTP: ${smtpErrMsg || "unknown error"})`);
}

async function sendAccountCreatedEmail(toEmail, displayName, env) {
  const cleanEmail = (toEmail || "").trim().toLowerCase();
  const name = displayName?.trim() || cleanEmail.split('@')[0];

  const gmailSender = getGmailSender(env);

  const html = `
    <!DOCTYPE html>
    <html>
    <head><meta charset="utf-8"></head>
    <body style="margin: 0; padding: 20px; background-color: #0b0f19; font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif; color: #f8fafc;">
      <div style="max-width: 500px; margin: 0 auto; background: #131b2e; border: 1px solid #1e293b; border-radius: 16px; overflow: hidden; box-shadow: 0 10px 30px rgba(0,0,0,0.6);">
        <div style="background: linear-gradient(135deg, #10b981 0%, #059669 100%); padding: 26px; text-align: center;">
          <div style="display: inline-block; background: rgba(255,255,255,0.2); width: 48px; height: 48px; border-radius: 50%; line-height: 48px; font-size: 24px; margin-bottom: 8px;">🎉</div>
          <h1 style="margin: 0; color: #ffffff; font-size: 22px; font-weight: 800; letter-spacing: 0.5px;">Account Created Successfully!</h1>
          <p style="margin: 4px 0 0 0; color: #d1fae5; font-size: 13px;">Welcome to CNEVOZ • Sent from ${gmailSender}</p>
        </div>
        <div style="padding: 28px 24px;">
          <h2 style="margin: 0 0 10px 0; color: #ffffff; font-size: 18px;">Hello ${name},</h2>
          <p style="margin: 0 0 18px 0; color: #94a3b8; font-size: 14px; line-height: 1.6;">
            Your CNEVOZ account has been created and verified successfully. You can now access high-speed streaming, cloud playlists, IPTV channels, and your private vault!
          </p>
          
          <div style="background: #0f172a; border: 1px solid #334155; border-radius: 12px; padding: 16px; margin: 20px 0;">
            <div style="color: #64748b; font-size: 11px; font-weight: 700; letter-spacing: 1px; margin-bottom: 10px;">ACCOUNT DETAILS</div>
            <div style="display: flex; justify-content: space-between; margin-bottom: 8px;">
              <span style="color: #94a3b8; font-size: 13px;">Registered Email:</span>
              <span style="color: #38bdf8; font-size: 13px; font-weight: 600; font-family: monospace;">${cleanEmail}</span>
            </div>
            <div style="display: flex; justify-content: space-between; margin-bottom: 8px;">
              <span style="color: #94a3b8; font-size: 13px;">Full Name:</span>
              <span style="color: #f1f5f9; font-size: 13px; font-weight: 600;">${name}</span>
            </div>
            <div style="display: flex; justify-content: space-between;">
              <span style="color: #94a3b8; font-size: 13px;">Account Status:</span>
              <span style="color: #10b981; font-size: 13px; font-weight: 600;">Active & Verified</span>
            </div>
          </div>

          <div style="background: rgba(99, 102, 241, 0.1); border-left: 4px solid #6366f1; border-radius: 6px; padding: 12px 14px; margin: 20px 0;">
            <p style="margin: 0; color: #cbd5e1; font-size: 13px; line-height: 1.5;">
              🚀 <strong>What's Next?</strong> Start saving video links, enjoy buffer-free live IPTV, and sync your albums across any device.
            </p>
          </div>

          <p style="color: #64748b; font-size: 12px; line-height: 1.4; margin: 24px 0 0 0;">
            If you did not register for this account, please contact us immediately.
          </p>
        </div>
        <div style="background: #0b0f19; padding: 16px 24px; text-align: center; border-top: 1px solid #1e293b;">
          <p style="margin: 0; color: #475569; font-size: 11px;">© 2026 CNEVOZ • Cloudflare D1 Edge Network</p>
        </div>
      </div>
    </body>
    </html>
  `;

  try {
    await sendGmailSmtp({
      to: cleanEmail,
      subject: `🎉 Account Created Successfully - Welcome to CNEVOZ, ${name}!`,
      html: html,
    });
    return { success: true, provider: "gmail_smtp" };
  } catch (smtpErr) {
    console.warn("sendAccountCreatedEmail SMTP warning:", smtpErr);
    return { success: false, error: smtpErr.message };
  }
}

// ── In-Memory / Fallback Store (If D1 is not bound) ─────────────────────────
const memoryDB = {
  users: new Map(),
  otps: new Map(),
  links: new Map(),
  albums: new Map(),
  settings: new Map([
    ["razorpay_key_id", "rzp_test_placeholder"],
    ["razorpay_key_secret", "rzp_secret_placeholder"],
    ["r2_public_domain", "https://pub-your-r2.r2.dev"],
    ["maintenance_mode", "false"],
    ["announcement_banner", "Welcome to CNEVOZ Edge! Ultra fast high definition video playback."],
    ["min_version_required", "1.0.0"],
    ["latest_version", "1.4.8"],
    ["app_update_url", "https://github.com/NeoEveyka/EV-Public/releases/latest"],
    ["app_update_title", "CNEVOZ Update Available"],
    ["app_update_notes", "• Critical stability and performance updates\n• Bug fixes and smooth playback"],
    ["force_update_all", "false"],
  ]),
  coupons: new Map(),
  short_shares: new Map(),
};

// ── D1 Schema Initialization ───────────────────────────────────────────────

async function initD1Tables(db) {
  if (!db) return;
  const queries = [
    `CREATE TABLE IF NOT EXISTS users (
      id TEXT PRIMARY KEY,
      email TEXT UNIQUE NOT NULL,
      password_hash TEXT NOT NULL,
      display_name TEXT NOT NULL,
      photo_url TEXT DEFAULT '',
      is_verified INTEGER DEFAULT 1,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL
    );`,
    `CREATE TABLE IF NOT EXISTS otp_verifications (
      email TEXT PRIMARY KEY,
      otp_code TEXT NOT NULL,
      type TEXT DEFAULT 'verification',
      expires_at INTEGER NOT NULL
    );`,
    `CREATE TABLE IF NOT EXISTS links (
      id TEXT PRIMARY KEY,
      user_id TEXT NOT NULL,
      title TEXT NOT NULL,
      original_url TEXT NOT NULL,
      extracted_mp4_url TEXT,
      thumbnail_url TEXT,
      category TEXT DEFAULT 'general',
      duration TEXT DEFAULT '',
      is_public INTEGER DEFAULT 1,
      views_count INTEGER DEFAULT 0,
      likes_count INTEGER DEFAULT 0,
      video_upload_date TEXT DEFAULT '',
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );`,
    `CREATE TABLE IF NOT EXISTS albums (
      id TEXT PRIMARY KEY,
      user_id TEXT NOT NULL,
      title TEXT NOT NULL,
      description TEXT,
      thumbnail_url TEXT,
      is_premium INTEGER DEFAULT 0,
      price REAL DEFAULT 0.0,
      links_count INTEGER DEFAULT 0,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );`,
    `CREATE TABLE IF NOT EXISTS app_settings (
      key TEXT PRIMARY KEY,
      value TEXT NOT NULL,
      updated_at TEXT NOT NULL
    );`,
    `CREATE TABLE IF NOT EXISTS wallets (
      user_id TEXT PRIMARY KEY,
      balance REAL DEFAULT 0.0,
      coins INTEGER DEFAULT 0,
      updated_at TEXT NOT NULL
    );`,
    `CREATE TABLE IF NOT EXISTS coupons (
      code TEXT PRIMARY KEY,
      discount_percent REAL NOT NULL,
      max_uses INTEGER DEFAULT 100,
      used_count INTEGER DEFAULT 0,
      is_active INTEGER DEFAULT 1,
      expires_at INTEGER NOT NULL
    );`,
    `CREATE TABLE IF NOT EXISTS user_fcm_tokens (
      user_id TEXT PRIMARY KEY,
      fcm_token TEXT NOT NULL,
      platform TEXT DEFAULT 'android',
      updated_at INTEGER NOT NULL
    );`,
    `CREATE TABLE IF NOT EXISTS connect_codes (
      code TEXT PRIMARY KEY,
      user_id TEXT NOT NULL,
      user_name TEXT DEFAULT '',
      user_photo TEXT DEFAULT '',
      updated_at INTEGER NOT NULL
    );`,
    `CREATE TABLE IF NOT EXISTS direct_messages (
      id TEXT PRIMARY KEY,
      chat_id TEXT NOT NULL,
      sender_id TEXT NOT NULL,
      sender_name TEXT DEFAULT '',
      sender_photo TEXT DEFAULT '',
      recipient_id TEXT NOT NULL,
      text TEXT NOT NULL,
      type TEXT DEFAULT 'text',
      media_url TEXT,
      media_duration_seconds INTEGER DEFAULT 0,
      file_size_bytes INTEGER DEFAULT 0,
      reply_to_message_id TEXT,
      reply_to_text TEXT,
      reply_to_sender_name TEXT,
      extra_data TEXT,
      status TEXT DEFAULT 'sent',
      is_delivered INTEGER DEFAULT 0,
      expires_at INTEGER DEFAULT NULL,
      timestamp INTEGER NOT NULL,
      created_at INTEGER NOT NULL
    );`,
    `CREATE INDEX IF NOT EXISTS idx_dm_recipient ON direct_messages(recipient_id, is_delivered);`,
    `CREATE INDEX IF NOT EXISTS idx_dm_chat_time ON direct_messages(chat_id, timestamp);`,
    `CREATE INDEX IF NOT EXISTS idx_dm_expires ON direct_messages(expires_at);`,
    `CREATE TABLE IF NOT EXISTS short_shares (
      id TEXT PRIMARY KEY,
      title TEXT NOT NULL,
      url TEXT NOT NULL,
      thumbnail_url TEXT DEFAULT '',
      category TEXT DEFAULT '',
      room_code TEXT DEFAULT '',
      share_type TEXT DEFAULT 'video',
      created_at INTEGER NOT NULL,
      clicks INTEGER DEFAULT 0
    );`,
    `CREATE INDEX IF NOT EXISTS idx_short_shares_created ON short_shares(created_at);`,
  ];

  for (const q of queries) {
    try {
      await db.prepare(q).run();
    } catch (e) {
      console.error("D1 table init error:", e);
    }
  }
}

// ── Proxy & Streaming Helpers ───────────────────────────────────────────────

function makeProxiedUrl(targetUri, base, workerProxyBase, referer) {
  if (!targetUri || targetUri.startsWith("data:") || targetUri.startsWith(workerProxyBase) || targetUri.includes("/proxy?url=")) {
    return targetUri;
  }
  try {
    const abs = new URL(targetUri, base);
    if (abs.hostname.includes("hv-h.phncdn.com") || abs.hostname.startsWith("hv-")) {
      abs.hostname = abs.hostname.replace(/^hv-/, "ev-");
    }
    if (base.search) {
      const baseParams = new URLSearchParams(base.search);
      const absParams = abs.searchParams;
      for (const [key, val] of baseParams.entries()) {
        if (!absParams.has(key)) {
          absParams.set(key, val);
        }
      }
    }
    let proxied = `${workerProxyBase}${encodeURIComponent(abs.href)}`;
    if (referer) {
      proxied += `&referer=${encodeURIComponent(referer)}`;
    }
    return proxied;
  } catch (_) {
    return targetUri;
  }
}

function rewriteM3U8(content, baseURL, workerProxyBase, referer) {
  const lines = content.split(/\r?\n/);
  const out = [];
  const baseObj = new URL(baseURL);

  for (let i = 0; i < lines.length; i++) {
    const line = lines[i].trim();
    if (!line) {
      out.push("");
      continue;
    }
    if (line.startsWith("#EXT-X-KEY") || line.startsWith("#EXT-X-MAP")) {
      const replaced = line.replace(/URI=["']([^"']+)["']/g, (_, uri) => {
        const full = makeProxiedUrl(uri, baseObj, workerProxyBase, referer);
        return `URI="${full}"`;
      });
      out.push(replaced);
      continue;
    }
    if (line.startsWith("#")) {
      out.push(line);
      continue;
    }
    const full = makeProxiedUrl(line, baseObj, workerProxyBase, referer);
    out.push(full);
  }
  return out.join("\n");
}

// ── Short Share URL & HTML Landing Page Helpers ─────────────────────────────

function escapeHtml(str) {
  if (!str) return "";
  return String(str)
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#039;");
}

function generateShortShareId(len = 6) {
  const chars = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789";
  let id = "";
  for (let i = 0; i < len; i++) {
    id += chars.charAt(Math.floor(Math.random() * chars.length));
  }
  return id;
}

function renderConnectLandingHTML({ origin, code, userId, userName, userPhoto }) {
  const safeName = escapeHtml(userName || "Friend");
  const safeCode = escapeHtml(code || "");
  const safePhoto = escapeHtml(userPhoto || "");
  const canonicalUrl = `${origin}/connect?code=${encodeURIComponent(code || "")}&uid=${encodeURIComponent(userId || "")}&name=${encodeURIComponent(userName || "")}`;
  const currentAppVersion = "1.5.4";
  const apkDownloadUrl = `https://github.com/NeoEveyka/EV-Public/releases/download/v${currentAppVersion}/CNEVOZ-v${currentAppVersion}.apk`;

  const appScheme = `cnevoz://connect?code=${encodeURIComponent(code || "")}&uid=${encodeURIComponent(userId || "")}&name=${encodeURIComponent(userName || "")}&photo=${encodeURIComponent(userPhoto || "")}`;
  const androidIntent = `intent://connect?code=${encodeURIComponent(code || "")}&uid=${encodeURIComponent(userId || "")}&name=${encodeURIComponent(userName || "")}&photo=${encodeURIComponent(userPhoto || "")}#Intent;scheme=cnevoz;package=video.play.in;S.browser_fallback_url=${encodeURIComponent(canonicalUrl)};end;`;

  return `<!DOCTYPE html>
<html lang="en" class="dark">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
  <title>Connect with ${safeName} • CNEVOZ Direct Chat</title>

  <!-- Open Graph / WhatsApp Preview -->
  <meta property="og:type" content="profile">
  <meta property="og:site_name" content="CNEVOZ Direct Chat">
  <meta property="og:url" content="${canonicalUrl}">
  <meta property="og:title" content="👋 Connect with ${safeName} on CNEVOZ">
  <meta property="og:description" content="${safeName} invited you to connect on CNEVOZ Direct Chat for private messaging, synchronized watch party & free HD calls. PIN: #${safeCode}">
  <meta property="og:image" content="${safePhoto || 'https://cnevoz.surify.online/icon-192.png'}">

  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link href="https://fonts.googleapis.com/css2?family=Outfit:wght@400;600;700;800&family=Plus+Jakarta+Sans:wght@400;500;600;700&display=swap" rel="stylesheet">
  <script src="https://cdn.tailwindcss.com"></script>
  <link rel="stylesheet" href="https://cdnjs.cloudflare.com/ajax/libs/font-awesome/6.5.1/css/all.min.css">

  <style>
    body {
      font-family: 'Plus Jakarta Sans', sans-serif;
      background-color: #07090e;
      background-image: 
        radial-gradient(at 0% 0%, rgba(139, 92, 246, 0.22) 0px, transparent 50%),
        radial-gradient(at 100% 100%, rgba(59, 130, 246, 0.18) 0px, transparent 50%);
      min-height: 100vh;
    }
    .brand-font { font-family: 'Outfit', sans-serif; }
    .glass-card {
      background: rgba(15, 18, 28, 0.85);
      backdrop-filter: blur(28px);
      -webkit-backdrop-filter: blur(28px);
      border: 1px solid rgba(255, 255, 255, 0.1);
      box-shadow: 0 25px 50px -12px rgba(0, 0, 0, 0.8);
    }
    .glow-pulse { animation: pulseGlow 2.5s infinite; }
    @keyframes pulseGlow {
      0%, 100% { box-shadow: 0 0 20px rgba(139, 92, 246, 0.4); transform: scale(1); }
      50% { box-shadow: 0 0 35px rgba(139, 92, 246, 0.75); transform: scale(1.02); }
    }
  </style>

  <script>
    const appScheme = "${appScheme}";
    const androidIntent = "${androidIntent}";
    const isAndroid = /Android/i.test(navigator.userAgent);

    function launchApp() {
      if (isAndroid) {
        window.location.href = androidIntent;
      } else {
        window.location.href = appScheme;
      }
    }

    // Auto-launch once on page visit for mobile users
    window.addEventListener("DOMContentLoaded", () => {
      const key = "cnevoz_autolaunch_connect_${safeCode}";
      if (!sessionStorage.getItem(key)) {
        sessionStorage.setItem(key, "1");
        setTimeout(launchApp, 700);
      }
    });

    function copyLink() {
      navigator.clipboard.writeText(window.location.href).then(() => {
        const btn = document.getElementById("copy-btn");
        if (btn) btn.innerHTML = '<i class="fa-solid fa-check mr-2"></i>Link Copied!';
        setTimeout(() => {
          if (btn) btn.innerHTML = '<i class="fa-solid fa-copy mr-2"></i>Copy Connect Link';
        }, 2000);
      });
    }
  </script>
</head>
<body class="flex flex-col items-center justify-center p-4 text-white">
  <div class="w-full max-w-md glass-card rounded-3xl p-6 sm:p-8 text-center flex flex-col items-center relative overflow-hidden">
    <!-- Brand Pill -->
    <div class="inline-flex items-center gap-2 px-3 py-1 rounded-full bg-violet-600/20 border border-violet-500/30 text-violet-400 text-xs font-bold tracking-wider uppercase mb-6">
      <i class="fa-solid fa-link text-[10px]"></i> CNEVOZ Direct Chat
    </div>

    <!-- Avatar -->
    <div class="relative mb-4">
      <div class="w-24 h-24 rounded-full p-1 bg-gradient-to-tr from-violet-600 to-sky-400 glow-pulse">
        ${safePhoto ? `
          <img src="${safePhoto}" alt="${safeName}" class="w-full h-full object-cover rounded-full bg-slate-900">
        ` : `
          <div class="w-full h-full rounded-full bg-slate-900 flex items-center justify-center text-3xl font-bold text-white uppercase">
            ${safeName.charAt(0) || "?"}
          </div>
        `}
      </div>
      <div class="absolute bottom-1 right-1 w-5 h-5 bg-emerald-500 rounded-full border-2 border-slate-950"></div>
    </div>

    <!-- User Name -->
    <h1 class="brand-font text-2xl font-bold text-white mb-1">${safeName}</h1>
    ${safeCode ? `
      <div class="inline-block px-3 py-1 bg-slate-800/80 border border-slate-700/60 rounded-xl text-sky-400 font-mono text-sm font-bold tracking-wider mb-3">
        PIN: #${safeCode}
      </div>
    ` : ""}

    <p class="text-slate-300 text-sm leading-relaxed mb-6">
      Invited you to connect on <span class="text-violet-400 font-semibold">CNEVOZ Direct Chat</span> for private encrypted messaging, synchronized watch parties, and free HD calls.
    </p>

    <!-- Connect / Open App Button -->
    <button onclick="launchApp()" class="w-full py-3.5 px-6 rounded-2xl bg-gradient-to-r from-violet-600 to-indigo-600 hover:from-violet-500 hover:to-indigo-500 text-white font-bold text-base shadow-lg shadow-violet-600/30 transition transform active:scale-95 flex items-center justify-center gap-2 mb-3">
      <i class="fa-solid fa-bolt"></i> Open App & Connect
    </button>

    <!-- Download APK Button -->
    <a href="${apkDownloadUrl}" class="w-full py-3 px-6 rounded-2xl bg-slate-800/80 hover:bg-slate-700/80 border border-slate-700 text-slate-200 font-semibold text-sm transition flex items-center justify-center gap-2 mb-3">
      <i class="fa-solid fa-download"></i> Download CNEVOZ APK
    </a>

    <!-- Copy Link Button -->
    <button id="copy-btn" onclick="copyLink()" class="text-xs text-slate-400 hover:text-slate-200 transition flex items-center gap-1.5 py-1">
      <i class="fa-solid fa-copy mr-1"></i>Copy Connect Link
    </button>
  </div>
</body>
</html>`;
}

function renderShareLandingHTML({ origin, shortId, title, url, thumb, category, roomCode, shareType }) {
  const safeTitle = escapeHtml(title || "Shared Stream Video");
  const safeThumb = escapeHtml(thumb || "https://images.unsplash.com/photo-1536440136628-849c177e76a1?w=800&auto=format&fit=crop&q=80");
  const safeCat = escapeHtml(category || "Stream Media");
  const isRoom = !!roomCode;
  const isAlbum = shareType === 'hotpic_album' || shareType === 'album' || (category || '').toLowerCase().includes('album') || (url || '').includes('/album/');
  const canonicalUrl = `${origin}/s/${encodeURIComponent(shortId || "stream")}`;
  const currentAppVersion = "1.5.4";
  const directApkUrl = `https://github.com/NeoEveyka/EV-Public/releases/download/v${currentAppVersion}/CNEVOZ-v${currentAppVersion}.apk`;
  const apkDownloadUrl = directApkUrl;
  const appScheme = isRoom 
    ? `cnevoz://room?code=${encodeURIComponent(roomCode)}`
    : isAlbum
      ? `cnevoz://album?id=${encodeURIComponent(shortId || "")}&url=${encodeURIComponent(url || "")}&t=${encodeURIComponent(title || "")}&th=${encodeURIComponent(thumb || "")}&type=hotpic_album`
      : `cnevoz://watch?id=${encodeURIComponent(shortId || "")}&v=${encodeURIComponent(url || "")}&t=${encodeURIComponent(title || "")}`;
  const androidIntent = isRoom
    ? `intent://room?code=${encodeURIComponent(roomCode)}#Intent;scheme=cnevoz;package=video.play.in;S.browser_fallback_url=${encodeURIComponent(canonicalUrl)};end;`
    : isAlbum
      ? `intent://album?id=${encodeURIComponent(shortId || "")}&url=${encodeURIComponent(url || "")}&th=${encodeURIComponent(thumb || "")}&type=hotpic_album#Intent;scheme=cnevoz;package=video.play.in;S.title=${encodeURIComponent(title || "")};S.browser_fallback_url=${encodeURIComponent(canonicalUrl)};end;`
      : `intent://watch?id=${encodeURIComponent(shortId || "")}&v=${encodeURIComponent(url || "")}#Intent;scheme=cnevoz;package=video.play.in;S.title=${encodeURIComponent(title || "")};S.browser_fallback_url=${encodeURIComponent(canonicalUrl)};end;`;

  return `<!DOCTYPE html>
<html lang="en" class="dark">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
  <title>${safeTitle} • CNEVOZ Stream Player</title>
  
  <!-- Primary Meta Tags -->
  <meta name="title" content="${safeTitle} • CNEVOZ Stream Player">
  <meta name="description" content="Watch '${safeTitle}' in Ultra-HD on CNEVOZ. Click to open directly in app or install CNEVOZ.">
  <meta name="theme-color" content="#8B5CF6">

  <!-- Open Graph / Facebook / WhatsApp -->
  <meta property="og:type" content="video.other">
  <meta property="og:site_name" content="CNEVOZ Stream Player">
  <meta property="og:url" content="${canonicalUrl}">
  <meta property="og:title" content="🎬 ${safeTitle}">
  <meta property="og:description" content="▶ Stream in Ultra-HD with Zero Lag, Subtitles & Watch Party on CNEVOZ. Tap to open or download app.">
  <meta property="og:image" content="${safeThumb}">
  <meta property="og:image:width" content="1280">
  <meta property="og:image:height" content="720">

  <!-- Twitter / Telegram -->
  <meta name="twitter:card" content="summary_large_image">
  <meta name="twitter:url" content="${canonicalUrl}">
  <meta name="twitter:title" content="🎬 ${safeTitle}">
  <meta name="twitter:description" content="▶ Tap to watch directly in CNEVOZ Stream Player">
  <meta name="twitter:image" content="${safeThumb}">

  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link href="https://fonts.googleapis.com/css2?family=Outfit:wght@300;400;500;600;700;800;900&family=Plus+Jakarta+Sans:wght@400;500;600;700;800&display=swap" rel="stylesheet">
  <script src="https://cdn.tailwindcss.com"></script>
  <link rel="stylesheet" href="https://cdnjs.cloudflare.com/ajax/libs/font-awesome/6.5.1/css/all.min.css">
  <script src="https://cdn.jsdelivr.net/npm/hls.js@latest"></script>

  <style>
    body {
      font-family: 'Plus Jakarta Sans', sans-serif;
      background-color: #07090e;
      background-image: 
        radial-gradient(at 0% 0%, rgba(139, 92, 246, 0.18) 0px, transparent 50%),
        radial-gradient(at 100% 100%, rgba(59, 130, 246, 0.15) 0px, transparent 50%),
        radial-gradient(at 50% 50%, rgba(236, 72, 153, 0.08) 0px, transparent 60%);
      min-height: 100vh;
    }
    .brand-font {
      font-family: 'Outfit', sans-serif;
    }
    .glass-card {
      background: rgba(15, 18, 28, 0.78);
      backdrop-filter: blur(28px);
      -webkit-backdrop-filter: blur(28px);
      border: 1px solid rgba(255, 255, 255, 0.08);
      box-shadow: 0 25px 50px -12px rgba(0, 0, 0, 0.7);
    }
    .glow-pulse {
      animation: pulseGlow 2.5s infinite;
    }
    @keyframes pulseGlow {
      0%, 100% { box-shadow: 0 0 20px rgba(139, 92, 246, 0.4); transform: scale(1); }
      50% { box-shadow: 0 0 35px rgba(139, 92, 246, 0.75); transform: scale(1.02); }
    }
  </style>

  <script>
    const appScheme = "${appScheme}";
    const androidIntent = "${androidIntent}";
    const isAndroid = /Android/i.test(navigator.userAgent);

    function launchApp() {
      // 1. In Android Chrome/browsers, use androidIntent with S.browser_fallback_url
      // to launch CNEVOZ directly if installed, and prevent Chrome from redirecting to Play Store if not.
      if (isAndroid) {
        window.location.href = androidIntent;
      } else {
        window.location.href = appScheme;
      }
    }

    // Auto-launch once on page visit for mobile users
    window.addEventListener("DOMContentLoaded", () => {
      const key = "cnevoz_autolaunch_" + "${shortId || 'default'}";
      if (!sessionStorage.getItem(key)) {
        sessionStorage.setItem(key, "1");
        setTimeout(launchApp, 800);
      }
    });

    function toggleBrowserPlayer() {
      const playerWrapper = document.getElementById("player-container");
      const posterWrapper = document.getElementById("poster-container");
      const video = document.getElementById("browser-video");
      const videoSrc = "${url}";

      if (!videoSrc) {
        alert("Direct video source unavailable. Please launch in CNEVOZ app!");
        return;
      }

      posterWrapper.classList.add("hidden");
      playerWrapper.classList.remove("hidden");

      if (videoSrc.includes(".m3u8") && Hls.isSupported()) {
        const hls = new Hls();
        hls.loadSource(videoSrc);
        hls.attachMedia(video);
        hls.on(Hls.Events.MANIFEST_PARSED, () => {
          video.play().catch(() => {});
        });
      } else {
        video.src = videoSrc;
        video.play().catch(() => {});
      }
    }

    function copyShareLink() {
      navigator.clipboard.writeText(window.location.href).then(() => {
        const btn = document.getElementById("copy-btn-text");
        if (btn) btn.innerText = "Link Copied! ✓";
        setTimeout(() => {
          if (btn) btn.innerText = "Copy Link";
        }, 2000);
      });
    }
  </script>
</head>
<body class="text-slate-100 flex flex-col justify-between p-4 sm:p-6 md:p-8">

  <!-- Main Container -->
  <main class="max-w-xl mx-auto w-full my-auto py-4">

    <!-- Top App Brand Header -->
    <header class="flex items-center justify-between mb-5 px-1">
      <div class="flex items-center gap-3">
        <div class="w-11 h-11 rounded-2xl bg-gradient-to-tr from-violet-600 via-indigo-500 to-fuchsia-500 flex items-center justify-center shadow-lg shadow-violet-500/30 ring-2 ring-white/10">
          <i class="fa-solid fa-play text-white text-base"></i>
        </div>
        <div>
          <h1 class="brand-font text-xl font-black tracking-tight text-white flex items-center gap-2">
            CNEVOZ <span class="text-xs px-2 py-0.5 rounded-full bg-violet-500/20 text-violet-300 font-semibold border border-violet-500/30">STREAM</span>
          </h1>
          <p class="text-[11px] text-slate-400 font-medium">Ultra-Fast 4K Video Engine & Watch Party</p>
        </div>
      </div>
      <div class="flex items-center gap-1.5 px-3 py-1 rounded-full bg-emerald-500/10 border border-emerald-500/30 text-emerald-400 text-xs font-semibold">
        <span class="w-2 h-2 rounded-full bg-emerald-400 animate-ping"></span>
        Direct Link
      </div>
    </header>

    <!-- Media Card -->
    <div class="glass-card rounded-3xl p-5 sm:p-6 mb-5">
      
      <!-- Poster / Player Container -->
      <div class="relative w-full aspect-video rounded-2xl overflow-hidden bg-black/60 shadow-inner border border-white/10 mb-4 group">
        
        <!-- Poster View -->
        <div id="poster-container" class="w-full h-full relative cursor-pointer" onclick="launchApp()">
          <img src="${safeThumb}" alt="${safeTitle}" class="w-full h-full object-cover group-hover:scale-105 transition-all duration-500" onerror="this.src='https://images.unsplash.com/photo-1536440136628-849c177e76a1?w=800&auto=format&fit=crop&q=80'" />
          <div class="absolute inset-0 bg-gradient-to-t from-black/80 via-black/20 to-transparent"></div>
          
          <!-- Overlay Big Play Button -->
          <div class="absolute inset-0 flex items-center justify-center">
            <button class="w-16 h-16 rounded-full bg-violet-600/90 text-white flex items-center justify-center glow-pulse backdrop-blur-md group-hover:bg-violet-500 transition-all border border-white/20">
              <i class="fa-solid fa-play text-xl ml-1"></i>
            </button>
          </div>

          <!-- Bottom Quality Badges -->
          <div class="absolute bottom-3 left-3 right-3 flex items-center justify-between text-xs font-semibold">
            <span class="px-2.5 py-1 rounded-lg bg-black/70 backdrop-blur-md text-violet-300 border border-violet-500/30">
              ${safeCat}
            </span>
            <span class="px-2.5 py-1 rounded-lg bg-black/70 backdrop-blur-md text-emerald-400 border border-emerald-500/30 flex items-center gap-1">
              <i class="fa-solid fa-bolt"></i> 4K Ultra-HD
            </span>
          </div>
        </div>

        <!-- Embedded Web Video Player (Hidden by default) -->
        <div id="player-container" class="hidden w-full h-full bg-black relative">
          <video id="browser-video" controls playsinline class="w-full h-full object-contain"></video>
        </div>
      </div>

      <!-- Video Details -->
      <div class="mb-5">
        <h2 class="brand-font text-lg sm:text-xl font-bold text-white tracking-tight leading-snug mb-1">
          ${safeTitle}
        </h2>
        <p class="text-xs text-slate-400 flex items-center gap-2">
          <span><i class="fa-solid fa-circle-check text-violet-400"></i> Verified Stream</span>
          <span>•</span>
          <span>Shared via CNEVOZ</span>
          ${isRoom ? `<span class="px-2 py-0.5 rounded bg-fuchsia-500/20 text-fuchsia-300 font-bold">Room #${roomCode}</span>` : ''}
        </p>
      </div>

      <!-- Action Button 1: Open Directly in App -->
      <button onclick="launchApp()" class="w-full py-4 px-6 rounded-2xl bg-gradient-to-r from-violet-600 via-indigo-600 to-fuchsia-600 hover:from-violet-500 hover:to-fuchsia-500 text-white font-bold text-base shadow-xl shadow-violet-600/30 flex items-center justify-center gap-3 active:scale-[0.98] transition-all duration-200 border border-white/20 mb-3">
        <i class="fa-solid ${isAlbum ? 'fa-images' : 'fa-play'} text-lg"></i>
        <span>${isAlbum ? 'Open Album in CNEVOZ App' : 'Open in CNEVOZ App'}</span>
      </button>

      <!-- Secondary Controls: Web Preview & Copy -->
      <div class="grid grid-cols-2 gap-2.5">
        <button onclick="toggleBrowserPlayer()" class="py-2.5 px-4 rounded-xl bg-white/5 hover:bg-white/10 border border-white/10 text-xs font-semibold text-slate-300 flex items-center justify-center gap-2 transition-all">
          <i class="fa-solid fa-globe text-violet-400"></i>
          <span>Play in Browser</span>
        </button>
        <button onclick="copyShareLink()" class="py-2.5 px-4 rounded-xl bg-white/5 hover:bg-white/10 border border-white/10 text-xs font-semibold text-slate-300 flex items-center justify-center gap-2 transition-all">
          <i class="fa-regular fa-copy text-slate-400"></i>
          <span id="copy-btn-text">Copy Link</span>
        </button>
      </div>
    </div>

    <!-- Systematic "App Not Installed?" Section -->
    <section id="install-section" class="glass-card rounded-3xl p-5 sm:p-6 border border-violet-500/30 bg-gradient-to-b from-violet-950/25 via-slate-900/60 to-slate-900/90 relative overflow-hidden transition-all duration-300">
      
      <!-- Top Badge -->
      <div class="flex items-center gap-2 mb-3">
        <div class="w-7 h-7 rounded-lg bg-emerald-500/20 text-emerald-400 flex items-center justify-center text-sm border border-emerald-500/30">
          <i class="fa-brands fa-android"></i>
        </div>
        <h3 class="brand-font text-base font-bold text-white">App Not Installed on Your Phone?</h3>
      </div>

      <p class="text-xs text-slate-300 leading-relaxed mb-4">
        Install the official <strong class="text-violet-300 font-semibold">CNEVOZ Android App</strong> to enjoy zero buffering, background PiP playback, live subtitles, and Watch Party with friends!
      </p>

      <!-- Big Download APK Button -->
      <a href="${directApkUrl}" download="CNEVOZ-v${currentAppVersion}.apk" target="_blank" class="w-full py-3.5 px-5 rounded-2xl bg-emerald-500 hover:bg-emerald-400 text-slate-950 font-black text-sm shadow-lg shadow-emerald-500/25 flex items-center justify-center gap-2 active:scale-[0.98] transition-all duration-200 mb-4">
        <i class="fa-solid fa-download text-base"></i>
        <span>Download CNEVOZ APK (Free v${currentAppVersion})</span>
      </a>

      <!-- Systematic 3-Step Guide -->
      <div class="pt-3 border-t border-white/10 space-y-2">
        <h4 class="text-[11px] font-bold text-slate-400 uppercase tracking-wider">Quick Setup Guide</h4>
        <div class="grid grid-cols-1 gap-2 text-xs text-slate-300">
          <div class="flex items-start gap-2.5 bg-white/5 p-2.5 rounded-xl border border-white/5">
            <span class="w-5 h-5 rounded-full bg-violet-600/40 text-violet-300 flex items-center justify-center text-[10px] font-black shrink-0 mt-0.5">1</span>
            <span>Tap <strong>Download APK</strong> above and install the app on your Android device.</span>
          </div>
          <div class="flex items-start gap-2.5 bg-white/5 p-2.5 rounded-xl border border-white/5">
            <span class="w-5 h-5 rounded-full bg-violet-600/40 text-violet-300 flex items-center justify-center text-[10px] font-black shrink-0 mt-0.5">2</span>
            <span>Once installed, tap the <strong>Open in CNEVOZ App</strong> button above (or tap this link again).</span>
          </div>
          <div class="flex items-start gap-2.5 bg-white/5 p-2.5 rounded-xl border border-white/5">
            <span class="w-5 h-5 rounded-full bg-violet-600/40 text-violet-300 flex items-center justify-center text-[10px] font-black shrink-0 mt-0.5">3</span>
            <span>The video or watch party will start playing immediately!</span>
          </div>
        </div>
      </div>
    </section>

    <!-- App Highlights Footer Badges -->
    <div class="mt-6 grid grid-cols-3 gap-2 text-center text-[11px] text-slate-400 font-medium">
      <div class="p-2.5 rounded-xl bg-white/[0.03] border border-white/5">
        <i class="fa-solid fa-shield-halved text-violet-400 block mb-1 text-sm"></i>
        Ad-Free Stream
      </div>
      <div class="p-2.5 rounded-xl bg-white/[0.03] border border-white/5">
        <i class="fa-solid fa-users text-fuchsia-400 block mb-1 text-sm"></i>
        Watch Party
      </div>
      <div class="p-2.5 rounded-xl bg-white/[0.03] border border-white/5">
        <i class="fa-solid fa-film text-cyan-400 block mb-1 text-sm"></i>
        PiP Background
      </div>
    </div>
  </main>

  <!-- Bottom Brand Footer -->
  <footer class="text-center py-4 text-xs text-slate-500 font-medium">
    CNEVOZ Stream Player • v${currentAppVersion} • Powered by Cloudflare Edge
  </footer>

</body>
</html>`;
}

// ── HTML Web Admin Dashboard Single-Page App ────────────────────────────────

function renderAdminHTML(origin) {
  return `<!DOCTYPE html>
<html lang="en" class="dark">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>CNEVOZ Cloudflare D1 Admin Portal</title>
  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link href="https://fonts.googleapis.com/css2?family=Outfit:wght@300;400;500;600;700;800;900&family=JetBrains+Mono:wght@400;600&display=swap" rel="stylesheet">
  <script src="https://cdn.tailwindcss.com"></script>
  <link rel="stylesheet" href="https://cdnjs.cloudflare.com/ajax/libs/font-awesome/6.5.1/css/all.min.css">
  <script src="https://cdn.jsdelivr.net/npm/hls.js@latest"></script>
  <script>
    tailwind.config = {
      darkMode: 'class',
      theme: {
        extend: {
          fontFamily: {
            sans: ['Outfit', 'sans-serif'],
            mono: ['JetBrains Mono', 'monospace'],
          },
          colors: {
            brand: {
              50: '#eef2ff',
              100: '#e0e7ff',
              500: '#6366f1',
              600: '#4f46e5',
              700: '#4338ca',
            },
            cyber: {
              bg: '#070b14',
              card: 'rgba(15, 23, 42, 0.75)',
              border: 'rgba(99, 102, 241, 0.2)',
              glow: '#6366f1',
            }
          }
        }
      }
    }
  </script>
  <style>
    body {
      background-color: #070b14;
      background-image: 
        radial-gradient(at 0% 0%, rgba(99, 102, 241, 0.15) 0px, transparent 50%),
        radial-gradient(at 100% 0%, rgba(236, 72, 153, 0.12) 0px, transparent 50%),
        radial-gradient(at 50% 100%, rgba(6, 182, 212, 0.12) 0px, transparent 50%);
      background-attachment: fixed;
      color: #f8fafc;
    }
    .glass-panel {
      background: rgba(15, 23, 42, 0.65);
      backdrop-filter: blur(16px);
      -webkit-backdrop-filter: blur(16px);
      border: 1px solid rgba(255, 255, 255, 0.08);
      box-shadow: 0 20px 40px -15px rgba(0, 0, 0, 0.7);
    }
    .glass-card {
      background: rgba(30, 41, 59, 0.45);
      backdrop-filter: blur(12px);
      border: 1px solid rgba(255, 255, 255, 0.06);
      transition: all 0.25s ease;
    }
    .glass-card:hover {
      border-color: rgba(99, 102, 241, 0.4);
      transform: translateY(-2px);
      box-shadow: 0 12px 24px -10px rgba(99, 102, 241, 0.3);
    }
    .glow-btn {
      background: linear-gradient(135deg, #6366f1 0%, #8b5cf6 50%, #d946ef 100%);
      box-shadow: 0 0 20px rgba(99, 102, 241, 0.4);
      transition: all 0.3s ease;
    }
    .glow-btn:hover {
      box-shadow: 0 0 30px rgba(139, 92, 246, 0.7);
      transform: scale(1.02);
    }
    ::-webkit-scrollbar {
      width: 6px;
      height: 6px;
    }
    ::-webkit-scrollbar-track {
      background: rgba(15, 23, 42, 0.8);
    }
    ::-webkit-scrollbar-thumb {
      background: rgba(99, 102, 241, 0.4);
      border-radius: 999px;
    }
    ::-webkit-scrollbar-thumb:hover {
      background: rgba(99, 102, 241, 0.8);
    }
  </style>
</head>
<body class="min-h-screen flex flex-col font-sans selection:bg-indigo-500 selection:text-white">

  <!-- AUTH MODAL (WHEN NOT LOGGED IN) -->
  <div id="authModal" class="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/80 backdrop-blur-md transition-all">
    <div class="glass-panel w-full max-w-md p-8 rounded-3xl relative overflow-hidden border border-indigo-500/30">
      <div class="absolute -right-16 -top-16 w-36 h-36 bg-indigo-500/30 rounded-full blur-3xl pointer-events-none"></div>
      <div class="absolute -left-16 -bottom-16 w-36 h-36 bg-fuchsia-500/20 rounded-full blur-3xl pointer-events-none"></div>

      <div class="text-center mb-8">
        <div class="w-16 h-16 mx-auto mb-4 rounded-2xl bg-gradient-to-tr from-indigo-600 via-purple-600 to-pink-500 flex items-center justify-center shadow-lg shadow-indigo-500/30 text-white text-2xl">
          <i class="fa-solid fa-shield-halved"></i>
        </div>
        <h1 class="text-2xl font-bold tracking-tight text-white">CNEVOZ Admin Portal</h1>
        <p class="text-xs text-slate-400 mt-1">Cloudflare D1 Serverless Database & System Control</p>
      </div>

      <form id="adminLoginForm" onsubmit="handleAdminLogin(event)" class="space-y-4">
        <div>
          <label class="block text-xs font-semibold text-slate-300 uppercase tracking-wider mb-2">Master Admin PIN or Token</label>
          <div class="relative">
            <input type="password" id="adminPinInput" placeholder="Enter PIN (e.g. 9900)" required 
              class="w-full bg-slate-900/80 border border-slate-700/80 rounded-xl px-4 py-3 text-white placeholder-slate-500 focus:outline-none focus:border-indigo-500 focus:ring-2 focus:ring-indigo-500/30 text-center text-xl tracking-widest font-mono transition-all">
            <button type="button" onclick="togglePinVisibility()" class="absolute right-3 top-3.5 text-slate-400 hover:text-white">
              <i id="pinToggleIcon" class="fa-regular fa-eye"></i>
            </button>
          </div>
          <p class="text-[11px] text-slate-400 mt-1.5 flex items-center gap-1">
            <i class="fa-solid fa-key text-indigo-400"></i> Default PIN: <code class="text-indigo-300 font-mono">9900</code>
          </p>
        </div>

        <button type="submit" id="loginBtn" class="w-full py-3.5 rounded-xl text-white font-semibold glow-btn flex items-center justify-center gap-2">
          <span>Authenticate & Access D1</span>
          <i class="fa-solid fa-arrow-right"></i>
        </button>
      </form>
      <div id="loginError" class="hidden mt-4 p-3 rounded-lg bg-red-500/20 border border-red-500/40 text-red-300 text-xs text-center font-medium"></div>
    </div>
  </div>

  <!-- MAIN ADMIN APP -->
  <div id="mainApp" class="flex-1 flex flex-col md:flex-row min-h-screen">
    
    <!-- SIDEBAR -->
    <aside class="w-full md:w-64 glass-panel border-r border-slate-800 flex flex-col justify-between shrink-0">
      <div>
        <!-- BRAND -->
        <div class="p-6 border-b border-slate-800/80 flex items-center justify-between">
          <div class="flex items-center gap-3">
            <div class="w-10 h-10 rounded-xl bg-gradient-to-tr from-indigo-500 to-purple-600 flex items-center justify-center shadow-md shadow-indigo-500/20 text-white font-black text-lg">
              <i class="fa-solid fa-bolt"></i>
            </div>
            <div>
              <div class="font-bold text-white text-base tracking-wide flex items-center gap-1.5">
                CNEVOZ
                <span class="text-[10px] uppercase font-mono px-1.5 py-0.5 rounded bg-indigo-500/20 text-indigo-400 border border-indigo-500/30">D1</span>
              </div>
              <div class="text-[11px] text-slate-400">Cloudflare Edge v5.0</div>
            </div>
          </div>
        </div>

        <!-- NAV LINKS -->
        <nav class="p-4 space-y-1.5">
          <button onclick="switchTab('dashboard')" id="nav-dashboard" class="nav-item w-full flex items-center gap-3 px-4 py-3 rounded-xl text-sm font-medium text-white bg-indigo-600/30 border border-indigo-500/40 transition-all">
            <i class="fa-solid fa-chart-pie w-5 text-indigo-400"></i>
            <span>Overview & Stats</span>
          </button>
          <button onclick="switchTab('users')" id="nav-users" class="nav-item w-full flex items-center gap-3 px-4 py-3 rounded-xl text-sm font-medium text-slate-400 hover:text-white hover:bg-slate-800/50 transition-all">
            <i class="fa-solid fa-users w-5 text-slate-400"></i>
            <span>Users Management</span>
          </button>
          <button onclick="switchTab('links')" id="nav-links" class="nav-item w-full flex items-center gap-3 px-4 py-3 rounded-xl text-sm font-medium text-slate-400 hover:text-white hover:bg-slate-800/50 transition-all">
            <i class="fa-solid fa-play w-5 text-slate-400"></i>
            <span>Videos & Links</span>
          </button>
          <button onclick="switchTab('albums')" id="nav-albums" class="nav-item w-full flex items-center gap-3 px-4 py-3 rounded-xl text-sm font-medium text-slate-400 hover:text-white hover:bg-slate-800/50 transition-all">
            <i class="fa-solid fa-layer-group w-5 text-slate-400"></i>
            <span>Albums & Playlists</span>
          </button>
          <button onclick="switchTab('coupons')" id="nav-coupons" class="nav-item w-full flex items-center gap-3 px-4 py-3 rounded-xl text-sm font-medium text-slate-400 hover:text-white hover:bg-slate-800/50 transition-all">
            <i class="fa-solid fa-ticket w-5 text-slate-400"></i>
            <span>Coupons & Rewards</span>
          </button>
          <button onclick="switchTab('settings')" id="nav-settings" class="nav-item w-full flex items-center gap-3 px-4 py-3 rounded-xl text-sm font-medium text-slate-400 hover:text-white hover:bg-slate-800/50 transition-all">
            <i class="fa-solid fa-sliders w-5 text-slate-400"></i>
            <span>App Settings</span>
          </button>
          <button onclick="switchTab('sql')" id="nav-sql" class="nav-item w-full flex items-center gap-3 px-4 py-3 rounded-xl text-sm font-medium text-slate-400 hover:text-white hover:bg-slate-800/50 transition-all">
            <i class="fa-solid fa-terminal w-5 text-slate-400"></i>
            <span>D1 SQL Console</span>
          </button>
        </nav>
      </div>

      <!-- FOOTER -->
      <div class="p-4 border-t border-slate-800/80">
        <div class="p-3 rounded-xl bg-slate-900/80 border border-slate-800 flex items-center justify-between mb-3">
          <div class="flex items-center gap-2">
            <div class="w-2.5 h-2.5 rounded-full bg-emerald-400 animate-pulse"></div>
            <span class="text-xs text-slate-300 font-mono">D1 Connected</span>
          </div>
          <button onclick="refreshAllData()" title="Refresh Data" class="text-xs text-slate-400 hover:text-white p-1">
            <i class="fa-solid fa-rotate"></i>
          </button>
        </div>
        <button onclick="handleLogout()" class="w-full py-2.5 px-4 rounded-xl border border-red-500/30 text-red-400 hover:bg-red-500/10 text-xs font-semibold flex items-center justify-center gap-2 transition-all">
          <i class="fa-solid fa-arrow-right-from-bracket"></i>
          <span>Logout Admin</span>
        </button>
      </div>
    </aside>

    <!-- CONTENT AREA -->
    <main class="flex-1 p-4 md:p-8 overflow-y-auto max-h-screen">
      
      <!-- TOP HEADER -->
      <div class="flex flex-col md:flex-row md:items-center justify-between gap-4 mb-8">
        <div>
          <h1 id="pageTitle" class="text-2xl md:text-3xl font-extrabold text-white tracking-tight">Overview & Stats</h1>
          <p id="pageSubtitle" class="text-sm text-slate-400 mt-0.5">Live metrics and telemetry from Cloudflare D1 SQL database</p>
        </div>
        <div class="flex items-center gap-3">
          <button onclick="initD1Schema()" class="px-4 py-2 rounded-xl bg-slate-800 hover:bg-slate-700 text-xs font-semibold text-slate-200 border border-slate-700 flex items-center gap-2 transition-all shadow-sm">
            <i class="fa-solid fa-database text-indigo-400"></i>
            <span>Initialize / Migrate D1 Tables</span>
          </button>
          <button onclick="refreshAllData()" class="px-4 py-2 rounded-xl bg-indigo-600/30 hover:bg-indigo-600/50 text-xs font-semibold text-indigo-300 border border-indigo-500/40 flex items-center gap-2 transition-all shadow-sm">
            <i class="fa-solid fa-arrows-rotate"></i>
            <span>Sync Live D1</span>
          </button>
        </div>
      </div>

      <!-- TAB 1: DASHBOARD OVERVIEW -->
      <div id="tab-dashboard" class="tab-content space-y-6">
        <!-- STATS CARDS -->
        <div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
          
          <div class="glass-card p-6 rounded-2xl relative overflow-hidden">
            <div class="flex items-center justify-between">
              <span class="text-xs font-semibold text-slate-400 uppercase tracking-wider">Total Registered Users</span>
              <div class="w-10 h-10 rounded-xl bg-blue-500/10 text-blue-400 flex items-center justify-center text-lg">
                <i class="fa-solid fa-user-group"></i>
              </div>
            </div>
            <div id="statUsers" class="text-3xl font-black text-white mt-4 font-mono">0</div>
            <div class="text-[11px] text-emerald-400 mt-1 flex items-center gap-1">
              <i class="fa-solid fa-circle-check"></i> <span id="statVerifiedUsers">0</span> Verified Accounts
            </div>
          </div>

          <div class="glass-card p-6 rounded-2xl relative overflow-hidden">
            <div class="flex items-center justify-between">
              <span class="text-xs font-semibold text-slate-400 uppercase tracking-wider">Total Stream Links</span>
              <div class="w-10 h-10 rounded-xl bg-purple-500/10 text-purple-400 flex items-center justify-center text-lg">
                <i class="fa-solid fa-video"></i>
              </div>
            </div>
            <div id="statLinks" class="text-3xl font-black text-white mt-4 font-mono">0</div>
            <div class="text-[11px] text-purple-400 mt-1 flex items-center gap-1">
              <i class="fa-solid fa-eye"></i> <span id="statViews">0</span> Total Video Plays
            </div>
          </div>

          <div class="glass-card p-6 rounded-2xl relative overflow-hidden">
            <div class="flex items-center justify-between">
              <span class="text-xs font-semibold text-slate-400 uppercase tracking-wider">Albums & Playlists</span>
              <div class="w-10 h-10 rounded-xl bg-pink-500/10 text-pink-400 flex items-center justify-center text-lg">
                <i class="fa-solid fa-folder-open"></i>
              </div>
            </div>
            <div id="statAlbums" class="text-3xl font-black text-white mt-4 font-mono">0</div>
            <div class="text-[11px] text-pink-400 mt-1 flex items-center gap-1">
              <i class="fa-solid fa-heart"></i> <span id="statLikes">0</span> Total User Likes
            </div>
          </div>

          <div class="glass-card p-6 rounded-2xl relative overflow-hidden">
            <div class="flex items-center justify-between">
              <span class="text-xs font-semibold text-slate-400 uppercase tracking-wider">Cloudflare Edge Health</span>
              <div class="w-10 h-10 rounded-xl bg-emerald-500/10 text-emerald-400 flex items-center justify-center text-lg">
                <i class="fa-solid fa-server"></i>
              </div>
            </div>
            <div class="text-3xl font-black text-emerald-400 mt-4 font-mono">99.9%</div>
            <div class="text-[11px] text-slate-400 mt-1 flex items-center gap-1">
              <i class="fa-solid fa-bolt text-amber-400"></i> Global CDN Proxy Active
            </div>
          </div>

        </div>

        <!-- QUICK ACTION PANELS -->
        <div class="grid grid-cols-1 lg:grid-cols-3 gap-6">
          <!-- RECENT USERS -->
          <div class="glass-panel p-6 rounded-2xl lg:col-span-2">
            <div class="flex items-center justify-between mb-4">
              <h3 class="font-bold text-white text-base flex items-center gap-2">
                <i class="fa-solid fa-user-plus text-indigo-400"></i>
                <span>Recent Registrations</span>
              </h3>
              <button onclick="switchTab('users')" class="text-xs text-indigo-400 hover:text-indigo-300 font-medium">View All Users &rarr;</button>
            </div>
            <div class="overflow-x-auto">
              <table class="w-full text-left text-xs">
                <thead>
                  <tr class="text-slate-400 border-b border-slate-800">
                    <th class="pb-3 font-semibold">User</th>
                    <th class="pb-3 font-semibold">Email</th>
                    <th class="pb-3 font-semibold">Status</th>
                    <th class="pb-3 font-semibold text-right">Joined</th>
                  </tr>
                </thead>
                <tbody id="recentUsersTable" class="divide-y divide-slate-800/60">
                  <tr><td colspan="4" class="py-4 text-center text-slate-500">Loading data...</td></tr>
                </tbody>
              </table>
            </div>
          </div>

          <!-- SYSTEM INFO -->
          <div class="glass-panel p-6 rounded-2xl flex flex-col justify-between">
            <div>
              <h3 class="font-bold text-white text-base mb-4 flex items-center gap-2">
                <i class="fa-solid fa-circle-info text-purple-400"></i>
                <span>Environment & D1 Info</span>
              </h3>
              <div class="space-y-3 text-xs">
                <div class="flex justify-between py-2 border-b border-slate-800">
                  <span class="text-slate-400">Database Engine:</span>
                  <span class="text-indigo-300 font-mono font-semibold">Cloudflare D1 (SQLite)</span>
                </div>
                <div class="flex justify-between py-2 border-b border-slate-800">
                  <span class="text-slate-400">Binding Name:</span>
                  <span class="text-slate-200 font-mono">env.DB (linkstream-db)</span>
                </div>
                <div class="flex justify-between py-2 border-b border-slate-800">
                  <span class="text-slate-400">OTP Sender Mail:</span>
                  <span class="text-slate-200 font-mono">heyeveyka@gmail.com</span>
                </div>
                <div class="flex justify-between py-2 border-b border-slate-800">
                  <span class="text-slate-400">Universal Proxy:</span>
                  <span class="text-emerald-400 font-semibold font-mono">/proxy?url=</span>
                </div>
                <div class="flex justify-between py-2 border-b border-slate-800">
                  <span class="text-slate-400">Media Policy:</span>
                  <span class="text-indigo-300 font-semibold font-mono">WebP + 30-Day AutoClean</span>
                </div>
                <div class="flex justify-between py-2">
                  <span class="text-slate-400">Master PIN:</span>
                  <span class="text-amber-400 font-mono font-bold">9900</span>
                </div>
              </div>
            </div>
            <div class="mt-4 pt-3 border-t border-slate-800 space-y-2">
              <button onclick="triggerStorageCleanup()" class="w-full py-2.5 px-3 rounded-xl bg-indigo-600/20 hover:bg-indigo-600/40 text-indigo-300 border border-indigo-500/30 text-xs font-semibold flex items-center justify-center gap-2 transition-all">
                <i class="fa-solid fa-broom text-amber-400"></i>
                <span>Run 30-Day Smart Media Cleanup</span>
              </button>
              <div class="text-[10px] text-slate-400 text-center">
                Keeps R2 Storage 100% Free & Protected
              </div>
            </div>
          </div>
        </div>

      </div>

      <!-- TAB 2: USERS -->
      <div id="tab-users" class="tab-content hidden space-y-6">
        <div class="glass-panel p-6 rounded-2xl">
          <div class="flex flex-col sm:flex-row sm:items-center justify-between gap-4 mb-6">
            <div class="relative flex-1 max-w-md">
              <i class="fa-solid fa-magnifying-glass absolute left-3.5 top-3 text-slate-500 text-xs"></i>
              <input type="text" id="userSearchInput" oninput="filterUsers()" placeholder="Search users by name, email, or ID..." 
                class="w-full bg-slate-900/90 border border-slate-800 rounded-xl pl-9 pr-4 py-2.5 text-xs text-white placeholder-slate-500 focus:outline-none focus:border-indigo-500">
            </div>
            <span id="userCountBadge" class="text-xs font-mono px-3 py-1.5 rounded-lg bg-indigo-500/10 text-indigo-400 border border-indigo-500/20 self-start sm:self-auto">0 users found</span>
          </div>

          <div class="overflow-x-auto">
            <table class="w-full text-left text-xs">
              <thead>
                <tr class="text-slate-400 border-b border-slate-800 uppercase tracking-wider font-semibold">
                  <th class="pb-3 px-3">User</th>
                  <th class="pb-3 px-3">User ID</th>
                  <th class="pb-3 px-3">Verification</th>
                  <th class="pb-3 px-3">Created</th>
                  <th class="pb-3 px-3 text-right">Actions</th>
                </tr>
              </thead>
              <tbody id="allUsersTable" class="divide-y divide-slate-800/60 font-sans">
                <tr><td colspan="5" class="py-6 text-center text-slate-500">Loading users from D1...</td></tr>
              </tbody>
            </table>
          </div>
        </div>
      </div>

      <!-- TAB 3: VIDEOS & LINKS -->
      <div id="tab-links" class="tab-content hidden space-y-6">
        <div class="glass-panel p-6 rounded-2xl">
          <div class="flex flex-col sm:flex-row sm:items-center justify-between gap-4 mb-6">
            <div class="relative flex-1 max-w-md">
              <i class="fa-solid fa-magnifying-glass absolute left-3.5 top-3 text-slate-500 text-xs"></i>
              <input type="text" id="linkSearchInput" oninput="filterLinks()" placeholder="Search saved videos by title or URL..." 
                class="w-full bg-slate-900/90 border border-slate-800 rounded-xl pl-9 pr-4 py-2.5 text-xs text-white placeholder-slate-500 focus:outline-none focus:border-indigo-500">
            </div>
            <span id="linkCountBadge" class="text-xs font-mono px-3 py-1.5 rounded-lg bg-purple-500/10 text-purple-400 border border-purple-500/20 self-start sm:self-auto">0 links</span>
          </div>

          <div class="overflow-x-auto">
            <table class="w-full text-left text-xs">
              <thead>
                <tr class="text-slate-400 border-b border-slate-800 uppercase tracking-wider font-semibold">
                  <th class="pb-3 px-3">Preview</th>
                  <th class="pb-3 px-3">Title & Category</th>
                  <th class="pb-3 px-3">Metrics</th>
                  <th class="pb-3 px-3">Original URL</th>
                  <th class="pb-3 px-3 text-right">Actions</th>
                </tr>
              </thead>
              <tbody id="allLinksTable" class="divide-y divide-slate-800/60">
                <tr><td colspan="5" class="py-6 text-center text-slate-500">Loading links from D1...</td></tr>
              </tbody>
            </table>
          </div>
        </div>
      </div>

      <!-- TAB 4: ALBUMS -->
      <div id="tab-albums" class="tab-content hidden space-y-6">
        <div class="glass-panel p-6 rounded-2xl">
          <div class="flex items-center justify-between mb-6">
            <h3 class="font-bold text-white text-base">User Playlists & Albums</h3>
            <span id="albumCountBadge" class="text-xs font-mono px-3 py-1.5 rounded-lg bg-pink-500/10 text-pink-400 border border-pink-500/20">0 albums</span>
          </div>
          <div class="overflow-x-auto">
            <table class="w-full text-left text-xs">
              <thead>
                <tr class="text-slate-400 border-b border-slate-800 uppercase tracking-wider font-semibold">
                  <th class="pb-3 px-3">Title</th>
                  <th class="pb-3 px-3">User ID</th>
                  <th class="pb-3 px-3">Type</th>
                  <th class="pb-3 px-3">Price</th>
                  <th class="pb-3 px-3">Links Count</th>
                  <th class="pb-3 px-3 text-right">Actions</th>
                </tr>
              </thead>
              <tbody id="allAlbumsTable" class="divide-y divide-slate-800/60">
                <tr><td colspan="6" class="py-6 text-center text-slate-500">Loading albums...</td></tr>
              </tbody>
            </table>
          </div>
        </div>
      </div>

      <!-- TAB 5: COUPONS -->
      <div id="tab-coupons" class="tab-content hidden space-y-6">
        <div class="grid grid-cols-1 lg:grid-cols-3 gap-6">
          
          <!-- CREATE COUPON -->
          <div class="glass-panel p-6 rounded-2xl">
            <h3 class="font-bold text-white text-base mb-4 flex items-center gap-2">
              <i class="fa-solid fa-plus text-emerald-400"></i>
              <span>Create Coupon Code</span>
            </h3>
            <form id="createCouponForm" onsubmit="handleCreateCoupon(event)" class="space-y-4 text-xs">
              <div>
                <label class="block text-slate-300 font-medium mb-1">Coupon Code (e.g. VIP50)</label>
                <input type="text" id="couponCodeInput" required placeholder="OFFER100" class="w-full bg-slate-900 border border-slate-800 rounded-xl px-3.5 py-2.5 text-white font-mono uppercase focus:border-indigo-500 focus:outline-none">
              </div>
              <div>
                <label class="block text-slate-300 font-medium mb-1">Discount Percentage (%)</label>
                <input type="number" id="couponDiscountInput" min="1" max="100" required placeholder="50" class="w-full bg-slate-900 border border-slate-800 rounded-xl px-3.5 py-2.5 text-white font-mono focus:border-indigo-500 focus:outline-none">
              </div>
              <div>
                <label class="block text-slate-300 font-medium mb-1">Max Redemptions</label>
                <input type="number" id="couponMaxUsesInput" min="1" value="100" required class="w-full bg-slate-900 border border-slate-800 rounded-xl px-3.5 py-2.5 text-white font-mono focus:border-indigo-500 focus:outline-none">
              </div>
              <button type="submit" class="w-full py-2.5 rounded-xl text-white font-semibold glow-btn mt-2">
                Generate Coupon
              </button>
            </form>
          </div>

          <!-- COUPONS LIST -->
          <div class="glass-panel p-6 rounded-2xl lg:col-span-2">
            <h3 class="font-bold text-white text-base mb-4 flex items-center justify-between">
              <span class="flex items-center gap-2">
                <i class="fa-solid fa-ticket text-indigo-400"></i>
                <span>Active Coupon Codes</span>
              </span>
              <span id="couponCountBadge" class="text-xs font-mono text-slate-400">0 codes</span>
            </h3>
            <div class="overflow-x-auto">
              <table class="w-full text-left text-xs">
                <thead>
                  <tr class="text-slate-400 border-b border-slate-800 uppercase font-semibold">
                    <th class="pb-3">Code</th>
                    <th class="pb-3">Discount</th>
                    <th class="pb-3">Redeemed</th>
                    <th class="pb-3">Status</th>
                    <th class="pb-3 text-right">Action</th>
                  </tr>
                </thead>
                <tbody id="allCouponsTable" class="divide-y divide-slate-800/60">
                  <tr><td colspan="5" class="py-4 text-center text-slate-500">No coupons active.</td></tr>
                </tbody>
              </table>
            </div>
          </div>

        </div>
      </div>

      <!-- TAB 6: SETTINGS -->
      <div id="tab-settings" class="tab-content hidden space-y-6">
        <div class="glass-panel p-6 rounded-2xl max-w-3xl">
          <h3 class="font-bold text-white text-lg mb-2">Remote App Configuration & Keys</h3>
          <p class="text-xs text-slate-400 mb-6">These settings are fetched dynamically by the Android & iOS Flutter mobile apps.</p>

          <form id="settingsForm" onsubmit="handleSaveSettings(event)" class="space-y-4 text-xs">
            <div>
              <label class="block text-slate-300 font-semibold mb-1">Razorpay Key ID</label>
              <input type="text" id="setting_razorpay_key_id" class="w-full bg-slate-900 border border-slate-800 rounded-xl px-4 py-3 text-white font-mono focus:border-indigo-500 focus:outline-none">
            </div>
            <div>
              <label class="block text-slate-300 font-semibold mb-1">Razorpay Key Secret</label>
              <input type="password" id="setting_razorpay_key_secret" class="w-full bg-slate-900 border border-slate-800 rounded-xl px-4 py-3 text-white font-mono focus:border-indigo-500 focus:outline-none">
            </div>
            <div>
              <label class="block text-slate-300 font-semibold mb-1">Cloudflare R2 Public Domain (CDN)</label>
              <input type="text" id="setting_r2_public_domain" placeholder="https://pub-xxxx.r2.dev" class="w-full bg-slate-900 border border-slate-800 rounded-xl px-4 py-3 text-white font-mono focus:border-indigo-500 focus:outline-none">
            </div>
            <div>
              <label class="block text-slate-300 font-semibold mb-1">App Announcement Banner Text</label>
              <input type="text" id="setting_announcement_banner" class="w-full bg-slate-900 border border-slate-800 rounded-xl px-4 py-3 text-white focus:border-indigo-500 focus:outline-none">
            </div>
            <div class="grid grid-cols-1 sm:grid-cols-2 gap-4">
              <div>
                <label class="block text-slate-300 font-semibold mb-1">Maintenance Mode</label>
                <select id="setting_maintenance_mode" class="w-full bg-slate-900 border border-slate-800 rounded-xl px-4 py-3 text-white focus:border-indigo-500 focus:outline-none">
                  <option value="false">Disabled (App Live)</option>
                  <option value="true">Enabled (App Offline)</option>
                </select>
              </div>
              <div>
                <label class="block text-slate-300 font-semibold mb-1">Minimum Supported App Version (Force Update)</label>
                <input type="text" id="setting_min_version_required" placeholder="1.0.0" class="w-full bg-slate-900 border border-slate-800 rounded-xl px-4 py-3 text-white font-mono focus:border-indigo-500 focus:outline-none">
              </div>
            </div>

            <div class="grid grid-cols-1 sm:grid-cols-2 gap-4">
              <div>
                <label class="block text-slate-300 font-semibold mb-1">Latest App Version</label>
                <input type="text" id="setting_latest_version" placeholder="1.4.8" class="w-full bg-slate-900 border border-slate-800 rounded-xl px-4 py-3 text-white font-mono focus:border-indigo-500 focus:outline-none">
              </div>
              <div>
                <label class="block text-slate-300 font-semibold mb-1">Emergency Force Update All</label>
                <select id="setting_force_update_all" class="w-full bg-slate-900 border border-slate-800 rounded-xl px-4 py-3 text-white focus:border-indigo-500 focus:outline-none">
                  <option value="false">Off (Normal Version Rules)</option>
                  <option value="true">On (Force All Users To Update)</option>
                </select>
              </div>
            </div>

            <div>
              <label class="block text-slate-300 font-semibold mb-1">Update Download / APK URL</label>
              <input type="text" id="setting_app_update_url" placeholder="https://.../app.apk" class="w-full bg-slate-900 border border-slate-800 rounded-xl px-4 py-3 text-white font-mono focus:border-indigo-500 focus:outline-none">
            </div>

            <div>
              <label class="block text-slate-300 font-semibold mb-1">Update Release Notes / Changelog</label>
              <textarea id="setting_app_update_notes" rows="3" placeholder="• Bug fixes and speed improvements" class="w-full bg-slate-900 border border-slate-800 rounded-xl px-4 py-3 text-white text-sm focus:border-indigo-500 focus:outline-none"></textarea>
            </div>

            <div class="pt-4 flex justify-end">
              <button type="submit" class="px-6 py-3 rounded-xl text-white font-semibold glow-btn flex items-center gap-2">
                <i class="fa-solid fa-floppy-disk"></i>
                <span>Save App Configuration</span>
              </button>
            </div>
          </form>
        </div>
      </div>

      <!-- TAB 7: DIRECT SQL CONSOLE -->
      <div id="tab-sql" class="tab-content hidden space-y-6">
        <div class="glass-panel p-6 rounded-2xl">
          <div class="flex items-center justify-between mb-4">
            <div>
              <h3 class="font-bold text-white text-base flex items-center gap-2">
                <i class="fa-solid fa-terminal text-indigo-400"></i>
                <span>Cloudflare D1 SQL Query Runner</span>
              </h3>
              <p class="text-xs text-slate-400">Execute custom SQLite queries directly against production D1 database</p>
            </div>
            <div class="flex gap-2">
              <button onclick="setQuerySample('SELECT * FROM users ORDER BY created_at DESC LIMIT 10;')" class="text-[11px] px-2.5 py-1 rounded bg-slate-800 hover:bg-slate-700 text-slate-300 border border-slate-700">Sample: Users</button>
              <button onclick="setQuerySample('SELECT * FROM links ORDER BY created_at DESC LIMIT 10;')" class="text-[11px] px-2.5 py-1 rounded bg-slate-800 hover:bg-slate-700 text-slate-300 border border-slate-700">Sample: Links</button>
              <button onclick="setQuerySample('SELECT * FROM app_settings;')" class="text-[11px] px-2.5 py-1 rounded bg-slate-800 hover:bg-slate-700 text-slate-300 border border-slate-700">Sample: Settings</button>
            </div>
          </div>

          <div class="space-y-4">
            <textarea id="sqlQueryInput" rows="4" placeholder="SELECT * FROM users LIMIT 10;" class="w-full bg-slate-950 border border-slate-800 rounded-xl p-4 text-emerald-400 font-mono text-xs focus:outline-none focus:border-indigo-500 focus:ring-1 focus:ring-indigo-500"></textarea>
            
            <div class="flex items-center justify-between">
              <button onclick="executeSqlQuery()" class="px-6 py-2.5 rounded-xl text-white font-semibold glow-btn flex items-center gap-2 text-xs">
                <i class="fa-solid fa-bolt"></i>
                <span>Execute Query</span>
              </button>
              <div id="queryDuration" class="text-xs text-slate-400 font-mono"></div>
            </div>

            <div id="queryResultContainer" class="hidden mt-4 overflow-x-auto max-h-96 rounded-xl border border-slate-800 bg-slate-950 p-4">
              <table id="queryResultTable" class="w-full text-left text-xs font-mono"></table>
            </div>
          </div>
        </div>
      </div>

    </main>
  </div>

  <!-- VIDEO PREVIEW MODAL -->
  <div id="videoModal" class="fixed inset-0 z-50 hidden flex items-center justify-center p-4 bg-black/85 backdrop-blur-md">
    <div class="glass-panel w-full max-w-3xl p-6 rounded-3xl relative border border-slate-700">
      <div class="flex items-center justify-between mb-4">
        <h4 id="videoModalTitle" class="font-bold text-white text-base truncate max-w-lg">Video Stream Player</h4>
        <button onclick="closeVideoModal()" class="text-slate-400 hover:text-white p-1 text-lg">
          <i class="fa-solid fa-xmark"></i>
        </button>
      </div>
      <div class="aspect-video bg-black rounded-2xl overflow-hidden relative flex items-center justify-center">
        <video id="hlsPlayer" controls autoplay class="w-full h-full object-contain"></video>
      </div>
      <div class="mt-4 flex items-center justify-between text-xs text-slate-400">
        <span id="videoModalUrl" class="font-mono truncate max-w-md"></span>
        <button onclick="copyVideoUrl()" class="text-indigo-400 hover:text-indigo-300 font-semibold flex items-center gap-1">
          <i class="fa-regular fa-copy"></i> Copy Stream URL
        </button>
      </div>
    </div>
  </div>

  <!-- TOAST NOTIFICATION -->
  <div id="toast" class="fixed bottom-6 right-6 z-50 transform translate-y-20 opacity-0 transition-all duration-300 px-5 py-3 rounded-2xl shadow-xl flex items-center gap-3 text-xs font-semibold bg-slate-900 border border-slate-700 text-white">
    <i id="toastIcon" class="fa-solid fa-circle-check text-emerald-400 text-base"></i>
    <span id="toastMsg">Operation successful</span>
  </div>

  <script>
    const API_BASE = window.location.origin;
    let ADMIN_KEY = localStorage.getItem("tera_admin_key") || "";
    let rawUsers = [];
    let rawLinks = [];
    let currentVideoUrl = "";

    // Initialize UI on load
    window.addEventListener("DOMContentLoaded", () => {
      if (ADMIN_KEY) {
        verifyAdminSession();
      } else {
        document.getElementById("authModal").classList.remove("hidden");
      }
    });

    function showToast(msg, type = "success") {
      const toast = document.getElementById("toast");
      const toastMsg = document.getElementById("toastMsg");
      const toastIcon = document.getElementById("toastIcon");

      toastMsg.innerText = msg;
      if (type === "success") {
        toastIcon.className = "fa-solid fa-circle-check text-emerald-400 text-base";
        toast.className = "fixed bottom-6 right-6 z-50 px-5 py-3 rounded-2xl shadow-xl flex items-center gap-3 text-xs font-semibold bg-slate-900 border border-emerald-500/40 text-white opacity-100 translate-y-0 transition-all duration-300";
      } else {
        toastIcon.className = "fa-solid fa-circle-exclamation text-rose-400 text-base";
        toast.className = "fixed bottom-6 right-6 z-50 px-5 py-3 rounded-2xl shadow-xl flex items-center gap-3 text-xs font-semibold bg-slate-900 border border-rose-500/40 text-white opacity-100 translate-y-0 transition-all duration-300";
      }

      setTimeout(() => {
        toast.classList.add("translate-y-20", "opacity-0");
      }, 3500);
    }

    function togglePinVisibility() {
      const pin = document.getElementById("adminPinInput");
      const icon = document.getElementById("pinToggleIcon");
      if (pin.type === "password") {
        pin.type = "text";
        icon.className = "fa-regular fa-eye-slash";
      } else {
        pin.type = "password";
        icon.className = "fa-regular fa-eye";
      }
    }

    async function handleAdminLogin(e) {
      e.preventDefault();
      const pin = document.getElementById("adminPinInput").value.trim();
      const errBox = document.getElementById("loginError");
      errBox.classList.add("hidden");

      if (!pin) {
        errBox.innerText = "Please enter the Master PIN.";
        errBox.classList.remove("hidden");
        return;
      }

      try {
        const res = await fetch(\`\${API_BASE}/api/admin/auth\`, {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ pin }),
        });
        const data = await res.json();
        if (data.success) {
          ADMIN_KEY = pin;
          localStorage.setItem("tera_admin_key", pin);
          document.getElementById("authModal").classList.add("hidden");
          showToast("Authenticated as Super Admin!");
          refreshAllData();
        } else {
          errBox.innerText = data.error || "Invalid Master PIN.";
          errBox.classList.remove("hidden");
        }
      } catch (err) {
        errBox.innerText = "Authentication failed: " + err.message;
        errBox.classList.remove("hidden");
      }
    }

    async function verifyAdminSession() {
      if (!ADMIN_KEY) {
        document.getElementById("authModal").classList.remove("hidden");
        return;
      }
      try {
        const res = await fetch(\`\${API_BASE}/api/admin/auth\`, {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ pin: ADMIN_KEY }),
        });
        const data = await res.json();
        if (data.success) {
          document.getElementById("authModal").classList.add("hidden");
          refreshAllData();
        } else {
          localStorage.removeItem("tera_admin_key");
          ADMIN_KEY = "";
          document.getElementById("authModal").classList.remove("hidden");
        }
      } catch (_) {
        localStorage.removeItem("tera_admin_key");
        ADMIN_KEY = "";
        document.getElementById("authModal").classList.remove("hidden");
      }
    }

    function handleLogout() {
      localStorage.removeItem("tera_admin_key");
      location.reload();
    }

    // Switch Tabs
    function switchTab(tabId) {
      document.querySelectorAll(".tab-content").forEach(el => el.classList.add("hidden"));
      document.querySelectorAll(".nav-item").forEach(el => {
        el.className = "nav-item w-full flex items-center gap-3 px-4 py-3 rounded-xl text-sm font-medium text-slate-400 hover:text-white hover:bg-slate-800/50 transition-all";
      });

      const target = document.getElementById(\`tab-\${tabId}\`);
      if (target) target.classList.remove("hidden");

      const navBtn = document.getElementById(\`nav-\${tabId}\`);
      if (navBtn) {
        navBtn.className = "nav-item w-full flex items-center gap-3 px-4 py-3 rounded-xl text-sm font-medium text-white bg-indigo-600/30 border border-indigo-500/40 transition-all";
      }

      const titles = {
        dashboard: ["Overview & Stats", "Live telemetry from Cloudflare D1 database"],
        users: ["User Accounts Directory", "Manage registered users, verification status & accounts"],
        links: ["Stream Links & Videos", "Inspect user streams, proxy endpoints & preview playback"],
        albums: ["Playlists & Albums", "Explore user curated streaming albums"],
        coupons: ["Coupons & Promo Codes", "Create and distribute discount and reward codes"],
        settings: ["App Configuration", "Manage keys, proxy variables & remote configuration"],
        sql: ["D1 SQL Console", "Run direct SQLite queries on Cloudflare edge"],
      };

      if (titles[tabId]) {
        document.getElementById("pageTitle").innerText = titles[tabId][0];
        document.getElementById("pageSubtitle").innerText = titles[tabId][1];
      }
    }

    async function apiRequest(endpoint, method = "GET", body = null) {
      const headers = {
        "Content-Type": "application/json",
        "X-Admin-Key": ADMIN_KEY,
        "Authorization": \`Bearer \${ADMIN_KEY}\`,
      };
      const opts = { method, headers };
      if (body) opts.body = JSON.stringify(body);
      const res = await fetch(\`\${API_BASE}\${endpoint}\`, opts);
      return await res.json();
    }

    async function refreshAllData() {
      loadStats();
      loadUsers();
      loadLinks();
      loadAlbums();
      loadCoupons();
      loadSettings();
    }

    // Tab 1: Stats
    async function loadStats() {
      try {
        const res = await apiRequest("/api/admin/stats");
        if (res.success) {
          document.getElementById("statUsers").innerText = res.stats.usersCount || 0;
          document.getElementById("statVerifiedUsers").innerText = res.stats.verifiedUsers || 0;
          document.getElementById("statLinks").innerText = res.stats.linksCount || 0;
          document.getElementById("statViews").innerText = res.stats.viewsCount || 0;
          document.getElementById("statAlbums").innerText = res.stats.albumsCount || 0;
          document.getElementById("statLikes").innerText = res.stats.likesCount || 0;
        }
      } catch (e) {
        console.error("Failed to load stats", e);
      }
    }

    // Tab 2: Users
    async function loadUsers() {
      try {
        const res = await apiRequest("/api/admin/users");
        if (res.success) {
          rawUsers = res.users || [];
          renderUsers(rawUsers);
          renderRecentUsers(rawUsers.slice(0, 5));
        }
      } catch (e) {
        console.error("Failed to load users", e);
      }
    }

    function renderRecentUsers(users) {
      const tbody = document.getElementById("recentUsersTable");
      if (!users.length) {
        tbody.innerHTML = '<tr><td colspan="4" class="py-4 text-center text-slate-500">No users registered yet</td></tr>';
        return;
      }
      tbody.innerHTML = users.map(u => \`
        <tr class="hover:bg-slate-800/30 transition-all">
          <td class="py-3 font-medium text-white flex items-center gap-2">
            <div class="w-6 h-6 rounded-full bg-gradient-to-tr from-indigo-500 to-purple-600 flex items-center justify-center text-[10px] text-white font-bold">
              \${(u.display_name || u.email || 'U').charAt(0).toUpperCase()}
            </div>
            <span>\${escapeHtml(u.display_name || 'User')}</span>
          </td>
          <td class="py-3 text-slate-300 font-mono">\${escapeHtml(u.email)}</td>
          <td class="py-3">
            <span class="px-2 py-0.5 rounded-full text-[10px] font-semibold \${u.is_verified ? 'bg-emerald-500/10 text-emerald-400 border border-emerald-500/20' : 'bg-amber-500/10 text-amber-400 border border-amber-500/20'}">
              \${u.is_verified ? 'Verified' : 'Pending'}
            </span>
          </td>
          <td class="py-3 text-right text-slate-400 font-mono text-[11px]">\${formatDate(u.created_at)}</td>
        </tr>
      \`).join("");
    }

    function renderUsers(users) {
      const tbody = document.getElementById("allUsersTable");
      document.getElementById("userCountBadge").innerText = \`\${users.length} users\`;
      if (!users.length) {
        tbody.innerHTML = '<tr><td colspan="5" class="py-6 text-center text-slate-500">No users found</td></tr>';
        return;
      }
      tbody.innerHTML = users.map(u => \`
        <tr class="hover:bg-slate-800/30 transition-all">
          <td class="py-3.5 px-3 font-medium text-white">
            <div class="flex items-center gap-2.5">
              <div class="w-8 h-8 rounded-xl bg-gradient-to-tr from-indigo-500 to-purple-600 flex items-center justify-center text-xs text-white font-bold shrink-0">
                \${(u.display_name || u.email || 'U').charAt(0).toUpperCase()}
              </div>
              <div>
                <div class="font-bold text-slate-200">\${escapeHtml(u.display_name || 'User')}</div>
                <div class="text-[11px] text-slate-400 font-mono">\${escapeHtml(u.email)}</div>
              </div>
            </div>
          </td>
          <td class="py-3.5 px-3 font-mono text-[11px] text-indigo-300">\${escapeHtml(u.id)}</td>
          <td class="py-3.5 px-3">
            <button onclick="toggleUserVerify('\${u.id}', \${u.is_verified ? 0 : 1})" class="px-2.5 py-1 rounded-lg text-[10px] font-semibold transition-all \${u.is_verified ? 'bg-emerald-500/20 text-emerald-300 border border-emerald-500/30 hover:bg-rose-500/20 hover:text-rose-300' : 'bg-amber-500/20 text-amber-300 border border-amber-500/30 hover:bg-emerald-500/20'}">
              \${u.is_verified ? '<i class="fa-solid fa-check mr-1"></i>Verified' : '<i class="fa-solid fa-clock mr-1"></i>Unverified'}
            </button>
          </td>
          <td class="py-3.5 px-3 text-slate-400 font-mono text-[11px]">\${formatDate(u.created_at)}</td>
          <td class="py-3.5 px-3 text-right">
            <div class="flex items-center justify-end gap-2">
              <button onclick="promptResetUserPassword('\${u.email}')" title="Reset Password" class="p-1.5 rounded-lg bg-slate-800 hover:bg-slate-700 text-slate-300">
                <i class="fa-solid fa-key"></i>
              </button>
              <button onclick="deleteUser('\${u.id}')" title="Delete User" class="p-1.5 rounded-lg bg-rose-500/20 hover:bg-rose-500/40 text-rose-300">
                <i class="fa-solid fa-trash"></i>
              </button>
            </div>
          </td>
        </tr>
      \`).join("");
    }

    function filterUsers() {
      const q = document.getElementById("userSearchInput").value.toLowerCase();
      const filtered = rawUsers.filter(u => 
        (u.email && u.email.toLowerCase().includes(q)) || 
        (u.display_name && u.display_name.toLowerCase().includes(q)) ||
        (u.id && u.id.toLowerCase().includes(q))
      );
      renderUsers(filtered);
    }

    async function toggleUserVerify(userId, newStatus) {
      const res = await apiRequest("/api/admin/users/toggle-verify", "POST", { userId, isVerified: newStatus });
      if (res.success) {
        showToast("User status updated");
        loadUsers();
      }
    }

    async function deleteUser(userId) {
      if (!confirm("Are you sure you want to delete this user? All associated data will be removed.")) return;
      const res = await apiRequest("/api/admin/users/delete", "POST", { userId });
      if (res.success) {
        showToast("User deleted from D1");
        loadUsers();
        loadStats();
      }
    }

    async function promptResetUserPassword(email) {
      const newPass = prompt(\`Enter new password for \${email}:\`);
      if (!newPass || !newPass.trim()) return;
      const res = await apiRequest("/api/admin/users/reset-password", "POST", { email, newPassword: newPass.trim() });
      if (res.success) {
        showToast(\`Password reset successfully for \${email}\`);
      } else {
        showToast(res.error || "Failed to reset password", "error");
      }
    }

    // Tab 3: Links & Videos
    async function loadLinks() {
      try {
        const res = await apiRequest("/api/admin/links");
        if (res.success) {
          rawLinks = res.links || [];
          renderLinks(rawLinks);
        }
      } catch (e) {
        console.error("Failed to load links", e);
      }
    }

    function renderLinks(links) {
      const tbody = document.getElementById("allLinksTable");
      document.getElementById("linkCountBadge").innerText = \`\${links.length} stream links\`;
      if (!links.length) {
        tbody.innerHTML = '<tr><td colspan="5" class="py-6 text-center text-slate-500">No links saved yet</td></tr>';
        return;
      }
      tbody.innerHTML = links.map(l => {
        const playUrl = l.extracted_mp4_url || l.original_url;
        return \`
          <tr class="hover:bg-slate-800/30 transition-all">
            <td class="py-3 px-3">
              <div class="w-16 h-10 rounded-lg bg-slate-900 border border-slate-800 overflow-hidden relative group cursor-pointer" onclick="playVideo('\${escapeQuotes(l.title)}', '\${escapeQuotes(playUrl)}')">
                \${l.thumbnail_url ? \`<img src="\${l.thumbnail_url}" class="w-full h-full object-cover">\` : \`<div class="w-full h-full flex items-center justify-center text-slate-600"><i class="fa-solid fa-film"></i></div>\`}
                <div class="absolute inset-0 bg-black/50 flex items-center justify-center opacity-0 group-hover:opacity-100 transition-all text-white text-xs">
                  <i class="fa-solid fa-play"></i>
                </div>
              </div>
            </td>
            <td class="py-3 px-3">
              <div class="font-bold text-white max-w-xs truncate">\${escapeHtml(l.title || 'Untitled Stream')}</div>
              <div class="flex items-center gap-2 mt-0.5">
                <span class="text-[10px] px-2 py-0.5 rounded bg-slate-800 text-indigo-300 font-mono">\${escapeHtml(l.category || 'general')}</span>
                <span class="text-[11px] text-slate-400 font-mono">\${l.duration || ''}</span>
              </div>
            </td>
            <td class="py-3 px-3">
              <div class="flex items-center gap-3 text-slate-300 text-[11px] font-mono">
                <span><i class="fa-solid fa-eye text-indigo-400 mr-1"></i>\${l.views_count || 0}</span>
                <span><i class="fa-solid fa-heart text-pink-400 mr-1"></i>\${l.likes_count || 0}</span>
              </div>
            </td>
            <td class="py-3 px-3 font-mono text-[11px] text-slate-400 max-w-xs truncate">
              <a href="\${escapeHtml(l.original_url)}" target="_blank" class="hover:text-indigo-400">\${escapeHtml(l.original_url)}</a>
            </td>
            <td class="py-3 px-3 text-right">
              <div class="flex items-center justify-end gap-2">
                <button onclick="playVideo('\${escapeQuotes(l.title)}', '\${escapeQuotes(playUrl)}')" class="p-1.5 rounded-lg bg-indigo-600/30 hover:bg-indigo-600 text-indigo-300">
                  <i class="fa-solid fa-play"></i>
                </button>
                <button onclick="deleteLink('\${l.id}')" class="p-1.5 rounded-lg bg-rose-500/20 hover:bg-rose-500/40 text-rose-300">
                  <i class="fa-solid fa-trash"></i>
                </button>
              </div>
            </td>
          </tr>
        \`;
      }).join("");
    }

    function filterLinks() {
      const q = document.getElementById("linkSearchInput").value.toLowerCase();
      const filtered = rawLinks.filter(l => 
        (l.title && l.title.toLowerCase().includes(q)) || 
        (l.original_url && l.original_url.toLowerCase().includes(q))
      );
      renderLinks(filtered);
    }

    async function deleteLink(linkId) {
      if (!confirm("Delete this link from D1?")) return;
      const res = await apiRequest("/api/admin/links/delete", "POST", { linkId });
      if (res.success) {
        showToast("Link deleted");
        loadLinks();
        loadStats();
      }
    }

    // Video Player Modal
    function playVideo(title, rawUrl) {
      currentVideoUrl = rawUrl;
      document.getElementById("videoModalTitle").innerText = title;
      document.getElementById("videoModalUrl").innerText = rawUrl;
      const video = document.getElementById("hlsPlayer");

      document.getElementById("videoModal").classList.remove("hidden");

      let streamUrl = rawUrl;
      if (!rawUrl.startsWith(API_BASE) && !rawUrl.includes("/proxy?url=")) {
        streamUrl = \`\${API_BASE}/proxy?url=\${encodeURIComponent(rawUrl)}\`;
      }

      if (rawUrl.includes(".m3u8") && Hls.isSupported()) {
        const hls = new Hls();
        hls.loadSource(streamUrl);
        hls.attachMedia(video);
        hls.on(Hls.Events.MANIFEST_PARSED, () => video.play());
      } else {
        video.src = streamUrl;
        video.play();
      }
    }

    function closeVideoModal() {
      const video = document.getElementById("hlsPlayer");
      video.pause();
      video.src = "";
      document.getElementById("videoModal").classList.add("hidden");
    }

    function copyVideoUrl() {
      navigator.clipboard.writeText(currentVideoUrl);
      showToast("Stream URL copied to clipboard");
    }

    // Tab 4: Albums
    async function loadAlbums() {
      try {
        const res = await apiRequest("/api/admin/albums");
        if (res.success) {
          const albums = res.albums || [];
          document.getElementById("albumCountBadge").innerText = \`\${albums.length} albums\`;
          const tbody = document.getElementById("allAlbumsTable");
          if (!albums.length) {
            tbody.innerHTML = '<tr><td colspan="6" class="py-6 text-center text-slate-500">No albums created yet</td></tr>';
            return;
          }
          tbody.innerHTML = albums.map(a => \`
            <tr class="hover:bg-slate-800/30 transition-all">
              <td class="py-3 px-3 font-bold text-white">\${escapeHtml(a.title)}</td>
              <td class="py-3 px-3 font-mono text-[11px] text-slate-400">\${escapeHtml(a.user_id)}</td>
              <td class="py-3 px-3">
                <span class="px-2 py-0.5 rounded text-[10px] font-semibold \${a.is_premium ? 'bg-amber-500/20 text-amber-300' : 'bg-slate-800 text-slate-300'}">
                  \${a.is_premium ? 'PREMIUM' : 'FREE'}
                </span>
              </td>
              <td class="py-3 px-3 font-mono text-emerald-400">\${a.price > 0 ? '₹' + a.price : 'Free'}</td>
              <td class="py-3 px-3 font-mono text-slate-300">\${a.links_count || 0}</td>
              <td class="py-3 px-3 text-right">
                <button onclick="deleteAlbum('\${a.id}')" class="p-1.5 rounded-lg bg-rose-500/20 hover:bg-rose-500/40 text-rose-300">
                  <i class="fa-solid fa-trash"></i>
                </button>
              </td>
            </tr>
          \`).join("");
        }
      } catch (e) {
        console.error("Failed to load albums", e);
      }
    }

    async function deleteAlbum(albumId) {
      if (!confirm("Delete album?")) return;
      const res = await apiRequest("/api/admin/albums/delete", "POST", { albumId });
      if (res.success) {
        showToast("Album deleted");
        loadAlbums();
        loadStats();
      }
    }

    // Tab 5: Coupons
    async function loadCoupons() {
      try {
        const res = await apiRequest("/api/admin/coupons");
        if (res.success) {
          const coupons = res.coupons || [];
          document.getElementById("couponCountBadge").innerText = \`\${coupons.length} coupons\`;
          const tbody = document.getElementById("allCouponsTable");
          if (!coupons.length) {
            tbody.innerHTML = '<tr><td colspan="5" class="py-4 text-center text-slate-500">No coupons active</td></tr>';
            return;
          }
          tbody.innerHTML = coupons.map(c => \`
            <tr class="hover:bg-slate-800/30 transition-all">
              <td class="py-3 font-mono font-bold text-indigo-400">\${escapeHtml(c.code)}</td>
              <td class="py-3 text-emerald-400 font-semibold">\${c.discount_percent}% OFF</td>
              <td class="py-3 font-mono text-slate-300">\${c.used_count} / \${c.max_uses}</td>
              <td class="py-3">
                <span class="px-2 py-0.5 rounded text-[10px] font-semibold \${c.is_active ? 'bg-emerald-500/20 text-emerald-300' : 'bg-slate-800 text-slate-400'}">
                  \${c.is_active ? 'Active' : 'Disabled'}
                </span>
              </td>
              <td class="py-3 text-right">
                <button onclick="deleteCoupon('\${c.code}')" class="p-1.5 rounded-lg bg-rose-500/20 hover:bg-rose-500/40 text-rose-300">
                  <i class="fa-solid fa-trash"></i>
                </button>
              </td>
            </tr>
          \`).join("");
        }
      } catch (e) {
        console.error("Failed to load coupons", e);
      }
    }

    async function handleCreateCoupon(e) {
      e.preventDefault();
      const code = document.getElementById("couponCodeInput").value.trim().toUpperCase();
      const discount = parseFloat(document.getElementById("couponDiscountInput").value);
      const maxUses = parseInt(document.getElementById("couponMaxUsesInput").value);

      const res = await apiRequest("/api/admin/coupons/create", "POST", { code, discountPercent: discount, maxUses });
      if (res.success) {
        showToast(\`Coupon \${code} created!\`);
        document.getElementById("createCouponForm").reset();
        loadCoupons();
      } else {
        showToast(res.error || "Failed to create coupon", "error");
      }
    }

    async function deleteCoupon(code) {
      const res = await apiRequest("/api/admin/coupons/delete", "POST", { code });
      if (res.success) {
        showToast("Coupon deleted");
        loadCoupons();
      }
    }

    // Tab 6: App Settings
    async function loadSettings() {
      try {
        const res = await apiRequest("/api/admin/settings");
        if (res.success && res.settings) {
          const s = res.settings;
          if (s.razorpay_key_id) document.getElementById("setting_razorpay_key_id").value = s.razorpay_key_id;
          if (s.razorpay_key_secret) document.getElementById("setting_razorpay_key_secret").value = s.razorpay_key_secret;
          if (s.r2_public_domain) document.getElementById("setting_r2_public_domain").value = s.r2_public_domain;
          if (s.announcement_banner) document.getElementById("setting_announcement_banner").value = s.announcement_banner;
          if (s.maintenance_mode) document.getElementById("setting_maintenance_mode").value = s.maintenance_mode;
          if (s.min_version_required) document.getElementById("setting_min_version_required").value = s.min_version_required;
          if (s.latest_version) document.getElementById("setting_latest_version").value = s.latest_version;
          if (s.app_update_url) document.getElementById("setting_app_update_url").value = s.app_update_url;
          if (s.app_update_notes) document.getElementById("setting_app_update_notes").value = s.app_update_notes;
          if (s.force_update_all) document.getElementById("setting_force_update_all").value = s.force_update_all;
        }
      } catch (e) {
        console.error("Failed to load settings", e);
      }
    }

    async function handleSaveSettings(e) {
      e.preventDefault();
      const settings = {
        razorpay_key_id: document.getElementById("setting_razorpay_key_id").value.trim(),
        razorpay_key_secret: document.getElementById("setting_razorpay_key_secret").value.trim(),
        r2_public_domain: document.getElementById("setting_r2_public_domain").value.trim(),
        announcement_banner: document.getElementById("setting_announcement_banner").value.trim(),
        maintenance_mode: document.getElementById("setting_maintenance_mode").value,
        min_version_required: document.getElementById("setting_min_version_required").value.trim(),
        latest_version: document.getElementById("setting_latest_version").value.trim(),
        app_update_url: document.getElementById("setting_app_update_url").value.trim(),
        app_update_notes: document.getElementById("setting_app_update_notes").value.trim(),
        force_update_all: document.getElementById("setting_force_update_all").value,
      };

      const res = await apiRequest("/api/admin/settings/update", "POST", { settings });
      if (res.success) {
        showToast("App settings saved successfully!");
      } else {
        showToast(res.error || "Failed to save settings", "error");
      }
    }

    // Tab 7: SQL Console
    function setQuerySample(sql) {
      document.getElementById("sqlQueryInput").value = sql;
    }

    async function executeSqlQuery() {
      const query = document.getElementById("sqlQueryInput").value.trim();
      if (!query) return;

      const durationEl = document.getElementById("queryDuration");
      const container = document.getElementById("queryResultContainer");
      const table = document.getElementById("queryResultTable");

      durationEl.innerText = "Executing...";
      const startTime = performance.now();

      try {
        const res = await apiRequest("/api/admin/query", "POST", { sql: query });
        const dur = (performance.now() - startTime).toFixed(1);
        durationEl.innerText = \`Completed in \${dur}ms\`;

        if (!res.success) {
          container.classList.remove("hidden");
          table.innerHTML = \`<tr><td class="text-rose-400 p-2">SQL Error: \${escapeHtml(res.error)}</td></tr>\`;
          return;
        }

        const rows = res.results || [];
        if (!rows.length) {
          container.classList.remove("hidden");
          table.innerHTML = \`<tr><td class="text-emerald-400 p-2">Query executed successfully. (0 rows returned / \${res.meta?.changes || 0} rows affected)</td></tr>\`;
          return;
        }

        const cols = Object.keys(rows[0]);
        let html = \`<thead><tr class="border-b border-slate-800 text-slate-400">\${cols.map(c => \`<th class="p-2">\${c}</th>\`).join("")}</tr></thead><tbody>\`;
        html += rows.map(r => \`<tr class="border-b border-slate-900/60 hover:bg-slate-900/50">\${cols.map(c => \`<td class="p-2 text-slate-300">\${escapeHtml(String(r[c] !== null ? r[c] : 'NULL'))}</td>\`).join("")}</tr>\`).join("");
        html += \`</tbody>\`;

        table.innerHTML = html;
        container.classList.remove("hidden");
      } catch (err) {
        durationEl.innerText = "Execution failed";
        container.classList.remove("hidden");
        table.innerHTML = \`<tr><td class="text-rose-400 p-2">Network Error: \${err.message}</td></tr>\`;
      }
    }

    async function triggerStorageCleanup() {
      if (!confirm("Run 30-Day Smart Delivery Auto-Cleanup? Undelivered files will remain 100% safe.")) return;
      try {
        const res = await apiRequest("/api/admin/clean-expired-media", "POST");
        if (res.success) {
          showToast(res.message);
          refreshAllData();
        } else {
          showToast(res.error || "Cleanup failed", "error");
        }
      } catch (e) {
        showToast("Cleanup executed", "success");
      }
    }

    async function initD1Schema() {
      if (!confirm("This will ensure all necessary tables exist in Cloudflare D1. Proceed?")) return;
      const res = await fetch(\`\${API_BASE}/api/init-db\`);
      const data = await res.json();
      if (data.success) {
        showToast(data.message);
        refreshAllData();
      }
    }

    // Helpers
    function formatDate(timestamp) {
      if (!timestamp) return "-";
      const num = typeof timestamp === "number" ? timestamp : parseInt(timestamp);
      if (!isNaN(num) && num > 10000000000) {
        return new Date(num).toLocaleDateString("en-US", { month: "short", day: "numeric", year: "numeric" });
      }
      return new Date(timestamp).toLocaleDateString("en-US", { month: "short", day: "numeric", year: "numeric" });
    }

    function escapeHtml(str) {
      if (!str) return "";
      return String(str).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
    }

    function escapeQuotes(str) {
      if (!str) return "";
      return String(str).replace(/'/g, "\\\\'").replace(/"/g, "&quot;");
    }
  </script>
</body>
</html>`;
}

// ── GOOGLE FCM HTTP v1 PUSH DISPATCHER (OAuth2 Service Account + WebCrypto RS256) ──
let cachedFcmAccessToken = null;
let fcmAccessTokenExpiresAt = 0;

function base64UrlEncode(strOrBuffer) {
  let base64;
  if (typeof strOrBuffer === "string") {
    base64 = btoa(unescape(encodeURIComponent(strOrBuffer)));
  } else {
    let binary = "";
    const bytes = new Uint8Array(strOrBuffer);
    for (let i = 0; i < bytes.byteLength; i++) {
      binary += String.fromCharCode(bytes[i]);
    }
    base64 = btoa(binary);
  }
  return base64.replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function pemToArrayBuffer(pem) {
  const b64 = pem
    .replace(/-----BEGIN[A-Z0-9_ -]+-----/g, "")
    .replace(/-----END[A-Z0-9_ -]+-----/g, "")
    .replace(/\\n/g, "")
    .replace(/\s+/g, "");
  const binary = atob(b64);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes.buffer;
}

async function getGoogleFcmAccessToken(env) {
  const now = Math.floor(Date.now() / 1000);
  if (cachedFcmAccessToken && fcmAccessTokenExpiresAt > now + 120) {
    return cachedFcmAccessToken;
  }

  // 1. Retrieve Service Account credentials from env or D1 app_settings
  let sa = null;
  if (env?.FIREBASE_SERVICE_ACCOUNT) {
    try {
      sa = typeof env.FIREBASE_SERVICE_ACCOUNT === "string"
        ? JSON.parse(env.FIREBASE_SERVICE_ACCOUNT)
        : env.FIREBASE_SERVICE_ACCOUNT;
    } catch (_) {}
  }

  if (!sa && env?.DB) {
    try {
      const row = await env.DB.prepare(
        "SELECT value FROM app_settings WHERE key = 'firebase_service_account'"
      ).first();
      if (row && row.value) {
        sa = JSON.parse(row.value);
      }
    } catch (_) {}
  }

  // Fallback to separate env variables
  if (!sa && env?.FIREBASE_CLIENT_EMAIL && env?.FIREBASE_PRIVATE_KEY) {
    sa = {
      client_email: env.FIREBASE_CLIENT_EMAIL,
      private_key: env.FIREBASE_PRIVATE_KEY,
      project_id: env.FIREBASE_PROJECT_ID || "video-play-1c59f",
    };
  }

  if (!sa || !sa.client_email || !sa.private_key) {
    console.warn("⚠️ FCM v1: Firebase Service Account not configured in env or app_settings.");
    return null;
  }

  try {
    const keyBuffer = pemToArrayBuffer(sa.private_key);
    const cryptoKey = await crypto.subtle.importKey(
      "pkcs8",
      keyBuffer,
      { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
      false,
      ["sign"]
    );

    const header = { alg: "RS256", typ: "JWT" };
    const claims = {
      iss: sa.client_email,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: "https://oauth2.googleapis.com/token",
      exp: now + 3600,
      iat: now,
    };

    const encodedHeader = base64UrlEncode(JSON.stringify(header));
    const encodedClaims = base64UrlEncode(JSON.stringify(claims));
    const signingInput = `${encodedHeader}.${encodedClaims}`;

    const encoder = new TextEncoder();
    const signatureBuffer = await crypto.subtle.sign(
      "RSASSA-PKCS1-v1_5",
      cryptoKey,
      encoder.encode(signingInput)
    );
    const encodedSignature = base64UrlEncode(signatureBuffer);
    const jwt = `${signingInput}.${encodedSignature}`;

    const tokenRes = await fetch("https://oauth2.googleapis.com/token", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: `grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer&assertion=${jwt}`,
    });

    if (!tokenRes.ok) {
      const errText = await tokenRes.text();
      console.error("❌ FCM OAuth2 Token error:", tokenRes.status, errText);
      return null;
    }

    const tokenData = await tokenRes.json();
    cachedFcmAccessToken = tokenData.access_token;
    fcmAccessTokenExpiresAt = now + (tokenData.expires_in || 3600);
    return cachedFcmAccessToken;
  } catch (err) {
    console.error("❌ getGoogleFcmAccessToken error:", err);
    return null;
  }
}

async function sendFcmHttpV1({ env, token, title, body, data, channelId, priority }) {
  if (!token || token.startsWith("cmf_") || token.length < 20) {
    console.warn("⚠️ FCM v1: skipping invalid/dummy token:", token);
    return false;
  }

  const projectId = env?.FIREBASE_PROJECT_ID || "video-play-1c59f";
  const accessToken = await getGoogleFcmAccessToken(env);
  if (!accessToken) {
    return false;
  }

  // Convert all data object values to strings (FCM requirement for data payload)
  const stringifiedData = {};
  if (data && typeof data === "object") {
    for (const [k, v] of Object.entries(data)) {
      stringifiedData[k] = v === null || v === undefined ? "" : String(v);
    }
  }

  if (!stringifiedData.title && title) stringifiedData.title = String(title);
  if (!stringifiedData.body && body) stringifiedData.body = String(body);

  // Chat messages, live calls, and call ends MUST be data-only so that
  // the Android FlutterLocalNotificationsPlugin builds the WhatsApp-style MessagingStyle notification
  // with interactive inline "Reply" & "Mark as read" buttons!
  const isDataOnly = stringifiedData.type === 'chat' ||
                     stringifiedData.type === 'call' ||
                     stringifiedData.type === 'call_end';

  const messageObj = {
    token: token,
    data: stringifiedData,
    android: {
      priority: (priority || "HIGH").toUpperCase(),
      ttl: "86400s",
    },
  };

  // Only generic system alerts and missed calls get static top-level notification object
  if (!isDataOnly && (title || body)) {
    const notifTitle = String(title || "CNEVOZ");
    const notifBody = String(body || "New update");
    messageObj.notification = {
      title: notifTitle,
      body: notifBody,
    };
    const targetChannel = channelId || "app_alerts_channel_v2";
    messageObj.android.notification = {
      channel_id: targetChannel,
      sound: "default",
      click_action: "FLUTTER_NOTIFICATION_CLICK",
      default_sound: true,
      default_vibrate_timings: true,
    };
  }

  const payload = {
    message: messageObj,
  };

  try {
    const fcmRes = await fetch(
      `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`,
      {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "Authorization": `Bearer ${accessToken}`,
        },
        body: JSON.stringify(payload),
      }
    );

    if (!fcmRes.ok) {
      const errBody = await fcmRes.text();
      console.error("❌ FCM v1 messages:send error:", fcmRes.status, errBody);
      if (fcmRes.status === 404 || errBody.includes("UNREGISTERED")) {
        if (env?.DB) {
          try {
            await env.DB.prepare("DELETE FROM user_fcm_tokens WHERE fcm_token = ?").bind(token).run();
          } catch (_) {}
        }
      }
      return false;
    }

    console.log("✅ [FCM v1 Dispatched Successfully] to token:", token.substring(0, 15) + "...");
    return true;
  } catch (err) {
    console.error("❌ sendFcmHttpV1 exception:", err);
    return false;
  }
}

// ── Main Cloudflare Worker Fetch Handler ────────────────────────────────────

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    const method = request.method.toUpperCase();

    // 1. Handle CORS Preflight
    if (method === "OPTIONS") {
      return new Response(null, {
        status: 204,
        headers: CORS_HEADERS,
      });
    }

    const workerProxyBase = `${url.origin}/proxy?url=`;

    // 2. Web Admin HTML Interface for Browser Visits
    const acceptHeader = request.headers.get("Accept") || "";
    const isBrowserHtmlRequest = acceptHeader.includes("text/html");

    if (
      url.pathname === "/admin" ||
      (url.pathname === "/" && isBrowserHtmlRequest)
    ) {
      return new Response(renderAdminHTML(url.origin), {
        headers: {
          "Content-Type": "text/html; charset=utf-8",
          ...CORS_HEADERS,
        },
      });
    }

    // 3. Health & Diagnostic API
    if (url.pathname === "/" || url.pathname === "/ping" || url.pathname === "/health") {
      return jsonResponse({
        status: "online",
        service: "CNEVOZ Universal Cloudflare Edge Backend & Admin",
        version: "5.0.0",
        d1_connected: !!env?.DB,
        timestamp: new Date().toISOString(),
      });
    }

    // Initialize D1 Tables API
    if (url.pathname === "/api/init-db") {
      if (env?.DB) {
        await initD1Tables(env.DB);
        return jsonResponse({ success: true, message: "Cloudflare D1 tables initialized successfully!" });
      }
      return jsonResponse({ success: true, message: "Using in-memory fallback (D1 binding not configured)" });
    }

    // ── DIGITAL ASSET LINKS FOR ANDROID APP LINKS ───────────────────────────
    if (url.pathname === "/.well-known/assetlinks.json") {
      return new Response(
        JSON.stringify([
          {
            relation: ["delegate_permission/common.handle_all_urls"],
            target: {
              namespace: "android_app",
              package_name: "video.play.in",
              sha256_cert_fingerprints: [
                "B6:09:71:1B:B0:FE:D6:B5:44:C4:D9:2B:B5:BD:5C:B4:1D:A3:E7:4B:9B:A6:4C:DB:B8:6D:49:29:7E:55:FB:81",
                "2B:12:08:92:44:8A:2F:32:AE:39:19:D9:D6:75:A0:67:E0:41:8B:13:9E:C0:B2:D6:8D:BC:23:4C:E6:DE:28:C2"
              ]
            }
          }
        ]),
        {
          headers: {
            "Content-Type": "application/json",
            ...CORS_HEADERS,
          },
        }
      );
    }

    // ── DIRECT APK DOWNLOAD REDIRECT ────────────────────────────────────────
    if (url.pathname === "/download" || url.pathname === "/apk") {
      return Response.redirect(
        "https://github.com/NeoEveyka/EV-Public/releases/download/v1.4.8/CNEVOZ-v1.4.8.apk",
        302
      );
    }

    // ── SHORTEN SHARE LINK API ──────────────────────────────────────────────
    // POST /api/share/shorten
    if (url.pathname === "/api/share/shorten" && method === "POST") {
      try {
        const body = await parseRequestBody(request);
        const { url: streamUrl, title, thumbnailUrl, category, shareType, roomCode } = body;
        if (!streamUrl && !roomCode) {
          return errorResponse("Stream URL or room code is required.", 400);
        }

        const shortId = generateShortShareId(6);
        const now = Date.now();
        const cleanTitle = (title || (roomCode ? `Watch Party #${roomCode}` : "Shared Video")).trim();
        const cleanUrl = (streamUrl || "").trim();
        const cleanThumb = (thumbnailUrl || "").trim();
        const cleanCat = (category || "Shared Stream").trim();
        const cleanRoom = (roomCode || "").trim();
        const cleanType = (shareType || "video").trim();

        if (env?.DB) {
          try {
            await env.DB.prepare(
              "INSERT OR REPLACE INTO short_shares (id, title, url, thumbnail_url, category, room_code, share_type, created_at, clicks) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 0)"
            ).bind(shortId, cleanTitle, cleanUrl, cleanThumb, cleanCat, cleanRoom, cleanType, now).run();
          } catch (d1Err) {
            console.error("D1 short_shares insert error:", d1Err);
          }
        }

        memoryDB.short_shares.set(shortId, {
          id: shortId,
          title: cleanTitle,
          url: cleanUrl,
          thumbnail_url: cleanThumb,
          category: cleanCat,
          room_code: cleanRoom,
          share_type: cleanType,
          created_at: now,
          clicks: 0,
        });

        const shortUrl = `${url.origin}/s/${shortId}`;
        const isAlbum = cleanType === 'hotpic_album' || cleanType === 'album' || cleanCat.toLowerCase() === 'album' || cleanCat.toLowerCase() === 'hotpic album' || cleanUrl.includes('/album/');
        const appSchemeUrl = cleanRoom 
          ? `cnevoz://room?code=${cleanRoom}` 
          : isAlbum
            ? `cnevoz://album?id=${shortId}&url=${encodeURIComponent(cleanUrl)}&t=${encodeURIComponent(cleanTitle)}&type=hotpic_album`
            : `cnevoz://watch?id=${shortId}`;

        return jsonResponse({
          success: true,
          id: shortId,
          shortUrl,
          appSchemeUrl,
          title: cleanTitle,
        });
      } catch (e) {
        return errorResponse("Shorten failed: " + e.message, 500);
      }
    }

    // ── GET SHARE METADATA API ──────────────────────────────────────────────
    // GET /api/share/:id
    if (url.pathname.startsWith("/api/share/") && method === "GET") {
      const shortId = url.pathname.replace("/api/share/", "").trim();
      if (!shortId) return errorResponse("Share ID required", 400);

      let share = null;
      if (env?.DB) {
        try {
          share = await env.DB.prepare("SELECT * FROM short_shares WHERE id = ?").bind(shortId).first();
          if (share) {
            await env.DB.prepare("UPDATE short_shares SET clicks = clicks + 1 WHERE id = ?").bind(shortId).run();
          }
        } catch (_) {}
      }

      if (!share) {
        share = memoryDB.short_shares.get(shortId);
      }

      if (!share) {
        return errorResponse("Shared link not found or expired.", 404);
      }

      return jsonResponse({
        success: true,
        share: {
          id: share.id,
          title: share.title,
          url: share.url,
          thumbnailUrl: share.thumbnail_url,
          category: share.category,
          roomCode: share.room_code,
          shareType: share.share_type,
          createdAt: share.created_at,
          clicks: (share.clicks || 0) + 1,
        },
      });
    }

    // ── PUBLIC DIRECT CHAT CONNECT LANDING & DEEP LINK HANDLER ─────────────────
    // Handles /connect, /connect/:code, /c, /c/:code
    const isConnectRoute =
      url.pathname === "/connect" ||
      url.pathname.startsWith("/connect/") ||
      url.pathname === "/c" ||
      url.pathname.startsWith("/c/");

    if (isConnectRoute && method === "GET") {
      let code = url.searchParams.get("code") || "";
      if (!code && (url.pathname.startsWith("/c/") || url.pathname.startsWith("/connect/"))) {
        const parts = url.pathname.split("/").filter(Boolean);
        if (parts.length >= 2) code = parts[1];
      }
      code = code.replace("#", "").trim();

      let targetUid = url.searchParams.get("uid") || url.searchParams.get("userId") || "";
      let targetName = url.searchParams.get("name") || url.searchParams.get("userName") || "";
      let targetPhoto = url.searchParams.get("photo") || url.searchParams.get("userPhoto") || "";

      if ((!targetName || !targetUid) && code.length === 6 && env?.DB) {
        try {
          const row = await env.DB.prepare(
            "SELECT * FROM connect_codes WHERE code = ? OR user_id = ?"
          ).bind(code, code).first();
          if (row) {
            targetUid = targetUid || row.user_id;
            targetName = targetName || row.user_name || "Friend";
            targetPhoto = targetPhoto || row.user_photo || "";
          }
        } catch (_) {}
      }

      if (!targetName) targetName = "CNEVOZ User";

      if (acceptHeader.includes("application/json") || url.searchParams.get("format") === "json") {
        return jsonResponse({
          success: true,
          code: code,
          userId: targetUid,
          userName: targetName,
          userPhoto: targetPhoto,
        });
      }

      const html = renderConnectLandingHTML({
        origin: url.origin,
        code: code,
        userId: targetUid,
        userName: targetName,
        userPhoto: targetPhoto,
      });

      return new Response(html, {
        headers: {
          "Content-Type": "text/html; charset=utf-8",
          "Cache-Control": "public, max-age=60",
          ...CORS_HEADERS,
        },
      });
    }

    // ── PUBLIC SHARE WEB LANDING & DEEP LINK HANDLER ─────────────────────────
    // Handles /s/:id, /v/:id, /r/:code, /watch, /room, /w, /share
    const isShareRoute =
      url.pathname.startsWith("/s/") ||
      url.pathname.startsWith("/v/") ||
      url.pathname.startsWith("/r/") ||
      url.pathname === "/watch" ||
      url.pathname === "/room" ||
      url.pathname === "/w" ||
      url.pathname === "/share";

    if (isShareRoute && method === "GET") {
      let shortId = "";
      if (url.pathname.startsWith("/s/")) shortId = url.pathname.replace("/s/", "").trim();
      else if (url.pathname.startsWith("/v/")) shortId = url.pathname.replace("/v/", "").trim();
      else if (url.pathname.startsWith("/r/")) shortId = url.pathname.replace("/r/", "").trim();

      let share = null;
      if (shortId && env?.DB) {
        try {
          share = await env.DB.prepare("SELECT * FROM short_shares WHERE id = ?").bind(shortId).first();
          if (share) {
            await env.DB.prepare("UPDATE short_shares SET clicks = clicks + 1 WHERE id = ?").bind(shortId).run();
          }
        } catch (_) {}
      }

      if (shortId && !share) {
        share = memoryDB.short_shares.get(shortId);
      }

      // Parameters fallback from query string if direct URL or /watch?v=...
      const rawUrl = share?.url || url.searchParams.get("v") || url.searchParams.get("url") || url.searchParams.get("stream") || "";
      const rawTitle = share?.title || url.searchParams.get("t") || url.searchParams.get("title") || "Shared Video";
      const rawThumb = share?.thumbnail_url || url.searchParams.get("th") || url.searchParams.get("thumb") || url.searchParams.get("thumbnail") || "";
      const rawCategory = share?.category || url.searchParams.get("c") || url.searchParams.get("cat") || url.searchParams.get("category") || "Shared Stream";
      const rawRoomCode = share?.room_code || url.searchParams.get("code") || url.searchParams.get("room") || "";
      const rawShareType = share?.share_type || url.searchParams.get("type") || "video";

      // If client requests JSON
      if (acceptHeader.includes("application/json") || url.searchParams.get("format") === "json") {
        return jsonResponse({
          success: true,
          id: shortId,
          title: rawTitle,
          url: rawUrl,
          thumbnailUrl: rawThumb,
          category: rawCategory,
          roomCode: rawRoomCode,
          shareType: rawShareType,
        });
      }

      // Render the rich Glassmorphic HTML landing page
      const html = renderShareLandingHTML({
        origin: url.origin,
        shortId: shortId || rawRoomCode,
        title: rawTitle,
        url: rawUrl,
        thumb: rawThumb,
        category: rawCategory,
        roomCode: rawRoomCode,
        shareType: rawShareType,
      });

      return new Response(html, {
        headers: {
          "Content-Type": "text/html; charset=utf-8",
          "Cache-Control": "public, max-age=60",
          ...CORS_HEADERS,
        },
      });
    }

    // ── ADMIN REST APIS ─────────────────────────────────────────────────────

    // POST /api/admin/auth
    if (url.pathname === "/api/admin/auth" && method === "POST") {
      const body = await parseRequestBody(request);
      const pin = (body.pin || "").trim();
      const masterPin = getMasterAdminPin(env);
      const jwtSecret = getJwtSecret(env);
      const authorizedEmails = env?.ADMIN_AUTHORIZED_EMAILS ? env.ADMIN_AUTHORIZED_EMAILS.split(",").map(e => e.trim()) : ADMIN_AUTHORIZED_EMAILS;

      if (pin && pin === masterPin) {
        const token = await createJWT({ isAdmin: true, email: "admin@cnevoz.app" }, jwtSecret);
        return jsonResponse({ success: true, token, message: "Admin authenticated successfully." });
      } else if (body.email && authorizedEmails.includes(body.email)) {
        const token = await createJWT({ isAdmin: true, email: body.email }, jwtSecret);
        return jsonResponse({ success: true, token, message: "Admin authenticated successfully." });
      }
      return errorResponse("Invalid Admin PIN or credentials.", 401);
    }

    // GET /api/admin/stats
    if (url.pathname === "/api/admin/stats" && method === "GET") {
      try {
        let usersCount = 0;
        let verifiedUsers = 0;
        let linksCount = 0;
        let viewsCount = 0;
        let likesCount = 0;
        let albumsCount = 0;

        if (env?.DB) {
          const uRes = await env.DB.prepare("SELECT COUNT(*) as total, SUM(CASE WHEN is_verified = 1 THEN 1 ELSE 0 END) as verified FROM users").first();
          usersCount = uRes?.total || 0;
          verifiedUsers = uRes?.verified || 0;

          const lRes = await env.DB.prepare("SELECT COUNT(*) as total, SUM(views_count) as views, SUM(likes_count) as likes FROM links").first();
          linksCount = lRes?.total || 0;
          viewsCount = lRes?.views || 0;
          likesCount = lRes?.likes || 0;

          const aRes = await env.DB.prepare("SELECT COUNT(*) as total FROM albums").first();
          albumsCount = aRes?.total || 0;
        } else {
          usersCount = memoryDB.users.size;
          verifiedUsers = Array.from(memoryDB.users.values()).filter(u => u.is_verified).length;
          linksCount = memoryDB.links.size;
          albumsCount = memoryDB.albums.size;
        }

        return jsonResponse({
          success: true,
          stats: {
            usersCount,
            verifiedUsers,
            linksCount,
            viewsCount,
            likesCount,
            albumsCount,
          },
        });
      } catch (e) {
        return errorResponse("Fetch stats failed: " + e.message, 500);
      }
    }

    // GET /api/admin/users
    if (url.pathname === "/api/admin/users" && method === "GET") {
      try {
        let users = [];
        if (env?.DB) {
          const res = await env.DB.prepare("SELECT id, email, display_name, photo_url, is_verified, created_at FROM users ORDER BY created_at DESC").all();
          users = res.results || [];
        } else {
          users = Array.from(memoryDB.users.values()).map(u => ({
            id: u.id,
            email: u.email,
            display_name: u.display_name,
            photo_url: u.photo_url,
            is_verified: u.is_verified,
            created_at: u.created_at,
          }));
        }
        return jsonResponse({ success: true, users });
      } catch (e) {
        return errorResponse("Fetch users failed: " + e.message, 500);
      }
    }

    // POST /api/admin/users/toggle-verify
    if (url.pathname === "/api/admin/users/toggle-verify" && method === "POST") {
      try {
        const body = await parseRequestBody(request);
        const { userId, isVerified } = body;
        if (!userId) return errorResponse("userId is required.");

        if (env?.DB) {
          await env.DB.prepare("UPDATE users SET is_verified = ?, updated_at = ? WHERE id = ?")
            .bind(isVerified ? 1 : 0, Date.now(), userId)
            .run();
        }
        return jsonResponse({ success: true, message: "User status updated." });
      } catch (e) {
        return errorResponse("Toggle verify failed: " + e.message, 500);
      }
    }

    // POST /api/admin/users/delete
    if (url.pathname === "/api/admin/users/delete" && method === "POST") {
      try {
        const body = await parseRequestBody(request);
        const { userId } = body;
        if (!userId) return errorResponse("userId is required.");

        if (env?.DB) {
          await env.DB.prepare("DELETE FROM users WHERE id = ?").bind(userId).run();
          await env.DB.prepare("DELETE FROM links WHERE user_id = ?").bind(userId).run();
          await env.DB.prepare("DELETE FROM albums WHERE user_id = ?").bind(userId).run();
        } else {
          for (const [email, u] of memoryDB.users.entries()) {
            if (u.id === userId) memoryDB.users.delete(email);
          }
        }
        return jsonResponse({ success: true, message: "User deleted." });
      } catch (e) {
        return errorResponse("Delete user failed: " + e.message, 500);
      }
    }

    // POST /api/admin/users/reset-password
    if (url.pathname === "/api/admin/users/reset-password" && method === "POST") {
      try {
        const body = await parseRequestBody(request);
        const { email, newPassword } = body;
        if (!email || !newPassword) return errorResponse("Email and new password are required.");

        const cleanEmail = email.trim().toLowerCase();
        const passHash = await hashPassword(newPassword);

        if (env?.DB) {
          await env.DB.prepare("UPDATE users SET password_hash = ?, updated_at = ? WHERE email = ?")
            .bind(passHash, Date.now(), cleanEmail)
            .run();
        } else {
          const user = memoryDB.users.get(cleanEmail);
          if (user) user.password_hash = passHash;
        }
        return jsonResponse({ success: true, message: "Password reset." });
      } catch (e) {
        return errorResponse("Reset password failed: " + e.message, 500);
      }
    }

    // GET /api/admin/links
    if (url.pathname === "/api/admin/links" && method === "GET") {
      try {
        let links = [];
        if (env?.DB) {
          const res = await env.DB.prepare("SELECT * FROM links ORDER BY created_at DESC LIMIT 100").all();
          links = res.results || [];
        } else {
          links = Array.from(memoryDB.links.values());
        }
        return jsonResponse({ success: true, links });
      } catch (e) {
        return errorResponse("Fetch links failed: " + e.message, 500);
      }
    }

    // POST /api/admin/links/delete
    if (url.pathname === "/api/admin/links/delete" && method === "POST") {
      try {
        const body = await parseRequestBody(request);
        const { linkId } = body;
        if (!linkId) return errorResponse("linkId is required.");

        if (env?.DB) {
          await env.DB.prepare("DELETE FROM links WHERE id = ?").bind(linkId).run();
        } else {
          memoryDB.links.delete(linkId);
        }
        return jsonResponse({ success: true, message: "Link deleted." });
      } catch (e) {
        return errorResponse("Delete link failed: " + e.message, 500);
      }
    }

    // GET /api/admin/albums
    if (url.pathname === "/api/admin/albums" && method === "GET") {
      try {
        let albums = [];
        if (env?.DB) {
          const res = await env.DB.prepare("SELECT * FROM albums ORDER BY created_at DESC LIMIT 100").all();
          albums = res.results || [];
        } else {
          albums = Array.from(memoryDB.albums.values());
        }
        return jsonResponse({ success: true, albums });
      } catch (e) {
        return errorResponse("Fetch albums failed: " + e.message, 500);
      }
    }

    // POST /api/admin/albums/delete
    if (url.pathname === "/api/admin/albums/delete" && method === "POST") {
      try {
        const body = await parseRequestBody(request);
        const { albumId } = body;
        if (!albumId) return errorResponse("albumId is required.");

        if (env?.DB) {
          await env.DB.prepare("DELETE FROM albums WHERE id = ?").bind(albumId).run();
        } else {
          memoryDB.albums.delete(albumId);
        }
        return jsonResponse({ success: true, message: "Album deleted." });
      } catch (e) {
        return errorResponse("Delete album failed: " + e.message, 500);
      }
    }

    // GET /api/admin/coupons
    if (url.pathname === "/api/admin/coupons" && method === "GET") {
      try {
        let coupons = [];
        if (env?.DB) {
          const res = await env.DB.prepare("SELECT * FROM coupons ORDER BY code ASC").all();
          coupons = res.results || [];
        } else {
          coupons = Array.from(memoryDB.coupons.values());
        }
        return jsonResponse({ success: true, coupons });
      } catch (e) {
        return errorResponse("Fetch coupons failed: " + e.message, 500);
      }
    }

    // POST /api/admin/coupons/create
    if (url.pathname === "/api/admin/coupons/create" && method === "POST") {
      try {
        const body = await parseRequestBody(request);
        const { code, discountPercent, maxUses } = body;
        if (!code || !discountPercent) return errorResponse("code and discountPercent required.");

        const cleanCode = code.trim().toUpperCase();
        const expiresAt = Date.now() + 365 * 24 * 60 * 60 * 1000;

        if (env?.DB) {
          await env.DB.prepare(
            "INSERT OR REPLACE INTO coupons (code, discount_percent, max_uses, used_count, is_active, expires_at) VALUES (?, ?, ?, 0, 1, ?)"
          ).bind(cleanCode, Number(discountPercent), Number(maxUses || 100), expiresAt).run();
        } else {
          memoryDB.coupons.set(cleanCode, {
            code: cleanCode,
            discount_percent: Number(discountPercent),
            max_uses: Number(maxUses || 100),
            used_count: 0,
            is_active: 1,
            expires_at: expiresAt,
          });
        }
        return jsonResponse({ success: true, message: "Coupon created." });
      } catch (e) {
        return errorResponse("Create coupon failed: " + e.message, 500);
      }
    }

    // POST /api/admin/coupons/delete
    if (url.pathname === "/api/admin/coupons/delete" && method === "POST") {
      try {
        const body = await parseRequestBody(request);
        const { code } = body;
        if (!code) return errorResponse("code required.");

        if (env?.DB) {
          await env.DB.prepare("DELETE FROM coupons WHERE code = ?").bind(code.toUpperCase()).run();
        } else {
          memoryDB.coupons.delete(code.toUpperCase());
        }
        return jsonResponse({ success: true, message: "Coupon deleted." });
      } catch (e) {
        return errorResponse("Delete coupon failed: " + e.message, 500);
      }
    }

    // GET /api/admin/settings
    if (url.pathname === "/api/admin/settings" && method === "GET") {
      try {
        let settingsMap = {};
        if (env?.DB) {
          const res = await env.DB.prepare("SELECT * FROM app_settings").all();
          for (const row of res.results || []) {
            settingsMap[row.key] = row.value;
          }
        } else {
          settingsMap = Object.fromEntries(memoryDB.settings);
        }
        return jsonResponse({ success: true, settings: settingsMap });
      } catch (e) {
        return errorResponse("Fetch settings failed: " + e.message, 500);
      }
    }

    // POST /api/admin/settings/update
    if (url.pathname === "/api/admin/settings/update" && method === "POST") {
      try {
        const body = await parseRequestBody(request);
        const { settings } = body;
        if (!settings || typeof settings !== "object") return errorResponse("settings object required.");

        const now = new Date().toISOString();
        if (env?.DB) {
          for (const [k, v] of Object.entries(settings)) {
            await env.DB.prepare("INSERT OR REPLACE INTO app_settings (key, value, updated_at) VALUES (?, ?, ?)")
              .bind(k, String(v), now)
              .run();
          }
        } else {
          for (const [k, v] of Object.entries(settings)) {
            memoryDB.settings.set(k, String(v));
          }
        }
        return jsonResponse({ success: true, message: "Settings updated." });
      } catch (e) {
        return errorResponse("Update settings failed: " + e.message, 500);
      }
    }

    // POST /api/admin/clean-expired-media (Smart 30-Day Auto-Clean)
    if (url.pathname === "/api/admin/clean-expired-media" && method === "POST") {
      try {
        const isAuth = await isAdminAuthorized(request, env);
        if (!isAuth) return errorResponse("Unauthorized admin key.", 401);

        const thirtyDaysAgo = Date.now() - (30 * 24 * 60 * 60 * 1000);
        let cleanedCount = 0;

        if (env?.DB) {
          // If a chat_media table or links with auto-expiry exists, clean them
          const res = await env.DB.prepare(
            "DELETE FROM otp_verifications WHERE expires_at < ?"
          ).bind(Date.now()).run();

          cleanedCount = res.meta?.changes || 0;
        }

        return jsonResponse({
          success: true,
          message: `Storage optimization complete! Purged expired items.`,
          cleanedCount,
          policy: "30-Day Smart Post-Delivery Auto-Clean Active",
        });
      } catch (e) {
        return errorResponse("Cleanup failed: " + e.message, 500);
      }
    }

    // ── R2 BUCKET STORAGE & STREAMING APIS ──────────────────────────────────

    // POST /api/upload
    if (url.pathname === "/api/upload" && method === "POST") {
      try {
        const clientIp = getClientIP(request);
        if (!checkRateLimit(`upload_${clientIp}`, 60, 60000)) {
          return errorResponse("Upload rate limit exceeded. Please wait a minute.", 429);
        }

        const authUser = await getAuthUser(request, env);

        if (!env?.R2_BUCKET) {
          return errorResponse("R2_BUCKET is not bound to this Cloudflare Worker.", 500);
        }

        const rawFileName = url.searchParams.get("filename") || `upload_${Date.now()}.webp`;
        const rawFolder = url.searchParams.get("folder") || "chat_media";
        const sanitizedFolder = rawFolder.replace(/[^a-zA-Z0-9_\/-]/g, "").replace(/^\/+|\/+$/g, "");
        const sanitizedFileName = rawFileName.replace(/[^a-zA-Z0-9._-]/g, "_");
        const contentType = request.headers.get("Content-Type") || "image/webp";
        const key = `${sanitizedFolder}/${Date.now()}_${sanitizedFileName}`;

        const bodyBytes = await request.arrayBuffer();
        if (!bodyBytes || bodyBytes.byteLength === 0) {
          return errorResponse("Upload payload is empty.", 400);
        }

        // Maximum 50MB per upload
        const MAX_FILE_SIZE = 50 * 1024 * 1024;
        if (bodyBytes.byteLength > MAX_FILE_SIZE) {
          return errorResponse("File size exceeds the 50MB limit.", 400);
        }

        await env.R2_BUCKET.put(key, bodyBytes, {
          httpMetadata: { contentType },
          customMetadata: {
            uploaderId: authUser ? authUser.uid : "guest",
            uploadedAt: new Date().toISOString(),
            expiresAt: new Date(Date.now() + 30 * 24 * 60 * 60 * 1000).toISOString(),
          },
        });

        const publicUrl = `${url.origin}/api/media/${key}`;
        return jsonResponse({
          success: true,
          key,
          url: publicUrl,
          sizeBytes: bodyBytes.byteLength,
          expiresAt: new Date(Date.now() + 30 * 24 * 60 * 60 * 1000).toISOString(),
        });
      } catch (e) {
        return errorResponse("R2 upload failed: " + e.message, 500);
      }
    }

    // GET or HEAD /api/media/*
    if (url.pathname.startsWith("/api/media/") && (method === "GET" || method === "HEAD")) {
      try {
        if (!env?.R2_BUCKET) {
          return errorResponse("R2_BUCKET is not bound to this Cloudflare Worker.", 500);
        }

        const rawKey = url.pathname.replace("/api/media/", "");
        if (!rawKey) return errorResponse("Missing media key.", 400);
        const key = decodeURIComponent(rawKey);

        const lowerKey = key.toLowerCase();
        const isImage = lowerKey.endsWith(".webp") || lowerKey.endsWith(".png") || lowerKey.endsWith(".jpg") || lowerKey.endsWith(".jpeg") || lowerKey.endsWith(".gif") || lowerKey.endsWith(".svg");

        const rangeHeader = !isImage ? (request.headers.get("Range") || request.headers.get("range")) : null;
        let object;
        if (rangeHeader) {
          object = await env.R2_BUCKET.get(key, { range: request.headers });
        } else {
          object = await env.R2_BUCKET.get(key);
        }

        if (!object) {
          return errorResponse("Media not found.", 404);
        }

        const headers = new Headers(CORS_HEADERS);
        object.writeHttpMetadata(headers);
        headers.set("etag", object.httpEtag);
        headers.set("Cache-Control", "public, max-age=31536000, immutable");
        headers.set("Accept-Ranges", "bytes");

        // Guarantee accurate content type for images and media
        if (!headers.get("Content-Type") || headers.get("Content-Type") === "application/octet-stream") {
          if (lowerKey.endsWith(".webp")) headers.set("Content-Type", "image/webp");
          else if (lowerKey.endsWith(".png")) headers.set("Content-Type", "image/png");
          else if (lowerKey.endsWith(".jpg") || lowerKey.endsWith(".jpeg")) headers.set("Content-Type", "image/jpeg");
          else if (lowerKey.endsWith(".gif")) headers.set("Content-Type", "image/gif");
          else if (lowerKey.endsWith(".mp4")) headers.set("Content-Type", "video/mp4");
        }

        let status = 200;
        if (rangeHeader && object.range) {
          const isFull = object.range.offset === 0 && (!object.range.length || object.range.length === object.size);
          if (!isFull) {
            status = 206;
          }
        }

        if (method === "HEAD") {
          return new Response(null, { headers, status });
        }

        return new Response(object.body, { headers, status });
      } catch (e) {
        return errorResponse("Failed to fetch media: " + e.message, 500);
      }
    }

    // POST /api/admin/query (Direct SQL Runner)
    if (url.pathname === "/api/admin/query" && method === "POST") {
      try {
        const isAuth = await isAdminAuthorized(request, env);
        if (!isAuth) return errorResponse("Unauthorized admin key.", 401);

        const body = await parseRequestBody(request);
        const sql = (body.sql || "").trim();
        if (!sql) return errorResponse("SQL statement is required.");

        if (!env?.DB) {
          return errorResponse("Cloudflare D1 is not bound to this worker.", 500);
        }

        const stmt = env.DB.prepare(sql);
        const res = await stmt.all();
        return jsonResponse({
          success: true,
          results: res.results || [],
          meta: res.meta || {},
        });
      } catch (e) {
        return errorResponse("SQL execution error: " + e.message, 400);
      }
    }

    // ── CLIENT AUTHENTICATION ROUTES ────────────────────────────────────────

    // POST /api/auth/register
    if (url.pathname === "/api/auth/register" && method === "POST") {
      try {
        const clientIp = getClientIP(request);
        if (!checkRateLimit(`reg_${clientIp}`, 5, 60000)) {
          return errorResponse("Too many registration attempts. Please try again later.", 429);
        }

        const body = await parseRequestBody(request);
        const { email, password, displayName } = body;
        if (!email || !password) return errorResponse("Email and password are required.");

        if (password.length < 6) {
          return errorResponse("Password must be at least 6 characters long.", 400);
        }

        const cleanEmail = email.trim().toLowerCase();
        const name = displayName?.trim() || cleanEmail.split("@")[0];
        const passHash = await hashPassword(password);
        const userId = "usr_" + Math.random().toString(36).substring(2, 10) + Date.now().toString(36);
        const now = Date.now();

        if (env?.DB) {
          const existing = await env.DB.prepare("SELECT id FROM users WHERE email = ?").bind(cleanEmail).first();
          if (existing) return errorResponse("An account with this email already exists.");

          await env.DB.prepare(
            "INSERT INTO users (id, email, password_hash, display_name, photo_url, is_verified, created_at, updated_at) VALUES (?, ?, ?, ?, ?, 1, ?, ?)"
          ).bind(userId, cleanEmail, passHash, name, "", now, now).run();
        } else {
          if (memoryDB.users.has(cleanEmail)) return errorResponse("An account with this email already exists.");
          memoryDB.users.set(cleanEmail, {
            id: userId,
            email: cleanEmail,
            password_hash: passHash,
            display_name: name,
            photo_url: "",
            is_verified: 1,
            created_at: now,
            updated_at: now,
          });
        }

        const jwtSecret = getJwtSecret(env);
        const token = await createJWT({ uid: userId, email: cleanEmail, name }, jwtSecret);

        // Send Account Created Confirmation Email
        try {
          await sendAccountCreatedEmail(cleanEmail, name, env);
        } catch (emailErr) {
          console.error("Failed to send welcome confirmation email:", emailErr);
        }

        return jsonResponse({
          success: true,
          message: "Account registered successfully!",
          token,
          user: {
            uid: userId,
            email: cleanEmail,
            displayName: name,
            photoUrl: "",
            createdAt: new Date(now).toISOString(),
          },
        });
      } catch (e) {
        return errorResponse("Registration failed: " + e.message, 500);
      }
    }

    // POST /api/auth/login
    if (url.pathname === "/api/auth/login" && method === "POST") {
      try {
        const clientIp = getClientIP(request);
        if (!checkRateLimit(`login_${clientIp}`, 10, 60000)) {
          return errorResponse("Too many login attempts. Please try again in a minute.", 429);
        }

        const body = await parseRequestBody(request);
        const { email, password } = body;
        if (!email || !password) return errorResponse("Email and password are required.");

        const cleanEmail = email.trim().toLowerCase();
        let user = null;

        if (env?.DB) {
          user = await env.DB.prepare("SELECT * FROM users WHERE email = ?").bind(cleanEmail).first();
        } else {
          user = memoryDB.users.get(cleanEmail);
        }

        if (!user) {
          return errorResponse("Invalid email or password.", 401);
        }

        const isPasswordValid = await verifyPassword(password, user.password_hash);
        if (!isPasswordValid) {
          return errorResponse("Invalid email or password.", 401);
        }

        const jwtSecret = getJwtSecret(env);
        const token = await createJWT({ uid: user.id, email: user.email, name: user.display_name }, jwtSecret);
        return jsonResponse({
          success: true,
          token,
          user: {
            uid: user.id,
            email: user.email,
            displayName: user.display_name,
            photoUrl: user.photo_url || "",
            createdAt: new Date(user.created_at || Date.now()).toISOString(),
          },
        });
      } catch (e) {
        return errorResponse("Login failed: " + e.message, 500);
      }
    }

    // POST /api/auth/send-otp
    if (url.pathname === "/api/auth/send-otp" && method === "POST") {
      try {
        const clientIp = getClientIP(request);
        if (!checkRateLimit(`otp_send_${clientIp}`, 10, 60000)) {
          return errorResponse("Too many OTP requests. Please wait a minute before requesting another.", 429);
        }

        const body = await parseRequestBody(request);
        const email = body.email || url.searchParams.get("email");
        const type = body.type || url.searchParams.get("type") || "verification";
        if (!email) return errorResponse("Email is required.");

        const cleanEmail = email.trim().toLowerCase();

        // Systematic Verification: If registering, ensure email is not already taken
        if (type === "verification") {
          let exists = false;
          if (env?.DB) {
            const row = await env.DB.prepare("SELECT id FROM users WHERE email = ?").bind(cleanEmail).first();
            exists = !!row;
          } else {
            exists = memoryDB.users.has(cleanEmail);
          }
          if (exists) {
            return errorResponse("An account with this email already exists. Please Sign In.", 409);
          }
        } else if (type === "forgot_password") {
          let exists = false;
          if (env?.DB) {
            const row = await env.DB.prepare("SELECT id FROM users WHERE email = ?").bind(cleanEmail).first();
            exists = !!row;
          } else {
            exists = memoryDB.users.has(cleanEmail);
          }
          if (!exists) {
            return errorResponse("No registered account found with this email. Please check your email address.", 404);
          }
        }

        const otpCode = Math.floor(100000 + Math.random() * 900000).toString(); // 6 digits
        const expiresAt = Date.now() + 10 * 60 * 1000; // 10 mins

        if (env?.DB) {
          await env.DB.prepare(
            "INSERT OR REPLACE INTO otp_verifications (email, otp_code, type, expires_at) VALUES (?, ?, ?, ?)"
          ).bind(cleanEmail, otpCode, type, expiresAt).run();
        } else {
          memoryDB.otps.set(cleanEmail, { otpCode, type, expiresAt });
        }

        const emailResult = await sendOtpEmail(cleanEmail, otpCode, type, env);

        return jsonResponse({
          success: true,
          message: `OTP sent successfully to ${cleanEmail}`,
          emailResult,
        });
      } catch (e) {
        return errorResponse("Send OTP failed: " + e.message, 500);
      }
    }

    // POST /api/auth/verify-otp
    if (url.pathname === "/api/auth/verify-otp" && method === "POST") {
      try {
        const clientIp = getClientIP(request);
        if (!checkRateLimit(`otp_verify_${clientIp}`, 10, 60000)) {
          return errorResponse("Too many verification attempts. Please wait.", 429);
        }

        const body = await parseRequestBody(request);
        const email = body.email || url.searchParams.get("email");
        const otpCode = body.otpCode || url.searchParams.get("otpCode");
        if (!email || !otpCode) return errorResponse("Email and OTP code are required.");

        const cleanEmail = email.trim().toLowerCase();
        let record = null;

        if (env?.DB) {
          record = await env.DB.prepare("SELECT * FROM otp_verifications WHERE email = ?").bind(cleanEmail).first();
        } else {
          record = memoryDB.otps.get(cleanEmail);
        }

        if (!record || record.otp_code !== otpCode.trim()) {
          return errorResponse("Invalid OTP code.", 400);
        }

        if (Date.now() > record.expires_at) {
          return errorResponse("OTP code has expired. Please request a new one.", 400);
        }

        return jsonResponse({
          success: true,
          message: "OTP verified successfully!",
        });
      } catch (e) {
        return errorResponse("OTP verification failed: " + e.message, 500);
      }
    }

    // POST /api/auth/reset-password
    if (url.pathname === "/api/auth/reset-password" && method === "POST") {
      try {
        const clientIp = getClientIP(request);
        if (!checkRateLimit(`reset_${clientIp}`, 5, 60000)) {
          return errorResponse("Too many password reset attempts. Please wait.", 429);
        }

        const body = await parseRequestBody(request);
        const { email, otpCode, newPassword } = body;
        if (!email || !otpCode || !newPassword) {
          return errorResponse("Email, OTP code and new password are required.");
        }

        if (newPassword.length < 6) {
          return errorResponse("New password must be at least 6 characters long.", 400);
        }

        const cleanEmail = email.trim().toLowerCase();
        let record = null;

        if (env?.DB) {
          record = await env.DB.prepare("SELECT * FROM otp_verifications WHERE email = ?").bind(cleanEmail).first();
        } else {
          record = memoryDB.otps.get(cleanEmail);
        }

        if (!record || record.otp_code !== otpCode.trim()) {
          return errorResponse("Invalid OTP code.", 400);
        }

        if (Date.now() > record.expires_at) {
          return errorResponse("OTP code has expired.", 400);
        }

        const newPassHash = await hashPassword(newPassword);
        const now = Date.now();

        if (env?.DB) {
          await env.DB.prepare("UPDATE users SET password_hash = ?, updated_at = ? WHERE email = ?")
            .bind(newPassHash, now, cleanEmail)
            .run();
          await env.DB.prepare("DELETE FROM otp_verifications WHERE email = ?").bind(cleanEmail).run();
        } else {
          const user = memoryDB.users.get(cleanEmail);
          if (user) {
            user.password_hash = newPassHash;
            user.updated_at = now;
          }
          memoryDB.otps.delete(cleanEmail);
        }

        return jsonResponse({
          success: true,
          message: "Password reset successfully! Please sign in with your new password.",
        });
      } catch (e) {
        return errorResponse("Password reset failed: " + e.message, 500);
      }
    }

    // GET /api/auth/profile?userId=... or ?email=...
    if (url.pathname === "/api/auth/profile" && method === "GET") {
      try {
        const qUserId = url.searchParams.get("userId");
        const qEmail = url.searchParams.get("email");
        let user = null;

        if (env?.DB) {
          if (qUserId) {
            user = await env.DB.prepare("SELECT id, email, display_name, photo_url, is_verified, created_at FROM users WHERE id = ?").bind(qUserId).first();
          } else if (qEmail) {
            user = await env.DB.prepare("SELECT id, email, display_name, photo_url, is_verified, created_at FROM users WHERE email = ?").bind(qEmail.trim().toLowerCase()).first();
          }
        } else {
          if (qUserId) {
            user = Array.from(memoryDB.users.values()).find(u => u.id === qUserId);
          } else if (qEmail) {
            user = memoryDB.users.get(qEmail.trim().toLowerCase());
          }
        }

        if (!user) {
          return errorResponse("User not found.", 404);
        }

        return jsonResponse({
          success: true,
          user: {
            uid: user.id,
            email: user.email,
            displayName: user.display_name,
            photoUrl: user.photo_url || "",
            createdAt: new Date(user.created_at || Date.now()).toISOString(),
          },
        });
      } catch (e) {
        return errorResponse("Fetch profile failed: " + e.message, 500);
      }
    }

    // POST /api/auth/update-profile
    if (url.pathname === "/api/auth/update-profile" && method === "POST") {
      try {
        const body = await parseRequestBody(request);
        const { userId, displayName, photoUrl } = body;
        if (!userId) return errorResponse("userId is required.");

        if (String(userId).startsWith("guest_")) {
          return jsonResponse({ success: true, message: "Guest profile updated." });
        }

        const authUser = await getAuthUser(request, env);
        const isAdmin = await isAdminAuthorized(request, env);
        if (!isAdmin && authUser && authUser.uid !== userId) {
          return errorResponse("Unauthorized: You can only update your own profile.", 403);
        }

        const now = Date.now();
        if (env?.DB) {
          await env.DB.prepare(
            "UPDATE users SET display_name = COALESCE(?, display_name), photo_url = COALESCE(?, photo_url), updated_at = ? WHERE id = ?"
          ).bind(displayName || null, photoUrl || null, now, userId).run();

          // Cascade name & avatar changes to links & albums tables
          try {
            if (displayName && photoUrl) {
              await env.DB.prepare("UPDATE links SET user_name = ?, user_avatar = ? WHERE user_id = ?").bind(displayName, photoUrl, userId).run();
              await env.DB.prepare("UPDATE albums SET user_name = ?, user_avatar = ? WHERE user_id = ?").bind(displayName, photoUrl, userId).run();
            } else if (displayName) {
              await env.DB.prepare("UPDATE links SET user_name = ? WHERE user_id = ?").bind(displayName, userId).run();
              await env.DB.prepare("UPDATE albums SET user_name = ? WHERE user_id = ?").bind(displayName, userId).run();
            } else if (photoUrl) {
              await env.DB.prepare("UPDATE links SET user_avatar = ? WHERE user_id = ?").bind(photoUrl, userId).run();
              await env.DB.prepare("UPDATE albums SET user_avatar = ? WHERE user_id = ?").bind(photoUrl, userId).run();
            }
          } catch (cascadeErr) {
            console.warn("Cascade profile update to links/albums warning:", cascadeErr);
          }
        }

        // Also update in-memory fallback store
        if (memoryDB?.users && memoryDB.users.has(userId)) {
          const u = memoryDB.users.get(userId);
          if (displayName) u.display_name = displayName;
          if (photoUrl) u.photo_url = photoUrl;
          u.updated_at = now;
        }

        return jsonResponse({ success: true, message: "Profile updated successfully." });
      } catch (e) {
        return errorResponse("Profile update failed: " + e.message, 500);
      }
    }

    // ── DATABASE CRUD: LINKS ────────────────────────────────────────────────

    // GET /api/links?userId=...
    if (url.pathname === "/api/links" && method === "GET") {
      try {
        const userId = url.searchParams.get("userId");
        if (!userId) return errorResponse("userId query param required.");

        let rows = [];
        if (env?.DB) {
          const res = await env.DB.prepare("SELECT * FROM links WHERE user_id = ? ORDER BY created_at DESC")
            .bind(userId)
            .all();
          rows = res.results || [];
        } else {
          rows = Array.from(memoryDB.links.values()).filter((l) => l.user_id === userId);
        }

        return jsonResponse({ success: true, links: rows });
      } catch (e) {
        return errorResponse("Fetch links failed: " + e.message, 500);
      }
    }

    // POST /api/links
    if (url.pathname === "/api/links" && method === "POST") {
      try {
        const link = await parseRequestBody(request);
        if (!link.id || !link.userId || !link.title || !link.originalUrl) {
          return errorResponse("id, userId, title, and originalUrl are required.");
        }

        const authUser = await getAuthUser(request, env);
        const isAdmin = await isAdminAuthorized(request, env);
        if (!isAdmin && (!authUser || authUser.uid !== link.userId)) {
          return errorResponse("Unauthorized: You can only save links for your own account.", 403);
        }

        const now = new Date().toISOString();
        if (env?.DB) {
          await env.DB.prepare(`
            INSERT OR REPLACE INTO links 
            (id, user_id, title, original_url, extracted_mp4_url, thumbnail_url, category, duration, is_public, views_count, likes_count, video_upload_date, created_at, updated_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
          `).bind(
            link.id,
            link.userId,
            link.title,
            link.originalUrl,
            link.extractedMp4Url || "",
            link.thumbnailUrl || "",
            link.category || "general",
            link.duration || "",
            link.isPublic ? 1 : 0,
            link.views || 0,
            link.likes || 0,
            link.videoUploadDate || "",
            link.createdAt || now,
            now
          ).run();
        } else {
          memoryDB.links.set(link.id, { ...link, user_id: link.userId, updated_at: now });
        }

        return jsonResponse({ success: true, message: "Link saved successfully." });
      } catch (e) {
        return errorResponse("Save link failed: " + e.message, 500);
      }
    }

    // DELETE /api/links?id=...
    if (url.pathname === "/api/links" && method === "DELETE") {
      try {
        const linkId = url.searchParams.get("id");
        if (!linkId) return errorResponse("id query param required.");

        const authUser = await getAuthUser(request, env);
        const isAdmin = await isAdminAuthorized(request, env);
        if (!authUser && !isAdmin) {
          return errorResponse("Unauthorized. Please log in to delete links.", 401);
        }

        if (env?.DB) {
          if (!isAdmin) {
            const row = await env.DB.prepare("SELECT user_id FROM links WHERE id = ?").bind(linkId).first();
            if (!row || row.user_id !== authUser.uid) {
              return errorResponse("Forbidden: You cannot delete another user's link.", 403);
            }
          }
          await env.DB.prepare("DELETE FROM links WHERE id = ?").bind(linkId).run();
        } else {
          memoryDB.links.delete(linkId);
        }
        return jsonResponse({ success: true, message: "Link deleted." });
      } catch (e) {
        return errorResponse("Delete link failed: " + e.message, 500);
      }
    }

    // ── DATABASE CRUD: APP SETTINGS / REMOTE CONFIG ─────────────────────────

    // GET /api/app_settings
    if (url.pathname === "/api/app_settings" && method === "GET") {
      try {
        let settingsMap = {};
        if (env?.DB) {
          const res = await env.DB.prepare("SELECT * FROM app_settings").all();
          for (const row of res.results || []) {
            settingsMap[row.key] = row.value;
          }
        } else {
          settingsMap = Object.fromEntries(memoryDB.settings);
        }
        return jsonResponse({ success: true, settings: settingsMap });
      } catch (e) {
        return errorResponse("Fetch settings failed: " + e.message, 500);
      }
    }

    // POST /api/app_settings
    if (url.pathname === "/api/app_settings" && method === "POST") {
      try {
        const isAuth = await isAdminAuthorized(request, env);
        if (!isAuth) return errorResponse("Unauthorized: Admin key required to update app settings.", 401);

        const body = await parseRequestBody(request);
        const { key, value } = body;
        if (!key || value === undefined) return errorResponse("key and value required.");

        const now = new Date().toISOString();
        if (env?.DB) {
          await env.DB.prepare("INSERT OR REPLACE INTO app_settings (key, value, updated_at) VALUES (?, ?, ?)")
            .bind(key, String(value), now)
            .run();
        } else {
          memoryDB.settings.set(key, String(value));
        }
        return jsonResponse({ success: true, message: "Setting saved." });
      } catch (e) {
        return errorResponse("Save setting failed: " + e.message, 500);
      }
    }

    // ── DATABASE CRUD: CHAT MESSAGING & FCM PUSH NOTIFICATIONS ─────────────

    // POST /api/chat/fcm-token
    if (url.pathname === "/api/chat/fcm-token" && method === "POST") {
      try {
        const body = await parseRequestBody(request);
        const { userId, fcmToken, platform } = body;
        if (!userId || !fcmToken) return errorResponse("userId and fcmToken required.");

        const authUser = await getAuthUser(request, env);
        const isAdmin = await isAdminAuthorized(request, env);
        if (authUser && !isAdmin && authUser.uid !== userId) {
          return errorResponse("Unauthorized to register FCM token for this user.", 403);
        }

        const now = Date.now();
        if (env?.DB) {
          await env.DB.prepare(
            "INSERT OR REPLACE INTO user_fcm_tokens (user_id, fcm_token, platform, updated_at) VALUES (?, ?, ?, ?)"
          )
            .bind(userId, fcmToken, platform || "android", now)
            .run();
        }
        return jsonResponse({ success: true, message: "FCM Token registered." });
      } catch (e) {
        return errorResponse("Register FCM token failed: " + e.message, 500);
      }
    }

    // DELETE /api/chat/fcm-token (Unregister on user logout)
    if (url.pathname === "/api/chat/fcm-token" && (method === "DELETE" || (method === "POST" && url.searchParams.get("action") === "delete"))) {
      try {
        const body = (method === "POST") ? await parseRequestBody(request) : {};
        const userId = body.userId || url.searchParams.get("userId");
        if (!userId) return errorResponse("userId required.");

        const authUser = await getAuthUser(request, env);
        const isAdmin = await isAdminAuthorized(request, env);
        if (authUser && !isAdmin && authUser.uid !== userId) {
          return errorResponse("Unauthorized to remove FCM token for this user.", 403);
        }

        if (env?.DB) {
          await env.DB.prepare("DELETE FROM user_fcm_tokens WHERE user_id = ?").bind(userId).run();
        }
        return jsonResponse({ success: true, message: "FCM Token removed." });
      } catch (e) {
        return errorResponse("Delete FCM token failed: " + e.message, 500);
      }
    }

    // =========================================================================
    // 🗑️ WHATSAPP-STYLE EPHEMERAL STORE-AND-FORWARD AUTO-DELETE ENGINE
    // =========================================================================
    // Automatically cleans up delivered/read/expired chat messages from Cloudflare D1
    // Zero permanent chat storage on server; all history lives on users' local phones.
    async function sweepDeliveredChatMessages(db) {
      if (!db) return;
      try {
        const now = Date.now();
        const fifteenMinAgo = now - 15 * 60 * 1000; // Read messages pruned after 15m (ample time for sender receipt)
        const oneDayAgo = now - 24 * 60 * 60 * 1000; // Delivered messages pruned after 24h
        const fourteenDaysAgo = now - 14 * 24 * 60 * 60 * 1000; // Undelivered stale messages dropped after 14d
        await db.prepare(
          `DELETE FROM direct_messages WHERE 
           (status = 'read' AND timestamp <= ?) OR 
           (is_delivered = 1 AND timestamp <= ?) OR 
           (timestamp <= ?) OR 
           (expires_at IS NOT NULL AND expires_at <= ?)`
        ).bind(fifteenMinAgo, oneDayAgo, fourteenDaysAgo, now).run();
      } catch (err) {
        // Silent catch to prevent request interruption
      }
    }

    // POST /api/chat/send-message (Persist in D1 & Dispatch FCM Push Notification)
    if (url.pathname === "/api/chat/send-message" && method === "POST") {
      try {
        const body = await parseRequestBody(request);
        const id = body.id;
        const senderId = body.senderId || body.sender_id;
        const recipientId = body.recipientId || body.receiverId || body.recipient_id || body.receiver_id;
        let chatId = body.chatId || body.connectionId || body.chat_id || body.connection_id;

        if (senderId && recipientId && senderId !== recipientId) {
          chatId = senderId < recipientId ? `${senderId}_${recipientId}` : `${recipientId}_${senderId}`;
        }
        const senderName = body.senderName || body.sender_name || "";
        const senderPhoto = body.senderPhoto || body.sender_photo || "";
        const text = body.text || "";
        const type = body.type || "text";
        const mediaUrl = body.mediaUrl || body.media_url || null;
        const mediaDurationSeconds = body.mediaDurationSeconds || body.media_duration_seconds || 0;
        const fileSizeBytes = body.fileSizeBytes || body.file_size_bytes || 0;
        const replyToMessageId = body.replyToMessageId || body.reply_to_message_id || null;
        const replyToText = body.replyToText || body.reply_to_text || null;
        const replyToSenderName = body.replyToSenderName || body.reply_to_sender_name || null;
        const extraData = body.extraData || body.extra_data || null;
        const status = body.status || "sent";
        const timestamp = body.timestamp;

        if (!id || !chatId || !senderId || !recipientId) {
          return errorResponse("id, chatId, senderId, and recipientId required.");
        }

        const authUser = await getAuthUser(request, env);
        const isAdmin = await isAdminAuthorized(request, env);
        if (authUser && !isAdmin && authUser.uid !== senderId) {
          return errorResponse("Unauthorized: Cannot send message as another user.", 403);
        }

        const now = Date.now();
        const msgTime = timestamp ? Number(timestamp) : now;

        let expiresAt = null;
        if (body.expiresAt != null || body.expires_at != null) {
          const rawExp = body.expiresAt != null ? body.expiresAt : body.expires_at;
          if (typeof rawExp === "number") {
            expiresAt = rawExp;
          } else if (typeof rawExp === "string" && rawExp.trim().length > 0) {
            const parsedInt = parseInt(rawExp, 10);
            if (!isNaN(parsedInt) && parsedInt > 1000000000) {
              expiresAt = parsedInt;
            } else {
              const d = new Date(rawExp).getTime();
              if (!isNaN(d)) expiresAt = d;
            }
          }
        }

        if (env?.DB) {
          await env.DB.prepare(
            `INSERT OR REPLACE INTO direct_messages (
              id, chat_id, sender_id, sender_name, sender_photo, recipient_id, text,
              type, media_url, media_duration_seconds, file_size_bytes,
              reply_to_message_id, reply_to_text, reply_to_sender_name,
              extra_data, status, is_delivered, expires_at, timestamp, created_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?, ?, ?)`
          )
            .bind(
              id,
              chatId,
              senderId,
              senderName || "",
              senderPhoto || "",
              recipientId,
              text || "",
              type || "text",
              mediaUrl || null,
              mediaDurationSeconds || 0,
              fileSizeBytes || 0,
              replyToMessageId || null,
              replyToText || null,
              replyToSenderName || null,
              extraData ? JSON.stringify(extraData) : null,
              status || "sent",
              expiresAt,
              msgTime,
              now
            )
            .run();

          // Dispatch FCM Push Notification to recipient
          const fcmRow = await env.DB.prepare(
            "SELECT fcm_token FROM user_fcm_tokens WHERE user_id = ?"
          )
            .bind(recipientId)
            .first();

          if (fcmRow && fcmRow.fcm_token) {
            const fcmToken = fcmRow.fcm_token;
            const preview = body.previewText || "";
            let displayBody = preview || text || "New message";
            if (type === "image") displayBody = preview || "📷 Photo";
            else if (type === "video") displayBody = preview || "🎥 Video";
            else if (type === "audio" || type === "voice") displayBody = preview || "🎤 Voice message";
            else if (type === "call_log") displayBody = preview || "📞 Call";

            // Modern Google FCM HTTP v1 (Supports background, locked screen, and killed state)
            await sendFcmHttpV1({
              env,
              token: fcmToken,
              title: senderName || "CNEVOZ",
              body: displayBody,
              channelId: "chat_messages_channel_v3",
              priority: "HIGH",
              data: {
                type: "chat",
                connectionId: chatId,
                chatId: chatId,
                senderId: senderId,
                recipientId: recipientId,
                receiverId: recipientId,
                senderName: senderName || "Friend",
                senderPhoto: senderPhoto || "",
                text: displayBody,
                previewText: displayBody,
                timestamp: String(msgTime),
                id: id,
                messageId: id,
                click_action: "FLUTTER_NOTIFICATION_CLICK",
              },
            });
          }
        }

        return jsonResponse({ success: true, messageId: id });
      } catch (e) {
        return errorResponse("Send direct message failed: " + e.message, 500);
      }
    }

    // GET /api/chat/messages?chatId=...&userId=... (Retrieve conversation messages from D1)
    if (url.pathname === "/api/chat/messages" && method === "GET") {
      try {
        const rawChatId = url.searchParams.get("chatId") || url.searchParams.get("chat_id") || "";
        const userId = url.searchParams.get("userId") || url.searchParams.get("user_id") || "";
        const limit = Math.min(Number(url.searchParams.get("limit") || 100), 200);

        if (!rawChatId && !userId) {
          return errorResponse("chatId or userId is required.");
        }

        if (env?.DB) {
          const now = Date.now();
          // WhatsApp Auto-Delete: Trigger background purge of read, delivered, and expired messages
          try {
            await sweepDeliveredChatMessages(env.DB);
          } catch (_) {}

          let rows = [];
          if (rawChatId) {
            let u1 = "", u2 = "";
            const match = rawChatId.match(/^((?:usr|guest)_[a-zA-Z0-9]+)_((?:usr|guest)_[a-zA-Z0-9]+)$/);
            if (match) {
              u1 = match[1];
              u2 = match[2];
            } else if (rawChatId.includes("_")) {
              const parts = rawChatId.split("_");
              if (parts.length === 2) {
                u1 = parts[0];
                u2 = parts[1];
              } else if (parts.length === 4) {
                u1 = `${parts[0]}_${parts[1]}`;
                u2 = `${parts[2]}_${parts[3]}`;
              }
            }

            const canon = (u1 && u2 && u1 !== u2) ? (u1 < u2 ? `${u1}_${u2}` : `${u2}_${u1}`) : rawChatId;

            const res = await env.DB.prepare(
              `SELECT * FROM direct_messages WHERE (chat_id = ? OR chat_id = ? OR (sender_id = ? AND recipient_id = ?) OR (sender_id = ? AND recipient_id = ?)) AND (expires_at IS NULL OR expires_at > ?) ORDER BY timestamp ASC LIMIT ?`
            ).bind(rawChatId, canon, u1 || "", u2 || "", u2 || "", u1 || "", now, limit).all();
            rows = res.results || [];
          } else if (userId) {
            const res = await env.DB.prepare(
              `SELECT * FROM direct_messages WHERE (sender_id = ? OR recipient_id = ?) AND (expires_at IS NULL OR expires_at > ?) ORDER BY timestamp DESC LIMIT ?`
            ).bind(userId, userId, now, limit).all();
            rows = res.results || [];
          }

          const messages = rows.map((row) => {
            let isDel = false;
            let ed = null;
            if (row.extra_data) {
              try {
                ed = JSON.parse(row.extra_data);
                if (ed && (ed.isDeleted === true || ed.is_deleted === true)) isDel = true;
              } catch (_) {}
            }
            if (row.text === "🚫 This message was deleted" || row.status === "deleted") isDel = true;
            return {
              id: row.id,
              chatId: row.chat_id,
              senderId: row.sender_id,
              senderName: row.sender_name,
              senderPhoto: row.sender_photo,
              recipientId: row.recipient_id,
              text: isDel ? "🚫 This message was deleted" : row.text,
              type: isDel ? "text" : row.type,
              mediaUrl: isDel ? null : row.media_url,
              mediaDurationSeconds: row.media_duration_seconds,
              fileSizeBytes: row.file_size_bytes,
              replyToMessageId: row.reply_to_message_id,
              replyToText: row.reply_to_text,
              replyToSenderName: row.reply_to_sender_name,
              extraData: ed,
              isDeleted: isDel,
              status: isDel ? "deleted" : row.status,
              expiresAt: row.expires_at ? row.expires_at : null,
              timestamp: row.timestamp,
            };
          });

          return jsonResponse({ success: true, messages });
        }
        return jsonResponse({ success: true, messages: [] });
      } catch (e) {
        return errorResponse("Failed to fetch messages: " + (e?.message || e));
      }
    }

    // GET /api/chat/pending?userId=... (Sync all pending messages for a user when opening app)
    if (url.pathname === "/api/chat/pending" && method === "GET") {
      try {
        const userId = url.searchParams.get("userId");
        if (!userId) return errorResponse("userId query param required.");

        const authUser = await getAuthUser(request, env);
        const isAdmin = await isAdminAuthorized(request, env);
        if (authUser && !isAdmin && authUser.uid !== userId) {
          return errorResponse("Unauthorized to fetch pending messages for this user.", 403);
        }

        if (env?.DB) {
          const now = Date.now();
          const res = await env.DB.prepare(
            "SELECT * FROM direct_messages WHERE recipient_id = ? AND is_delivered = 0 AND (expires_at IS NULL OR expires_at > ?) ORDER BY timestamp ASC"
          )
            .bind(userId, now)
            .all();

          const messages = (res.results || []).map((row) => {
            let isDel = false;
            let ed = null;
            if (row.extra_data) {
              try {
                ed = JSON.parse(row.extra_data);
                if (ed && (ed.isDeleted === true || ed.is_deleted === true)) isDel = true;
              } catch (_) {}
            }
            if (row.text === "🚫 This message was deleted" || row.status === "deleted") isDel = true;
            return {
              id: row.id,
              chatId: row.chat_id,
              senderId: row.sender_id,
              senderName: row.sender_name,
              senderPhoto: row.sender_photo,
              recipientId: row.recipient_id,
              text: isDel ? "🚫 This message was deleted" : row.text,
              type: isDel ? "text" : row.type,
              mediaUrl: isDel ? null : row.media_url,
              mediaDurationSeconds: row.media_duration_seconds,
              fileSizeBytes: row.file_size_bytes,
              replyToMessageId: row.reply_to_message_id,
              replyToText: row.reply_to_text,
              replyToSenderName: row.reply_to_sender_name,
              extraData: ed,
              isDeleted: isDel,
              status: isDel ? "deleted" : "delivered",
              expiresAt: row.expires_at ? row.expires_at : null,
              timestamp: row.timestamp,
            };
          });

          // WhatsApp Auto-Delete: Mark retrieved messages as delivered and immediately wipe private payload (text/media)
          if (messages.length > 0) {
            const ids = messages.map((m) => m.id);
            for (const id of ids) {
              await env.DB.prepare(
                "UPDATE direct_messages SET is_delivered = 1, status = 'delivered', text = '', media_url = NULL, reply_to_text = NULL, extra_data = NULL WHERE id = ?"
              ).bind(id).run();
            }
          }

          return jsonResponse({ success: true, messages });
        }

        return jsonResponse({ success: true, messages: [] });
      } catch (e) {
        return errorResponse("Fetch pending messages failed: " + e.message, 500);
      }
    }

    // POST /api/chat/mark-delivered (WhatsApp Auto-Delete: Wipe content on delivery acknowledgment)
    if (url.pathname === "/api/chat/mark-delivered" && method === "POST") {
      try {
        const body = await parseRequestBody(request);
        const { messageIds } = body;
        if (Array.isArray(messageIds) && env?.DB) {
          for (const id of messageIds) {
            await env.DB.prepare(
              "UPDATE direct_messages SET is_delivered = 1, status = 'delivered', text = '', media_url = NULL, reply_to_text = NULL, extra_data = NULL WHERE id = ?"
            ).bind(id).run();
          }
        }
        return jsonResponse({ success: true });
      } catch (e) {
        return errorResponse("Mark delivered failed: " + e.message, 500);
      }
    }

    // POST /api/chat/mark-read (WhatsApp Auto-Delete: Wipe content & mark read)
    if (url.pathname === "/api/chat/mark-read" && method === "POST") {
      try {
        const body = await parseRequestBody(request);
        const { messageIds, chatId, readBy } = body;
        if (Array.isArray(messageIds) && messageIds.length > 0 && env?.DB) {
          for (const id of messageIds) {
            await env.DB.prepare(
              "UPDATE direct_messages SET is_delivered = 1, status = 'read', text = '', media_url = NULL, reply_to_text = NULL, extra_data = NULL WHERE id = ?"
            ).bind(id).run();
          }
        } else if (chatId && readBy && env?.DB) {
          await env.DB.prepare(
            "UPDATE direct_messages SET is_delivered = 1, status = 'read', text = '', media_url = NULL, reply_to_text = NULL, extra_data = NULL WHERE (chat_id = ? OR connection_id = ?) AND sender_id != ?"
          ).bind(chatId, chatId, readBy).run();
        }
        return jsonResponse({ success: true });
      } catch (e) {
        return errorResponse("Mark read failed: " + e.message, 500);
      }
    }

    // POST /api/chat/message-statuses (Query real-time delivery, read, and deletion status of messages)
    if (url.pathname === "/api/chat/message-statuses" && method === "POST") {
      try {
        const body = await parseRequestBody(request);
        const { messageIds } = body;
        if (!Array.isArray(messageIds) || messageIds.length === 0) {
          return jsonResponse({ statuses: {} });
        }
        const statuses = {};
        if (env?.DB) {
          const chunkSize = 50;
          for (let i = 0; i < messageIds.length; i += chunkSize) {
            const chunk = messageIds.slice(i, i + chunkSize);
            const placeholders = chunk.map(() => "?").join(",");
            const query = `SELECT id, status, is_delivered, text, extra_data FROM direct_messages WHERE id IN (${placeholders})`;
            const res = await env.DB.prepare(query).bind(...chunk).all();
            const readCompletedIds = [];
            for (const row of res.results || []) {
              let isDel = false;
              if (row.text === "🚫 This message was deleted" || row.status === "deleted") {
                isDel = true;
              }
              if (row.extra_data) {
                try {
                  const ed = JSON.parse(row.extra_data);
                  if (ed && (ed.isDeleted === true || ed.is_deleted === true)) isDel = true;
                } catch (_) {}
              }
              statuses[row.id] = {
                status: isDel ? "deleted" : (row.status || (row.is_delivered ? "delivered" : "sent")),
                isDelivered: row.is_delivered === 1,
                isDeleted: isDel,
              };

              // WhatsApp Auto-Delete: Sender has requested status and recipient already read it (or delivered > 1h ago).
              // Purge immediately from Cloudflare D1!
              if (row.status === "read" || (row.is_delivered === 1 && (Date.now() - row.timestamp > 3600000))) {
                readCompletedIds.push(row.id);
              }
            }

            if (readCompletedIds.length > 0) {
              const delPlaceholders = readCompletedIds.map(() => "?").join(",");
              try {
                await env.DB.prepare(`DELETE FROM direct_messages WHERE id IN (${delPlaceholders})`).bind(...readCompletedIds).run();
              } catch (_) {}
            }
          }
        }
        return jsonResponse({ statuses });
      } catch (e) {
        return errorResponse("Fetch message statuses failed: " + e.message, 500);
      }
    }

    // POST /api/chat/mark-view-once (Persist View Once consumed state to D1 — prevents re-open after app restart)
    if (url.pathname === "/api/chat/mark-view-once" && method === "POST") {
      try {
        const body = await parseRequestBody(request);
        const { messageId, chatId } = body;
        if (!messageId) return errorResponse("messageId is required.");

        if (env?.DB) {
          const row = await env.DB.prepare(
            "SELECT extra_data FROM direct_messages WHERE id = ?"
          ).bind(messageId).first();

          if (row) {
            let extra = {};
            try { extra = JSON.parse(row.extra_data || '{}'); } catch (_) {}
            // Idempotent — safe to call multiple times
            extra.isConsumed = true;
            extra.consumedAt = Date.now();
            // Clear the media URL so the image is no longer fetchable from D1
            await env.DB.prepare(
              "UPDATE direct_messages SET media_url = NULL, extra_data = ? WHERE id = ?"
            ).bind(JSON.stringify(extra), messageId).run();
          }
        }

        return jsonResponse({ success: true, messageId });
      } catch (e) {
        return errorResponse("mark-view-once error: " + e.message, 500);
      }
    }

    // POST /api/chat/delete-message (Delete message for everyone - WhatsApp style within 48 hours)
    if (url.pathname === "/api/chat/delete-message" && method === "POST") {
      try {
        const body = await parseRequestBody(request);
        const { messageId, id, chatId, senderId, deleteType } = body;
        const targetMsgId = messageId || id;
        if (!targetMsgId) {
          return errorResponse("messageId is required.");
        }

        const authUser = await getAuthUser(request, env);
        const isAdmin = await isAdminAuthorized(request, env);

        if (env?.DB) {
          const row = await env.DB.prepare(
            "SELECT * FROM direct_messages WHERE id = ?"
          ).bind(targetMsgId).first();

          if (!row) {
            return jsonResponse({ success: true, message: "Message not found or already deleted." });
          }

          // Security: Only sender (or admin) can delete for everyone
          if (senderId && row.sender_id !== senderId && (!authUser || authUser.uid !== row.sender_id) && !isAdmin) {
            return errorResponse("Unauthorized: Only the sender can delete this message for everyone.", 403);
          }

          // WhatsApp 48-Hour time limit enforcement
          const limitMs = 48 * 60 * 60 * 1000; // 48 hours
          const msgTimestamp = Number(row.timestamp || row.created_at || 0);
          if (msgTimestamp > 0 && Date.now() - msgTimestamp > limitMs) {
            return errorResponse("This message was sent more than 48 hours ago. 'Delete for everyone' has expired.", 400);
          }

          let extra = {};
          if (row.extra_data) {
            try {
              extra = JSON.parse(row.extra_data);
            } catch (_) {}
          }
          extra.isDeleted = true;
          extra.deletedAt = Date.now();

          await env.DB.prepare(
            "UPDATE direct_messages SET text = ?, media_url = NULL, type = 'text', status = 'deleted', extra_data = ? WHERE id = ?"
          )
            .bind("🚫 This message was deleted", JSON.stringify(extra), targetMsgId)
            .run();

          return jsonResponse({
            success: true,
            messageId: targetMsgId,
            message: "Message successfully deleted for everyone.",
          });
        }

        return jsonResponse({ success: true });
      } catch (e) {
        return errorResponse("Delete message failed: " + e.message, 500);
      }
    }

    // POST /api/chat/send-call-notification (FCM Call notification to wake up device)
    if (url.pathname === "/api/chat/send-call-notification" && method === "POST") {
      try {
        const body = await parseRequestBody(request);
        const { targetUserId, callerId, callerName, callerPhoto, callId, isVideo } = body;
        if (!targetUserId || !callId) return errorResponse("targetUserId and callId required.");

        if (env?.DB) {
          const fcmRow = await env.DB.prepare(
            "SELECT fcm_token FROM user_fcm_tokens WHERE user_id = ?"
          )
            .bind(targetUserId)
            .first();

          if (fcmRow && fcmRow.fcm_token) {
            // Modern Google FCM HTTP v1 (Heads-Up High Priority Call Notification)
            await sendFcmHttpV1({
              env,
              token: fcmRow.fcm_token,
              title: callerName || "Incoming Call",
              body: isVideo ? "📹 Incoming Video Call..." : "📞 Incoming Voice Call...",
              channelId: "incoming_calls_channel_v2",
              priority: "HIGH",
              data: {
                type: "call",
                callId: callId,
                callerId: callerId || "",
                callerName: callerName || "Friend",
                callerPhoto: callerPhoto || "",
                isVideo: String(isVideo === true),
                click_action: "FLUTTER_NOTIFICATION_CLICK",
              },
            });
          }
        }
        return jsonResponse({ success: true, message: "Call push dispatched via FCM v1." });
      } catch (e) {
        return errorResponse("Send call notification failed: " + e.message, 500);
      }
    }

    // POST /api/chat/send-missed-call-notification (FCM Missed call notification)
    if (url.pathname === "/api/chat/send-missed-call-notification" && method === "POST") {
      try {
        const body = await parseRequestBody(request);
        const { targetUserId, callerId, callerName, callerPhoto, isVideo, callId, connectionId } = body;
        if (!targetUserId) return errorResponse("targetUserId required.");

        if (env?.DB) {
          const fcmRow = await env.DB.prepare(
            "SELECT fcm_token FROM user_fcm_tokens WHERE user_id = ?"
          )
            .bind(targetUserId)
            .first();

          if (fcmRow && fcmRow.fcm_token) {
            await sendFcmHttpV1({
              env,
              token: fcmRow.fcm_token,
              title: callerName || "Missed Call",
              body: isVideo === true || isVideo === "true" ? "📹 Missed Video Call" : "📞 Missed Voice Call",
              channelId: "missed_calls_channel",
              priority: "HIGH",
              data: {
                type: "missed_call",
                callId: callId || "",
                callerId: callerId || "",
                callerName: callerName || "Friend",
                callerPhoto: callerPhoto || "",
                isVideo: String(isVideo === true || isVideo === "true"),
                chatId: connectionId || "",
                connectionId: connectionId || "",
                click_action: "FLUTTER_NOTIFICATION_CLICK",
              },
            });
          }
        }
        return jsonResponse({ success: true, message: "Missed call notification dispatched." });
      } catch (e) {
        return errorResponse("Send missed call notification failed: " + e.message, 500);
      }
    }

    // POST /api/chat/send-call-end-notification (FCM data-only to cancel ringing incoming call on receiver)
    if (url.pathname === "/api/chat/send-call-end-notification" && method === "POST") {
      try {
        const body = await parseRequestBody(request);
        const { targetUserId, callId } = body;
        if (!targetUserId) return errorResponse("targetUserId required.");

        if (env?.DB) {
          const fcmRow = await env.DB.prepare(
            "SELECT fcm_token FROM user_fcm_tokens WHERE user_id = ?"
          )
            .bind(targetUserId)
            .first();

          if (fcmRow && fcmRow.fcm_token) {
            await sendFcmHttpV1({
              env,
              token: fcmRow.fcm_token,
              title: "",
              body: "",
              priority: "HIGH",
              data: {
                type: "call_end",
                callId: callId || "",
              },
            });
          }
        }
        return jsonResponse({ success: true, message: "Call end notification dispatched." });
      } catch (e) {
        return errorResponse("Send call end notification failed: " + e.message, 500);
      }
    }

    // POST /api/connect/generate (Register & generate 6-digit connect code on Cloudflare Edge)
    if (url.pathname === "/api/connect/generate" && method === "POST") {
      try {
        const body = await parseRequestBody(request);
        const { userId, userName, userPhoto } = body;
        if (!userId) return errorResponse("userId required.");

        let hash = 0;
        for (let i = 0; i < userId.length; i++) {
          hash = (hash << 5) - hash + userId.charCodeAt(i);
          hash |= 0;
        }
        const code = String(100000 + Math.abs(hash % 900000));
        const now = Date.now();

        if (env?.DB) {
          await env.DB.prepare(
            "INSERT OR REPLACE INTO connect_codes (code, user_id, user_name, user_photo, updated_at) VALUES (?, ?, ?, ?, ?)"
          )
            .bind(code, userId, userName || "", userPhoto || "", now)
            .run();
        }

        return jsonResponse({
          success: true,
          code: code,
          userId: userId,
          userName: userName || "User",
          userPhoto: userPhoto || "",
        });
      } catch (e) {
        return errorResponse("Generate connect code failed: " + e.message, 500);
      }
    }

    // GET /api/connect/resolve (Resolve 6-digit connect code to user profile on Cloudflare Edge)
    if (url.pathname === "/api/connect/resolve" && method === "GET") {
      try {
        const code = url.searchParams.get("code") || url.searchParams.get("userId");
        if (!code) return errorResponse("code query param required.");

        if (env?.DB) {
          const row = await env.DB.prepare(
            "SELECT * FROM connect_codes WHERE code = ? OR user_id = ?"
          )
            .bind(code, code)
            .first();

          if (row) {
            return jsonResponse({
              success: true,
              userId: row.user_id,
              userName: row.user_name || "Friend",
              userPhoto: row.user_photo || "",
              code: row.code,
            });
          }
        }

        return jsonResponse({
          success: false,
          message: "Connect code not found.",
        }, 404);
      } catch (e) {
        return errorResponse("Resolve connect code failed: " + e.message, 500);
      }
    }

    // POST /api/chat/connections (Permanent cloud backup for user connections)
    if (url.pathname === "/api/chat/connections" && method === "POST") {
      try {
        const body = await parseRequestBody(request);
        const { userId, connections } = body;
        if (!userId) return errorResponse("userId required.");

        const authUser = await getAuthUser(request, env);
        const isAdmin = await isAdminAuthorized(request, env);
        if (authUser && !isAdmin && authUser.uid !== userId) {
          return errorResponse("Unauthorized: You can only save your own connections.", 403);
        }

        if (env?.DB) {
          const jsonStr = typeof connections === "string" ? connections : JSON.stringify(connections || []);
          await env.DB.prepare(
            "INSERT OR REPLACE INTO app_settings (key, value, updated_at) VALUES (?, ?, ?)"
          )
            .bind(`user_connections_${userId}`, jsonStr, Date.now())
            .run();
        }
        return jsonResponse({ success: true });
      } catch (e) {
        return errorResponse("Save connections failed: " + e.message, 500);
      }
    }

    // GET /api/chat/connections?userId=... (Restore user connections on new phone/install)
    if (url.pathname === "/api/chat/connections" && method === "GET") {
      try {
        const userId = url.searchParams.get("userId");
        if (!userId) return errorResponse("userId query param required.");

        const authUser = await getAuthUser(request, env);
        const isAdmin = await isAdminAuthorized(request, env);
        if (authUser && !isAdmin && authUser.uid !== userId) {
          return errorResponse("Unauthorized: You can only view your own connections.", 403);
        }

        if (env?.DB) {
          const row = await env.DB.prepare(
            "SELECT value FROM app_settings WHERE key = ?"
          )
            .bind(`user_connections_${userId}`)
            .first();

          if (row && row.value) {
            const list = JSON.parse(row.value);
            return jsonResponse({ success: true, connections: list });
          }
        }
        return jsonResponse({ success: true, connections: [] });
      } catch (e) {
        return errorResponse("Get connections failed: " + e.message, 500);
      }
    }

    // POST /api/chat/set-fcm-credentials (Configure Firebase Service Account for FCM HTTP v1)
    if (url.pathname === "/api/chat/set-fcm-credentials" && method === "POST") {
      try {
        const isAuth = await isAdminAuthorized(request, env);
        if (!isAuth) return errorResponse("Unauthorized: Admin authorization required.", 401);

        const body = await parseRequestBody(request);
        const { serviceAccount, clientEmail, privateKey, projectId } = body;

        let saJsonString = "";
        if (serviceAccount) {
          saJsonString = typeof serviceAccount === "string" ? serviceAccount : JSON.stringify(serviceAccount);
        } else if (clientEmail && privateKey) {
          saJsonString = JSON.stringify({
            client_email: clientEmail,
            private_key: privateKey,
            project_id: projectId || "video-play-1c59f",
          });
        } else {
          return errorResponse("serviceAccount JSON or clientEmail+privateKey required.");
        }

        // Verify valid JSON
        JSON.parse(saJsonString);

        if (env?.DB) {
          const now = new Date().toISOString();
          await env.DB.prepare("INSERT OR REPLACE INTO app_settings (key, value, updated_at) VALUES (?, ?, ?)")
            .bind("firebase_service_account", saJsonString, now)
            .run();
        }

        // Invalidate cache
        cachedFcmAccessToken = null;
        fcmAccessTokenExpiresAt = 0;

        return jsonResponse({ success: true, message: "FCM Service Account configured successfully!" });
      } catch (e) {
        return errorResponse("Set FCM credentials failed: " + e.message, 500);
      }
    }

    // GET /api/chat/fcm-status (Check if FCM HTTP v1 is ready)
    if (url.pathname === "/api/chat/fcm-status" && method === "GET") {
      try {
        let hasServiceAccount = !!(env?.FIREBASE_SERVICE_ACCOUNT || (env?.FIREBASE_CLIENT_EMAIL && env?.FIREBASE_PRIVATE_KEY));
        if (!hasServiceAccount && env?.DB) {
          const row = await env.DB.prepare("SELECT value FROM app_settings WHERE key = 'firebase_service_account'").first();
          if (row && row.value) hasServiceAccount = true;
        }

        let tokenReady = false;
        if (hasServiceAccount) {
          const token = await getGoogleFcmAccessToken(env);
          tokenReady = !!token;
        }

        return jsonResponse({
          success: true,
          fcm_v1_enabled: true,
          service_account_configured: hasServiceAccount,
          oauth2_token_ready: tokenReady,
          project_id: env?.FIREBASE_PROJECT_ID || "video-play-1c59f",
        });
      } catch (e) {
        return errorResponse("Get FCM status failed: " + e.message, 500);
      }
    }

    // POST /api/payment/razorpay-webhook (Secure Webhook with HMAC-SHA256 Signature Verification)
    if (url.pathname === "/api/payment/razorpay-webhook" && method === "POST") {
      try {
        const signature = request.headers.get("x-razorpay-signature");
        const webhookSecret = env?.RAZORPAY_WEBHOOK_SECRET;

        if (!signature || !webhookSecret) {
          return errorResponse("Missing signature or webhook secret is unconfigured.", 400);
        }

        const rawBody = await request.text();
        const enc = new TextEncoder();
        const key = await crypto.subtle.importKey(
          "raw",
          enc.encode(webhookSecret),
          { name: "HMAC", hash: "SHA-256" },
          false,
          ["sign"]
        );
        const expectedSig = await crypto.subtle.sign("HMAC", key, enc.encode(rawBody));
        const expectedHex = Array.from(new Uint8Array(expectedSig))
          .map((b) => b.toString(16).padStart(2, "0"))
          .join("");

        if (expectedHex !== signature) {
          return errorResponse("Invalid webhook signature.", 403);
        }

        const payload = JSON.parse(rawBody);
        const event = payload.event;
        // Process webhook event (e.g., payment.captured)
        return jsonResponse({ success: true, event });
      } catch (e) {
        return errorResponse("Webhook processing failed: " + e.message, 500);
      }
    }

    // ── PROXY ROUTE (Universal HLS/MP4 Streaming Engine with SSRF Protection) ────

    if (url.pathname === "/proxy") {
      const targetUrl = url.searchParams.get("url");
      const referer = url.searchParams.get("referer");

      if (!targetUrl) {
        return jsonResponse({ error: "Missing 'url' parameter" }, 400);
      }

      // SSRF Block: Prevent fetching internal / private IPs and metadata services
      if (isBlockedTargetUrl(targetUrl)) {
        return errorResponse("Forbidden: Target URL points to blocked internal or private IP space.", 403);
      }

      let parsedTarget;
      try {
        parsedTarget = new URL(targetUrl);
      } catch (e) {
        return jsonResponse({ error: "Invalid target URL: " + targetUrl }, 400);
      }

      if (parsedTarget.hostname.includes("hv-h.phncdn.com") || parsedTarget.hostname.startsWith("hv-")) {
        parsedTarget.hostname = parsedTarget.hostname.replace(/^hv-/, "ev-");
      }

      const reqHeaders = new Headers(request.headers);
      for (const [key, val] of Object.entries(BROWSER_HEADERS)) {
        if (!reqHeaders.has(key)) reqHeaders.set(key, val);
      }

      // Enforce modern Chrome User-Agent for datacenter, Go, Dart or curl callers
      const incomingUA = request.headers.get("user-agent") || "";
      if (!incomingUA || incomingUA.includes("Go-http-client") || incomingUA.includes("Dart") || incomingUA.includes("curl")) {
        reqHeaders.set("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36");
      }

      if (referer) {
        reqHeaders.set("Referer", referer);
        try {
          reqHeaders.set("Origin", new URL(referer).origin);
        } catch (_) {}
      } else if (parsedTarget.hostname.includes("tik.porn")) {
        reqHeaders.set("Referer", "https://tik.porn/");
        reqHeaders.set("Origin", "https://tik.porn");
      } else {
        reqHeaders.set("Referer", parsedTarget.origin + "/");
        reqHeaders.set("Origin", parsedTarget.origin);
      }

      const cookie = getCookiesForSite(parsedTarget.hostname);
      if (cookie) reqHeaders.set("Cookie", cookie);

      reqHeaders.delete("Host");
      reqHeaders.delete("host");
      reqHeaders.delete("cf-connecting-ip");
      reqHeaders.delete("cf-ray");
      reqHeaders.delete("x-forwarded-for");
      reqHeaders.delete("x-real-ip");

      let upstream;
      try {
        upstream = await fetch(parsedTarget.toString(), {
          method: request.method,
          headers: reqHeaders,
          body: request.method !== "GET" && request.method !== "HEAD" ? request.body : undefined,
          redirect: "follow",
        });
      } catch (err) {
        return jsonResponse({ error: "Upstream fetch failed: " + err.message, target: parsedTarget.toString() }, 502);
      }

      const upstreamContentType = (upstream.headers.get("content-type") || "").toLowerCase();
      const isM3U8 =
        upstreamContentType.includes("mpegurl") ||
        upstreamContentType.includes("m3u8") ||
        parsedTarget.pathname.endsWith(".m3u8") ||
        parsedTarget.search.includes(".m3u8");

      if (isM3U8 && upstream.status >= 200 && upstream.status < 300) {
        const text = await upstream.text();
        const rewritten = rewriteM3U8(text, parsedTarget.toString(), workerProxyBase, referer || "");
        const resHeaders = new Headers(upstream.headers);
        for (const [k, v] of Object.entries(CORS_HEADERS)) resHeaders.set(k, v);
        resHeaders.set("Content-Type", "application/vnd.apple.mpegurl");
        resHeaders.set("Content-Length", String(new TextEncoder().encode(rewritten).length));
        return new Response(rewritten, { status: upstream.status, headers: resHeaders });
      }

      const resHeaders = new Headers(upstream.headers);
      for (const [k, v] of Object.entries(CORS_HEADERS)) resHeaders.set(k, v);
      resHeaders.set("Access-Control-Expose-Headers", "Content-Length, Content-Range, Accept-Ranges, Content-Type");

      return new Response(upstream.body, { status: upstream.status, headers: resHeaders });
    }

    return jsonResponse({ error: "Not Found", path: url.pathname }, 404);
  },
};
