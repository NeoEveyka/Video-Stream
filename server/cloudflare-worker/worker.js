import { connect } from "cloudflare:sockets";

/**
 * ============================================================
 *  TeraStream Universal Cloudflare Edge Backend & Web Admin v5.0
 *  Features:
 *    - Full Glassmorphic Web Admin Panel UI (Served at / and /admin)
 *    - Cloudflare D1 Serverless SQL Database Full Integration
 *    - Edge JWT Auth & Environment-Configured Secrets
 *    - Admin Management APIs: Users, Stream Links, Albums, Coupons, Config, Wallet, SQL Console
 *    - Client REST APIs: Auth, OTP, Profile, Links, Wallet, Razorpay, Proxy Streaming
 * ============================================================
 */

const ADMIN_AUTHORIZED_EMAILS = [
  "jupiterbania472@gmail.com",
  "jupiterbania009@gmail.com",
  "baniarohan009@gmail.com",
  "heyeveyka@gmail.com"
];

function configError(name) {
  const err = new Error(`Server misconfigured: ${name} is not set.`);
  err.isConfigError = true;
  return err;
}

function getJwtSecret(env) {
  const secret = env?.JWT_SECRET ? String(env.JWT_SECRET).trim() : "";
  if (!secret) throw configError("JWT_SECRET");
  return secret;
}

function getMasterAdminPin(env) {
  const pin = env?.ADMIN_MASTER_PIN ? String(env.ADMIN_MASTER_PIN).trim() : "";
  if (!pin) throw configError("ADMIN_MASTER_PIN");
  return pin;
}

function getGmailSender(env) {
  const sender = env?.GMAIL_SENDER ? String(env.GMAIL_SENDER).trim() : "";
  if (!sender) throw configError("GMAIL_SENDER");
  return sender;
}

function getGmailAppPass(env) {
  const envPass = env?.GMAIL_APP_PASS?.replace(/\s+/g, "");
  if (envPass && envPass.length >= 16) {
    return envPass;
  }
  throw configError("GMAIL_APP_PASS");
}

function getResendApiKey(env) {
  const key = env?.RESEND_API_KEY ? String(env.RESEND_API_KEY).trim() : "";
  if (!key) throw configError("RESEND_API_KEY");
  return key;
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

// ── In-Memory Rate Limiter (Edge Sliding-Window with Pruning) ─────────────────
const rateLimitMap = new Map();
const RATE_LIMIT_MAX_ENTRIES = 5000;

function pruneRateLimitMap(now) {
  for (const [k, v] of rateLimitMap.entries()) {
    if (now > v.resetTime) {
      rateLimitMap.delete(k);
    }
  }
  if (rateLimitMap.size > RATE_LIMIT_MAX_ENTRIES) {
    const excess = rateLimitMap.size - RATE_LIMIT_MAX_ENTRIES;
    let removed = 0;
    for (const k of rateLimitMap.keys()) {
      rateLimitMap.delete(k);
      removed++;
      if (removed >= excess) break;
    }
  }
}

function checkRateLimit(key, maxRequests = 10, windowMs = 60000) {
  const now = Date.now();
  if (rateLimitMap.size > 1000) {
    pruneRateLimitMap(now);
  }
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
function isBlockedIPv4Parts(ipParts) {
  if (ipParts.length !== 4 || !ipParts.every((p) => Number.isInteger(p) && p >= 0 && p <= 255)) {
    return false;
  }
  if (ipParts[0] === 0) return true; // 0.0.0.0/8
  if (ipParts[0] === 10) return true; // 10.0.0.0/8
  if (ipParts[0] === 100 && ipParts[1] >= 64 && ipParts[1] <= 127) return true; // 100.64.0.0/10 (CGNAT)
  if (ipParts[0] === 127) return true; // 127.0.0.0/8
  if (ipParts[0] === 169 && ipParts[1] === 254) return true; // 169.254.0.0/16
  if (ipParts[0] === 172 && ipParts[1] >= 16 && ipParts[1] <= 31) return true; // 172.16.0.0/12
  if (ipParts[0] === 192 && ipParts[1] === 0 && ipParts[2] === 0) return true; // 192.0.0.0/24
  if (ipParts[0] === 192 && ipParts[1] === 168) return true; // 192.168.0.0/16
  if (ipParts[0] === 198 && (ipParts[1] === 18 || ipParts[1] === 19)) return true; // 198.18.0.0/15
  if (ipParts[0] >= 224) return true; // Multicast & Reserved (224.0.0.0/4+)
  return false;
}

function isBlockedIPv6Host(rawHost) {
  const host = rawHost.replace(/^\[|\]$/g, "").toLowerCase();
  if (!host.includes(":")) return false;
  const cleanHost = host.split("%")[0]; // Strip zone ID
  if (cleanHost === "::" || cleanHost === "::1" || cleanHost === "0:0:0:0:0:0:0:1" || cleanHost === "0:0:0:0:0:0:0:0") {
    return true;
  }
  // Unique Local (fc00::/7), Link-Local (fe80::/10), Multicast (ff00::/8)
  if (/^(fc|fd|fe8|fe9|fea|feb|ff)/i.test(cleanHost)) {
    return true;
  }
  // IPv4-mapped IPv6 (e.g., ::ffff:127.0.0.1 or ::ffff:7f00:1)
  if (cleanHost.startsWith("::ffff:")) {
    const mapped = cleanHost.slice(7);
    if (mapped.includes(".")) {
      const parts = mapped.split(".").map((s) => Number(s));
      if (isBlockedIPv4Parts(parts)) return true;
    } else {
      const hexParts = mapped.split(":");
      if (hexParts.length === 2) {
        const hi = parseInt(hexParts[0], 16);
        const lo = parseInt(hexParts[1], 16);
        if (!isNaN(hi) && !isNaN(lo)) {
          const ipv4 = [(hi >> 8) & 0xff, hi & 0xff, (lo >> 8) & 0xff, lo & 0xff];
          if (isBlockedIPv4Parts(ipv4)) return true;
        }
      }
    }
    return true; // Block all IPv4-mapped IPv6 literals by default
  }
  return false;
}

function isBlockedTargetUrl(targetUrlStr) {
  try {
    const parsed = new URL(targetUrlStr);
    if (parsed.protocol !== "http:" && parsed.protocol !== "https:") {
      return true;
    }
    const rawHost = parsed.hostname.toLowerCase();
    const host = rawHost.replace(/^\[|\]$/g, "");
    if (
      !host ||
      host === "localhost" ||
      host === "127.0.0.1" ||
      host === "0.0.0.0" ||
      host === "::1" ||
      host === "::" ||
      host === "169.254.169.254" ||
      host === "metadata.google.internal" ||
      host.endsWith(".local") ||
      host.endsWith(".internal") ||
      host.endsWith(".localhost")
    ) {
      return true;
    }
    if (isBlockedIPv6Host(rawHost)) {
      return true;
    }
    // Block integer/hex/octal IPv4 obfuscation if not already normalized
    if (/^\d+$/.test(host) || /^0x[0-9a-f]+$/i.test(host)) {
      return true;
    }
    const dotParts = host.split(".");
    if (dotParts.length === 4 && dotParts.every((p) => /^(0x[0-9a-f]+|0[0-7]*|\d+)$/i.test(p))) {
      const parsedOctets = dotParts.map((p) => {
        if (/^0x/i.test(p)) return parseInt(p, 16);
        if (/^0[0-7]+$/.test(p)) return parseInt(p, 8);
        return parseInt(p, 10);
      });
      if (isBlockedIPv4Parts(parsedOctets)) return true;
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

function timingSafeEqualStr(a, b) {
  if (typeof a !== "string" || typeof b !== "string") return false;
  const enc = new TextEncoder();
  const bufA = enc.encode(a);
  const bufB = enc.encode(b);
  if (bufA.length !== bufB.length) {
    let diff = bufA.length ^ bufB.length;
    const len = Math.max(bufA.length, bufB.length);
    for (let i = 0; i < len; i++) {
      diff |= (bufA[i % (bufA.length || 1)] || 0) ^ (bufB[i % (bufB.length || 1)] || 0);
    }
    return diff === 0 && false;
  }
  if (typeof crypto.subtle.timingSafeEqual === "function") {
    return crypto.subtle.timingSafeEqual(bufA, bufB);
  }
  let diff = 0;
  for (let i = 0; i < bufA.length; i++) {
    diff |= bufA[i] ^ bufB[i];
  }
  return diff === 0;
}

function generateRandomSaltHex(byteLen = 16) {
  const bytes = new Uint8Array(byteLen);
  crypto.getRandomValues(bytes);
  return Array.from(bytes)
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

function generateSecureOtp() {
  const arr = new Uint32Array(1);
  // Rejection sampling to avoid modulo bias (4294000000 is divisible by 900000? 4771 * 900000 = 4293900000)
  const limit = 4293900000;
  let val = 0;
  do {
    crypto.getRandomValues(arr);
    val = arr[0];
  } while (val >= limit);
  return String(100000 + (val % 900000));
}

async function derivePbkdf2Hex(passwordInput, saltStr, iterations = 50000) {
  const enc = new TextEncoder();
  const keyMaterial = await crypto.subtle.importKey(
    "raw",
    enc.encode(passwordInput),
    { name: "PBKDF2" },
    false,
    ["deriveBits"]
  );
  const derivedBits = await crypto.subtle.deriveBits(
    {
      name: "PBKDF2",
      salt: enc.encode(saltStr),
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

async function hashPassword(password, salt = null, iterations = 50000) {
  const actualSalt = salt || generateRandomSaltHex(16);
  const hex = await derivePbkdf2Hex(password, actualSalt, iterations);
  return `${actualSalt}:${hex}`;
}

async function verifyPassword(password, storedHash) {
  if (!storedHash || typeof storedHash !== "string") return false;
  // Modern per-user salted format: "<salt>:<hexHash>"
  if (storedHash.includes(":")) {
    const [salt, expectedHex] = storedHash.split(":");
    if (!salt || !expectedHex) return false;
    const derived = await derivePbkdf2Hex(password, salt, 50000);
    return timingSafeEqualStr(derived, expectedHex);
  }
  // Backward compatibility for legacy static "linkstream_salt" hashes (50,000 & 10,000 iterations)
  const modernLegacy = await derivePbkdf2Hex(password + "linkstream_salt", "linkstream_salt", 50000);
  if (timingSafeEqualStr(modernLegacy, storedHash)) return true;
  const oldLegacy = await derivePbkdf2Hex(password + "linkstream_salt", "linkstream_salt", 10000);
  if (timingSafeEqualStr(oldLegacy, storedHash)) return true;
  return false;
}

async function createJWT(payload, secret) {
  if (!secret) throw configError("JWT_SECRET");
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

async function verifyJWT(token, secret) {
  if (!secret) throw configError("JWT_SECRET");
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
  if (!authHeader.startsWith("Bearer ")) return false;

  const token = authHeader.substring(7).trim();
  if (!token) return false;

  const jwtSecret = getJwtSecret(env);
  const decoded = await verifyJWT(token, jwtSecret);
  if (!decoded) return false;

  const authorizedEmails = (
    env?.ADMIN_AUTHORIZED_EMAILS
      ? env.ADMIN_AUTHORIZED_EMAILS.split(",")
      : ADMIN_AUTHORIZED_EMAILS
  ).map((e) => e.trim().toLowerCase());

  const email = String(decoded.email || "").trim().toLowerCase();
  return Boolean(decoded.isAdmin === true || (email && authorizedEmails.includes(email)));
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
  wallets: new Map(),
  walletTransactions: new Map(),
  withdrawals: new Map(),
  paymentOrders: new Map(),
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
      total_earnings REAL DEFAULT 0.0,
      total_withdrawn REAL DEFAULT 0.0,
      coins INTEGER DEFAULT 0,
      updated_at TEXT NOT NULL
    );`,
    `CREATE TABLE IF NOT EXISTS wallet_transactions (
      id TEXT PRIMARY KEY,
      user_id TEXT NOT NULL,
      amount REAL NOT NULL,
      type TEXT NOT NULL,
      title TEXT NOT NULL,
      description TEXT DEFAULT '',
      status TEXT DEFAULT 'success',
      payment_id TEXT DEFAULT '',
      order_id TEXT DEFAULT '',
      created_at TEXT NOT NULL
    );`,
    `CREATE INDEX IF NOT EXISTS idx_wallet_tx_user ON wallet_transactions(user_id, created_at);`,
    `CREATE INDEX IF NOT EXISTS idx_wallet_tx_payment ON wallet_transactions(payment_id);`,
    `CREATE TABLE IF NOT EXISTS withdrawals (
      id TEXT PRIMARY KEY,
      user_id TEXT NOT NULL,
      user_name TEXT DEFAULT '',
      user_email TEXT DEFAULT '',
      amount REAL NOT NULL,
      upi_id TEXT DEFAULT '',
      bank_details TEXT DEFAULT '',
      account_holder_name TEXT DEFAULT '',
      bank_name TEXT DEFAULT '',
      account_number TEXT DEFAULT '',
      ifsc_code TEXT DEFAULT '',
      status TEXT DEFAULT 'pending',
      rejection_reason TEXT DEFAULT '',
      transaction_hash TEXT DEFAULT '',
      created_at TEXT NOT NULL,
      processed_at TEXT DEFAULT NULL
    );`,
    `CREATE INDEX IF NOT EXISTS idx_withdrawals_user ON withdrawals(user_id, created_at);`,
    `CREATE TABLE IF NOT EXISTS payment_orders (
      order_id TEXT PRIMARY KEY,
      user_id TEXT NOT NULL,
      amount_paise INTEGER NOT NULL,
      amount_inr REAL NOT NULL,
      currency TEXT DEFAULT 'INR',
      purpose TEXT DEFAULT 'wallet_topup',
      album_id TEXT DEFAULT '',
      status TEXT DEFAULT 'created',
      payment_id TEXT DEFAULT '',
      created_at TEXT NOT NULL,
      paid_at TEXT DEFAULT NULL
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
  const migrations = [
    "ALTER TABLE wallets ADD COLUMN total_earnings REAL DEFAULT 0.0;",
    "ALTER TABLE wallets ADD COLUMN total_withdrawn REAL DEFAULT 0.0;",
  ];
  for (const m of migrations) {
    try {
      await db.prepare(m).run();
    } catch (_) {}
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
  <title>CNEVOZ — 4K Stream Engine, Watch Party & Private E2EE Chat</title>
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
    html {
      scroll-behavior: smooth;
    }
    body {
      background-color: #070b14;
      background-image: 
        radial-gradient(at 0% 0%, rgba(99, 102, 241, 0.18) 0px, transparent 50%),
        radial-gradient(at 100% 0%, rgba(236, 72, 153, 0.14) 0px, transparent 50%),
        radial-gradient(at 50% 100%, rgba(6, 182, 212, 0.14) 0px, transparent 50%);
      background-attachment: fixed;
      color: #f8fafc;
    }
    .glass-panel {
      background: rgba(15, 23, 42, 0.75);
      backdrop-filter: blur(16px);
      -webkit-backdrop-filter: blur(16px);
      border: 1px solid rgba(255, 255, 255, 0.08);
      box-shadow: 0 20px 40px -15px rgba(0, 0, 0, 0.7);
    }
    .glass-card {
      background: rgba(30, 41, 59, 0.5);
      backdrop-filter: blur(12px);
      border: 1px solid rgba(255, 255, 255, 0.07);
      transition: all 0.25s ease;
    }
    .glass-card:hover {
      border-color: rgba(99, 102, 241, 0.5);
      transform: translateY(-3px);
      box-shadow: 0 14px 28px -10px rgba(99, 102, 241, 0.35);
    }
    .glow-btn {
      background: linear-gradient(135deg, #6366f1 0%, #8b5cf6 50%, #d946ef 100%);
      box-shadow: 0 0 20px rgba(99, 102, 241, 0.4);
      transition: all 0.3s ease;
    }
    .glow-btn:hover {
      box-shadow: 0 0 32px rgba(139, 92, 246, 0.75);
      transform: scale(1.02);
    }
    @keyframes floatSlow {
      0%, 100% { transform: translateY(0px); }
      50% { transform: translateY(-7px); }
    }
    @keyframes pulseGlow {
      0%, 100% { box-shadow: 0 0 15px rgba(99, 102, 241, 0.35); }
      50% { box-shadow: 0 0 32px rgba(168, 85, 247, 0.65); }
    }
    .animate-float {
      animation: floatSlow 4s ease-in-out infinite;
    }
    .glow-pulse {
      animation: pulseGlow 3s infinite;
    }
    .text-gradient {
      background: linear-gradient(135deg, #818cf8 0%, #c084fc 50%, #f472b6 100%);
      -webkit-background-clip: text;
      -webkit-text-fill-color: transparent;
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
    #mainApp {
      display: none !important;
    }
    #mainApp.admin-active {
      display: flex !important;
    }
    .tab-pane {
      display: none;
      opacity: 0;
      transform: translateY(10px);
      transition: opacity 0.3s ease, transform 0.3s ease;
    }
    .tab-pane.active {
      display: block;
      opacity: 1;
      transform: translateY(0);
    }
    .demo-view { display: none; }
    .demo-view.active { display: block; }
    .no-scrollbar::-webkit-scrollbar { display: none; }
    .no-scrollbar { -ms-overflow-style: none; scrollbar-width: none; }
    @keyframes fadeSlideIn {
      from { opacity: 0; transform: translateY(12px); }
      to { opacity: 1; transform: translateY(0); }
    }
    .tab-pane.active {
      animation: fadeSlideIn 0.35s ease forwards;
    }
    .seg-tab-btn.active-tab {
      background: linear-gradient(135deg, #6366f1 0%, #8b5cf6 100%);
      color: #fff;
      box-shadow: 0 4px 14px -2px rgba(99, 102, 241, 0.45);
    }
    .dock-btn.active-dock {
      color: #818cf8;
    }
  </style>
</head>
<body class="min-h-screen flex flex-col font-sans selection:bg-indigo-500 selection:text-white">

  <!-- ======================================================== -->
  <!-- PUBLIC SHOWCASE & USER PORTAL (PROPER STRUCTURED MOBILE UI)-->
  <!-- ======================================================== -->
  <div id="publicShowcase" class="flex-1 flex flex-col min-h-screen pb-24 md:pb-12">
    
    <!-- STICKY TOP NAVIGATION BAR -->
    <header class="sticky top-0 z-40 bg-slate-950/90 backdrop-blur-xl border-b border-slate-800/80 px-4 py-3 sm:px-8 transition-all">
      <div class="max-w-5xl mx-auto flex items-center justify-between">
        <!-- BRAND -->
        <a href="javascript:switchShowcaseTab('features')" class="flex items-center gap-2.5 group">
          <div class="w-9 h-9 rounded-xl bg-gradient-to-tr from-indigo-500 via-purple-600 to-pink-500 flex items-center justify-center shadow-lg shadow-indigo-500/30 text-white text-base group-hover:scale-105 transition-all">
            <i class="fa-solid fa-play"></i>
          </div>
          <div>
            <div class="font-extrabold text-white text-base tracking-wider flex items-center gap-1.5">
              CNEVOZ
              <span class="text-[9px] uppercase font-mono px-1.5 py-0.5 rounded-full bg-emerald-500/20 text-emerald-400 border border-emerald-500/30 flex items-center gap-1">
                <span class="w-1.5 h-1.5 rounded-full bg-emerald-400 animate-ping"></span>
                v1.5.4
              </span>
            </div>
            <div class="text-[10px] text-slate-400 hidden sm:block">Universal Stream Engine & E2EE Chat</div>
          </div>
        </a>

        <!-- TOP ACTIONS -->
        <div class="flex items-center gap-2">
          <!-- Direct download pill -->
          <a id="navDownloadBtn" href="https://github.com/NeoEveyka/EV-Public/releases/download/v1.5.4/CNEVOZ-v1.5.4.apk" class="px-3.5 py-1.5 rounded-xl bg-indigo-600 hover:bg-indigo-500 text-white text-xs font-bold flex items-center gap-1.5 shadow-md shadow-indigo-600/30 transition-all hover:scale-105">
            <i class="fa-solid fa-download"></i>
            <span>Download APK</span>
          </a>

          <!-- User / Admin State Container -->
          <div id="navAuthState">
            <!-- Dynamically populated: Sign In button OR User Chip OR Admin Portal button -->
          </div>
        </div>
      </div>
    </header>

    <!-- HERO SECTION -->
    <section class="relative px-4 pt-6 pb-6 sm:pt-10 sm:pb-8 max-w-4xl mx-auto w-full text-center">
      <div class="inline-flex items-center gap-2 px-3.5 py-1 rounded-full bg-indigo-500/10 border border-indigo-500/30 text-indigo-300 text-[11px] font-semibold mb-3 animate-float">
        <i class="fa-solid fa-sparkles text-amber-400"></i>
        <span>Universal 4K Player • Private E2EE Chat • Watch Party</span>
      </div>

      <h1 class="text-2xl sm:text-4xl md:text-5xl font-black text-white tracking-tight leading-tight mb-2">
        Stream Anything.<br>
        <span class="text-gradient">Watch Together in Private.</span>
      </h1>

      <p class="text-xs sm:text-sm text-slate-300 max-w-xl mx-auto leading-relaxed mb-5 px-2">
        Ultra-fast hardware-accelerated 4K playback, frame-perfect synchronized watch parties with friends, and zero-knowledge encrypted messaging — built into a modern, native Android app with zero annoying ads.
      </p>

      <!-- HERO BUTTONS (MOBILE FIRST DUAL ROW) -->
      <div class="flex flex-col sm:flex-row items-center justify-center gap-2.5 max-w-sm mx-auto">
        <a id="heroDownloadBtn" href="https://github.com/NeoEveyka/EV-Public/releases/download/v1.5.4/CNEVOZ-v1.5.4.apk" class="w-full sm:w-auto px-6 py-3 rounded-xl glow-btn text-white font-extrabold text-xs sm:text-sm flex items-center justify-center gap-2 shadow-lg shadow-indigo-600/30 glow-pulse">
          <i class="fa-solid fa-download"></i>
          <span>Direct Download APK (Latest)</span>
        </a>
        <button onclick="switchShowcaseTab('auth')" class="w-full sm:w-auto px-5 py-3 rounded-xl glass-panel hover:bg-slate-800 text-slate-200 font-semibold text-xs sm:text-sm flex items-center justify-center gap-2 border border-slate-700 transition-all">
          <i class="fa-solid fa-user-lock text-indigo-400"></i>
          <span>Sign In / Register</span>
        </button>
      </div>
    </section>

    <!-- PROPER STRUCTURED APP TAB SWITCHER (MOBILE-FIRST SEGMENTED BAR) -->
    <div class="px-4 mb-6 sticky top-14 z-30 max-w-xl mx-auto w-full">
      <div class="p-1.5 rounded-2xl bg-slate-900/95 backdrop-blur-xl border border-slate-800/90 shadow-2xl flex items-center justify-between text-xs font-bold overflow-x-auto no-scrollbar gap-1">
        <button onclick="switchShowcaseTab('features')" id="seg-features" class="seg-tab-btn flex-1 py-2 px-2.5 rounded-xl text-white bg-gradient-to-r from-indigo-600 to-purple-600 shadow-md shadow-indigo-600/30 flex items-center justify-center gap-1.5 transition-all whitespace-nowrap">
          <i class="fa-solid fa-bolt"></i>
          <span>Features</span>
        </button>
        <button onclick="switchShowcaseTab('security')" id="seg-security" class="seg-tab-btn flex-1 py-2 px-2.5 rounded-xl text-slate-400 hover:text-white flex items-center justify-center gap-1.5 transition-all whitespace-nowrap">
          <i class="fa-solid fa-shield-halved"></i>
          <span>Security</span>
        </button>
        <button onclick="switchShowcaseTab('howitworks')" id="seg-howitworks" class="seg-tab-btn flex-1 py-2 px-2.5 rounded-xl text-slate-400 hover:text-white flex items-center justify-center gap-1.5 transition-all whitespace-nowrap">
          <i class="fa-solid fa-gears"></i>
          <span>Guide</span>
        </button>
        <button onclick="switchShowcaseTab('download')" id="seg-download" class="seg-tab-btn flex-1 py-2 px-2.5 rounded-xl text-slate-400 hover:text-white flex items-center justify-center gap-1.5 transition-all whitespace-nowrap">
          <i class="fa-solid fa-download"></i>
          <span>Download</span>
        </button>
        <button onclick="switchShowcaseTab('auth')" id="seg-auth" class="seg-tab-btn flex-1 py-2 px-2.5 rounded-xl text-slate-400 hover:text-white flex items-center justify-center gap-1.5 transition-all whitespace-nowrap">
          <i class="fa-solid fa-user"></i>
          <span>Account</span>
        </button>
      </div>
    </div>

    <!-- MAIN STRUCTURED CONTENT CONTAINER -->
    <main class="flex-1 max-w-4xl mx-auto w-full px-4">

      <!-- ============================================== -->
      <!-- TAB 1: FEATURES & INTERACTIVE APP SIMULATOR     -->
      <!-- ============================================== -->
      <div id="tabPane-features" class="tab-pane active space-y-6">
        
        <!-- INTERACTIVE LIVE APP PREVIEW CARD -->
        <div class="glass-panel p-5 sm:p-6 rounded-3xl border border-indigo-500/30 relative overflow-hidden">
          <div class="flex items-center justify-between mb-4">
            <div>
              <div class="text-[10px] font-bold uppercase tracking-wider text-indigo-400">Live Interactive Demo</div>
              <h3 class="text-lg font-bold text-white">CNEVOZ Android App Interface</h3>
            </div>
            <span class="px-2.5 py-0.5 rounded-full bg-emerald-500/10 border border-emerald-500/30 text-emerald-400 text-[10px] font-mono font-bold flex items-center gap-1">
              <span class="w-1.5 h-1.5 rounded-full bg-emerald-400 animate-ping"></span>
              Live Preview
            </span>
          </div>

          <!-- DEMO SWITCHER PILLS -->
          <div class="grid grid-cols-2 sm:grid-cols-4 gap-2 mb-4">
            <button onclick="switchAppDemo('player')" id="demoBtn-player" class="demo-pill py-2 px-3 rounded-xl bg-indigo-600 text-white text-xs font-bold flex items-center justify-center gap-1.5 shadow-sm transition-all">
              <i class="fa-solid fa-film"></i>
              <span>4K Player</span>
            </button>
            <button onclick="switchAppDemo('chat')" id="demoBtn-chat" class="demo-pill py-2 px-3 rounded-xl bg-slate-900 border border-slate-700 text-slate-400 hover:text-white text-xs font-bold flex items-center justify-center gap-1.5 transition-all">
              <i class="fa-solid fa-lock"></i>
              <span>E2EE Chat</span>
            </button>
            <button onclick="switchAppDemo('party')" id="demoBtn-party" class="demo-pill py-2 px-3 rounded-xl bg-slate-900 border border-slate-700 text-slate-400 hover:text-white text-xs font-bold flex items-center justify-center gap-1.5 transition-all">
              <i class="fa-solid fa-users"></i>
              <span>Watch Party</span>
            </button>
            <button onclick="switchAppDemo('vault')" id="demoBtn-vault" class="demo-pill py-2 px-3 rounded-xl bg-slate-900 border border-slate-700 text-slate-400 hover:text-white text-xs font-bold flex items-center justify-center gap-1.5 transition-all">
              <i class="fa-solid fa-vault"></i>
              <span>Vault</span>
            </button>
          </div>

          <!-- PHONE SCREEN CONTAINER (SIMULATOR) -->
          <div class="rounded-2xl bg-slate-950 border border-slate-800 p-4 shadow-inner relative overflow-hidden min-h-[200px]">
            
            <!-- DEMO VIEW 1: 4K PLAYER -->
            <div id="demoView-player" class="demo-view block space-y-3">
              <div class="aspect-video bg-gradient-to-tr from-slate-900 via-indigo-950 to-slate-900 rounded-xl relative overflow-hidden border border-slate-800 flex items-center justify-center">
                <div class="absolute top-2 left-2 flex items-center gap-1.5">
                  <span class="px-2 py-0.5 rounded bg-black/70 text-indigo-300 font-mono text-[10px] font-bold border border-indigo-500/30">4K 60FPS</span>
                  <span class="px-2 py-0.5 rounded bg-black/70 text-emerald-400 font-mono text-[10px] font-bold border border-emerald-500/30">HLS Adaptive</span>
                </div>
                <div class="w-12 h-12 rounded-full bg-indigo-600/90 text-white flex items-center justify-center text-lg shadow-lg shadow-indigo-600/40 animate-pulse">
                  <i class="fa-solid fa-play ml-0.5"></i>
                </div>
                <div class="absolute bottom-2 left-2 right-2 flex items-center justify-between text-[10px] text-slate-300 font-mono">
                  <span>14:32 / 45:10</span>
                  <span class="text-indigo-400">Hardware Accel: ON</span>
                </div>
              </div>
              <div class="flex items-center justify-between text-xs text-slate-300">
                <div class="flex items-center gap-2">
                  <span class="w-2 h-2 rounded-full bg-emerald-400"></span>
                  <span class="font-bold text-white">Ultra-Smooth Playback Engine</span>
                </div>
                <span class="text-slate-500 text-[11px]">Gesture Controls • PiP • Background Audio</span>
              </div>
            </div>

            <!-- DEMO VIEW 2: E2EE CHAT -->
            <div id="demoView-chat" class="demo-view hidden space-y-2.5">
              <div class="p-2.5 rounded-xl bg-slate-900 border border-emerald-500/30 flex items-center justify-between">
                <div class="flex items-center gap-2">
                  <div class="w-7 h-7 rounded-lg bg-emerald-500/20 text-emerald-400 flex items-center justify-center text-xs">
                    <i class="fa-solid fa-lock"></i>
                  </div>
                  <div>
                    <div class="text-xs font-bold text-white">Zero-Knowledge Encrypted Chat</div>
                    <div class="text-[10px] text-slate-400">E2EE Key Pair Active • Zero Server Logs</div>
                  </div>
                </div>
                <span class="text-[10px] px-2 py-0.5 rounded bg-emerald-500/20 text-emerald-300 font-mono font-bold">Secured</span>
              </div>
              <div class="space-y-2 text-xs">
                <div class="p-2.5 rounded-2xl rounded-tl-none bg-slate-800 text-slate-200 max-w-[85%] border border-slate-700">
                  Hey! Watch party room code send kiya hai, connect ho jao 🍿
                </div>
                <div class="p-2.5 rounded-2xl rounded-tr-none bg-indigo-600 text-white max-w-[85%] ml-auto border border-indigo-500">
                  <div class="flex items-center gap-2">
                    <i class="fa-solid fa-microphone text-xs"></i>
                    <div class="h-1.5 flex-1 bg-indigo-400/40 rounded-full overflow-hidden">
                      <div class="h-full bg-white w-2/3"></div>
                    </div>
                    <span class="text-[10px] font-mono">0:14</span>
                  </div>
                </div>
              </div>
            </div>

            <!-- DEMO VIEW 3: WATCH PARTY -->
            <div id="demoView-party" class="demo-view hidden space-y-3">
              <div class="p-2.5 rounded-xl bg-purple-950/50 border border-purple-500/40 flex items-center justify-between">
                <div class="flex items-center gap-2">
                  <div class="w-7 h-7 rounded-lg bg-purple-500/20 text-purple-400 flex items-center justify-center text-xs">
                    <i class="fa-solid fa-users"></i>
                  </div>
                  <div>
                    <div class="text-xs font-bold text-white">Live Synchronized Watch Room</div>
                    <div class="text-[10px] text-purple-300">Room: #CNEVOZ-770 • 3 Watching</div>
                  </div>
                </div>
                <span class="text-[10px] px-2 py-0.5 rounded bg-purple-500/20 text-purple-300 font-mono font-bold">Sync: 0.0ms</span>
              </div>
              <div class="grid grid-cols-3 gap-2 text-center text-xs">
                <div class="p-2 rounded-xl bg-slate-900 border border-slate-800">
                  <div class="w-8 h-8 mx-auto rounded-full bg-indigo-600 text-white font-bold flex items-center justify-center text-xs mb-1">R</div>
                  <div class="text-[11px] font-bold text-white truncate">Rohan (Host)</div>
                  <div class="text-[9px] text-emerald-400">Synced 4K</div>
                </div>
                <div class="p-2 rounded-xl bg-slate-900 border border-slate-800">
                  <div class="w-8 h-8 mx-auto rounded-full bg-pink-600 text-white font-bold flex items-center justify-center text-xs mb-1">J</div>
                  <div class="text-[11px] font-bold text-white truncate">Jupiter</div>
                  <div class="text-[9px] text-emerald-400">Mic Active 🎙️</div>
                </div>
                <div class="p-2 rounded-xl bg-slate-900 border border-slate-800">
                  <div class="w-8 h-8 mx-auto rounded-full bg-purple-600 text-white font-bold flex items-center justify-center text-xs mb-1">A</div>
                  <div class="text-[11px] font-bold text-white truncate">Alex</div>
                  <div class="text-[9px] text-emerald-400">Reacting 🔥</div>
                </div>
              </div>
            </div>

            <!-- DEMO VIEW 4: MEDIA VAULT -->
            <div id="demoView-vault" class="demo-view hidden space-y-3">
              <div class="p-2.5 rounded-xl bg-amber-950/50 border border-amber-500/40 flex items-center justify-between">
                <div class="flex items-center gap-2">
                  <div class="w-7 h-7 rounded-lg bg-amber-500/20 text-amber-400 flex items-center justify-center text-xs">
                    <i class="fa-solid fa-vault"></i>
                  </div>
                  <div>
                    <div class="text-xs font-bold text-white">Private Media Vault & Albums</div>
                    <div class="text-[10px] text-amber-300">Biometric / Master PIN Protected</div>
                  </div>
                </div>
                <span class="text-[10px] px-2 py-0.5 rounded bg-amber-500/20 text-amber-300 font-mono font-bold">Locked 🔒</span>
              </div>
              <div class="grid grid-cols-2 gap-2 text-xs">
                <div class="p-2.5 rounded-xl bg-slate-900 border border-slate-800 flex items-center gap-2">
                  <i class="fa-solid fa-folder-closed text-amber-400 text-base"></i>
                  <div>
                    <div class="font-bold text-white text-[11px]">Anime Vault</div>
                    <div class="text-[9px] text-slate-500">24 Saved Episodes</div>
                  </div>
                </div>
                <div class="p-2.5 rounded-xl bg-slate-900 border border-slate-800 flex items-center gap-2">
                  <i class="fa-solid fa-folder-closed text-pink-400 text-base"></i>
                  <div>
                    <div class="font-bold text-white text-[11px]">Party Favorites</div>
                    <div class="text-[9px] text-slate-500">12 4K Streams</div>
                  </div>
                </div>
              </div>
            </div>

          </div>
        </div>

        <!-- 6 STRUCTURED FEATURE CARDS -->
        <div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3.5">
          <!-- Card 1 -->
          <div class="glass-card p-4 sm:p-5 rounded-2xl relative border border-slate-800">
            <div class="flex items-center gap-3 mb-2.5">
              <div class="w-10 h-10 rounded-xl bg-gradient-to-tr from-indigo-600 to-blue-500 flex items-center justify-center text-white text-base shadow-md shadow-indigo-600/30">
                <i class="fa-solid fa-film"></i>
              </div>
              <div>
                <h4 class="font-bold text-white text-sm">Universal 4K & HLS Player</h4>
                <div class="text-[10px] text-indigo-400 font-mono">60 FPS • Hardware Accel</div>
              </div>
            </div>
            <p class="text-xs text-slate-300 leading-relaxed">
              Native HLS (.m3u8), MP4, Dash & MKV playback with Picture-in-Picture, background playback, and smooth swipe gestures.
            </p>
          </div>

          <!-- Card 2 -->
          <div class="glass-card p-4 sm:p-5 rounded-2xl relative border border-slate-800">
            <div class="flex items-center gap-3 mb-2.5">
              <div class="w-10 h-10 rounded-xl bg-gradient-to-tr from-emerald-500 to-teal-500 flex items-center justify-center text-white text-base shadow-md shadow-emerald-500/30">
                <i class="fa-solid fa-lock"></i>
              </div>
              <div>
                <h4 class="font-bold text-white text-sm">Private E2EE Direct Chat</h4>
                <div class="text-[10px] text-emerald-400 font-mono">Zero-Knowledge Encrypted</div>
              </div>
            </div>
            <p class="text-xs text-slate-300 leading-relaxed">
              End-to-end encrypted messaging, high-res voice notes, custom stickers, and self-destructing media with direct QR code connect.
            </p>
          </div>

          <!-- Card 3 -->
          <div class="glass-card p-4 sm:p-5 rounded-2xl relative border border-slate-800">
            <div class="flex items-center gap-3 mb-2.5">
              <div class="w-10 h-10 rounded-xl bg-gradient-to-tr from-purple-600 to-pink-500 flex items-center justify-center text-white text-base shadow-md shadow-purple-600/30">
                <i class="fa-solid fa-users"></i>
              </div>
              <div>
                <h4 class="font-bold text-white text-sm">Synchronized Watch Party</h4>
                <div class="text-[10px] text-purple-400 font-mono">Sub-second Playback Sync</div>
              </div>
            </div>
            <p class="text-xs text-slate-300 leading-relaxed">
              Watch movies and videos in real time with friends. Lockstep sync keeps playback identical across devices with live audio room.
            </p>
          </div>

          <!-- Card 4 -->
          <div class="glass-card p-4 sm:p-5 rounded-2xl relative border border-slate-800">
            <div class="flex items-center gap-3 mb-2.5">
              <div class="w-10 h-10 rounded-xl bg-gradient-to-tr from-amber-500 to-orange-500 flex items-center justify-center text-white text-base shadow-md shadow-amber-500/30">
                <i class="fa-solid fa-vault"></i>
              </div>
              <div>
                <h4 class="font-bold text-white text-sm">Media Vault & Albums</h4>
                <div class="text-[10px] text-amber-400 font-mono">PIN & Biometric Lock</div>
              </div>
            </div>
            <p class="text-xs text-slate-300 leading-relaxed">
              Organize video streams into cloud-synced playlists and secret locked albums protected with master PIN and fingerprint.
            </p>
          </div>

          <!-- Card 5 -->
          <div class="glass-card p-4 sm:p-5 rounded-2xl relative border border-slate-800">
            <div class="flex items-center gap-3 mb-2.5">
              <div class="w-10 h-10 rounded-xl bg-gradient-to-tr from-cyan-500 to-blue-600 flex items-center justify-center text-white text-base shadow-md shadow-cyan-500/30">
                <i class="fa-solid fa-bolt"></i>
              </div>
              <div>
                <h4 class="font-bold text-white text-sm">50+ Site Video Extractor</h4>
                <div class="text-[10px] text-cyan-400 font-mono">Direct Clean MP4/M3U8</div>
              </div>
            </div>
            <p class="text-xs text-slate-300 leading-relaxed">
              Paste video links to extract direct clean streams instantly without annoying ads, popups, or malicious redirects.
            </p>
          </div>

          <!-- Card 6 -->
          <div class="glass-card p-4 sm:p-5 rounded-2xl relative border border-slate-800">
            <div class="flex items-center gap-3 mb-2.5">
              <div class="w-10 h-10 rounded-xl bg-gradient-to-tr from-rose-500 to-pink-600 flex items-center justify-center text-white text-base shadow-md shadow-rose-500/30">
                <i class="fa-solid fa-shield-halved"></i>
              </div>
              <div>
                <h4 class="font-bold text-white text-sm">Anti-Ban Edge Proxy Shield</h4>
                <div class="text-[10px] text-rose-400 font-mono">Cloudflare Serverless CDN</div>
              </div>
            </div>
            <p class="text-xs text-slate-300 leading-relaxed">
              Edge proxy routing bypasses ISP blocks, throttle speed limits, and regional bans safely without requiring third-party VPNs.
            </p>
          </div>
        </div>

      </div>

      <!-- ============================================== -->
      <!-- TAB 2: SECURITY & ZERO-KNOWLEDGE ARCHITECTURE   -->
      <!-- ============================================== -->
      <div id="tabPane-security" class="tab-pane space-y-4">
        
        <!-- SECURITY STATUS MATRIX CARD -->
        <div class="glass-panel p-5 sm:p-6 rounded-3xl border border-emerald-500/30">
          <div class="flex items-center justify-between mb-4">
            <div class="flex items-center gap-2.5">
              <div class="w-8 h-8 rounded-xl bg-emerald-500/20 text-emerald-400 flex items-center justify-center text-base">
                <i class="fa-solid fa-shield-check"></i>
              </div>
              <div>
                <h3 class="text-base font-bold text-white">CNEVOZ Privacy & Security Shield</h3>
                <div class="text-[10px] text-emerald-400 font-mono">Zero-Knowledge End-to-End Protection</div>
              </div>
            </div>
            <span class="px-2.5 py-0.5 rounded-full bg-emerald-500/20 text-emerald-300 text-[10px] font-bold">100% Secure</span>
          </div>

          <!-- 4 SECURITY INDICATORS -->
          <div class="grid grid-cols-2 gap-2.5 mb-4">
            <div class="p-3 rounded-xl bg-slate-900/90 border border-slate-800">
              <div class="text-[10px] text-slate-400 uppercase font-mono">Chat Encryption</div>
              <div class="text-xs font-bold text-emerald-400 flex items-center gap-1.5 mt-0.5">
                <i class="fa-solid fa-circle-check"></i> E2EE Active (AES-256)
              </div>
            </div>
            <div class="p-3 rounded-xl bg-slate-900/90 border border-slate-800">
              <div class="text-[10px] text-slate-400 uppercase font-mono">Server Logs</div>
              <div class="text-xs font-bold text-emerald-400 flex items-center gap-1.5 mt-0.5">
                <i class="fa-solid fa-circle-check"></i> Zero Logs Stored
              </div>
            </div>
            <div class="p-3 rounded-xl bg-slate-900/90 border border-slate-800">
              <div class="text-[10px] text-slate-400 uppercase font-mono">Network Shield</div>
              <div class="text-xs font-bold text-sky-400 flex items-center gap-1.5 mt-0.5">
                <i class="fa-solid fa-lock"></i> Cloudflare TLS 1.3
              </div>
            </div>
            <div class="p-3 rounded-xl bg-slate-900/90 border border-slate-800">
              <div class="text-[10px] text-slate-400 uppercase font-mono">Tracker Guard</div>
              <div class="text-xs font-bold text-rose-400 flex items-center gap-1.5 mt-0.5">
                <i class="fa-solid fa-ban"></i> 0 Ads / No Spyware
              </div>
            </div>
          </div>

          <div class="space-y-2 text-xs text-slate-300 leading-relaxed">
            <p>
              🔒 <strong>Device-Level Encryption:</strong> Private chat messages aur voice notes aapke device par encrypt hote hain. Decryption keys sirf aapke aur aapke dost ke paas hoti hain.
            </p>
            <p>
              🚫 <strong>No Viewing History Tracking:</strong> Jo video stream aap dekhte hain ya extract karte hain, uska koi record external servers par save nahi kiya jata.
            </p>
          </div>
        </div>

      </div>

      <!-- ============================================== -->
      <!-- TAB 3: HOW IT WORKS (SIMPLE STEP GUIDE)         -->
      <!-- ============================================== -->
      <div id="tabPane-howitworks" class="tab-pane space-y-3.5">
        
        <div class="text-center mb-2">
          <h3 class="text-lg font-bold text-white">How CNEVOZ Works</h3>
          <p class="text-xs text-slate-400">Get started on your Android phone in 3 simple steps</p>
        </div>

        <!-- Step 1 -->
        <div class="glass-card p-4 sm:p-5 rounded-2xl relative border border-slate-800 flex items-start gap-3.5">
          <div class="w-10 h-10 rounded-xl bg-indigo-600/30 text-indigo-400 border border-indigo-500/40 font-mono font-black text-lg flex items-center justify-center shrink-0">
            01
          </div>
          <div class="flex-1">
            <h4 class="text-sm font-bold text-white">Download Official APK</h4>
            <p class="text-xs text-slate-300 mt-1 leading-relaxed">
              Official GitHub Release se latest signed ".apk" download karein aur apne Android phone mein install karein (Enable 'Install Unknown Apps').
            </p>
            <button onclick="switchShowcaseTab('download')" class="mt-2 text-xs text-indigo-400 font-bold hover:underline flex items-center gap-1">
              <span>Go to Download</span> <i class="fa-solid fa-arrow-right"></i>
            </button>
          </div>
        </div>

        <!-- Step 2 -->
        <div class="glass-card p-4 sm:p-5 rounded-2xl relative border border-slate-800 flex items-start gap-3.5">
          <div class="w-10 h-10 rounded-xl bg-purple-600/30 text-purple-400 border border-purple-500/40 font-mono font-black text-lg flex items-center justify-center shrink-0">
            02
          </div>
          <div class="flex-1">
            <h4 class="text-sm font-bold text-white">Sign In or Create Account</h4>
            <p class="text-xs text-slate-300 mt-1 leading-relaxed">
              Website par ya app ke andar 10 seconds mein apna account banayein. Same User ID & Password se aapka library aur playlists sync hoga.
            </p>
            <button onclick="switchShowcaseTab('auth')" class="mt-2 text-xs text-purple-400 font-bold hover:underline flex items-center gap-1">
              <span>Create Account Now</span> <i class="fa-solid fa-arrow-right"></i>
            </button>
          </div>
        </div>

        <!-- Step 3 -->
        <div class="glass-card p-4 sm:p-5 rounded-2xl relative border border-slate-800 flex items-start gap-3.5">
          <div class="w-10 h-10 rounded-xl bg-pink-600/30 text-pink-400 border border-pink-500/40 font-mono font-black text-lg flex items-center justify-center shrink-0">
            03
          </div>
          <div class="flex-1">
            <h4 class="text-sm font-bold text-white">Stream, Watch & Connect</h4>
            <p class="text-xs text-slate-300 mt-1 leading-relaxed">
              Kisi bhi video link ko paste karke 4K mein stream karein, dosto ke sath watch party room join karein, aur end-to-end encrypted chat karein!
            </p>
          </div>
        </div>

      </div>

      <!-- ============================================== -->
      <!-- TAB 4: DIRECT DOWNLOAD (GIT LATEST VERSION)     -->
      <!-- ============================================== -->
      <div id="tabPane-download" class="tab-pane space-y-4">
        
        <div class="glass-panel p-6 sm:p-8 rounded-3xl border border-indigo-500/30 text-center">
          <div class="w-14 h-14 mx-auto mb-3 rounded-2xl bg-gradient-to-tr from-indigo-600 via-purple-600 to-pink-500 flex items-center justify-center shadow-lg shadow-indigo-600/30 text-white text-2xl">
            <i class="fa-brands fa-android"></i>
          </div>

          <h3 class="text-xl sm:text-2xl font-extrabold text-white">Download CNEVOZ for Android</h3>
          <p class="text-xs text-slate-300 mt-1 max-w-sm mx-auto">Direct download official latest version APK from GitHub Releases</p>

          <!-- DYNAMIC RELEASE METRICS BADGE -->
          <div class="inline-flex flex-wrap items-center justify-center gap-2 p-2.5 rounded-2xl bg-slate-900/90 border border-slate-800 my-4 text-xs font-mono">
            <span class="text-indigo-400 font-bold flex items-center gap-1">
              <i class="fa-solid fa-tag"></i> <span id="gitReleaseTag">v1.5.4 Latest</span>
            </span>
            <span class="text-slate-600">•</span>
            <span class="text-slate-300 truncate max-w-[150px]">
              <i class="fa-solid fa-file-arrow-down"></i> <span id="gitApkName">CNEVOZ-v1.5.4.apk</span>
            </span>
            <span class="text-slate-600">•</span>
            <span class="text-emerald-400 font-bold">
              <i class="fa-solid fa-hard-drive"></i> <span id="gitApkSize">~48 MB</span>
            </span>
          </div>

          <!-- PRIMARY DOWNLOAD BUTTON -->
          <div class="flex flex-col sm:flex-row items-center justify-center gap-2.5 max-w-md mx-auto mb-3">
            <a id="mainDownloadBtn" href="https://github.com/NeoEveyka/EV-Public/releases/download/v1.5.4/CNEVOZ-v1.5.4.apk" class="w-full sm:w-auto px-7 py-3.5 rounded-xl glow-btn text-white font-extrabold text-xs sm:text-sm flex items-center justify-center gap-2 shadow-xl shadow-indigo-600/40 glow-pulse">
              <i class="fa-solid fa-download text-base"></i>
              <span>Direct Download Latest APK</span>
            </a>
            <a href="https://github.com/NeoEveyka/EV-Public/releases" target="_blank" rel="noopener noreferrer" class="w-full sm:w-auto px-5 py-3.5 rounded-xl glass-card hover:bg-slate-800 text-slate-300 text-xs font-semibold flex items-center justify-center gap-2 border border-slate-700">
              <i class="fa-brands fa-github text-base"></i>
              <span>GitHub Releases</span>
            </a>
          </div>

          <div class="text-[11px] text-slate-400 flex items-center justify-center gap-2">
            <i class="fa-solid fa-circle-check text-emerald-400"></i>
            <span>Verified Clean • SHA-256 Checksum • Free & Open-Source</span>
          </div>
        </div>

      </div>

      <!-- ============================================== -->
      <!-- TAB 5: AUTHENTICATION (LOGIN & REGISTER)        -->
      <!-- ============================================== -->
      <div id="tabPane-auth" class="tab-pane space-y-4">
        
        <div class="glass-panel p-5 sm:p-7 rounded-3xl border border-indigo-500/30 max-w-md mx-auto">
          
          <!-- STATE 1: NOT LOGGED IN -->
          <div id="authLoggedOutCard">
            <div class="text-center mb-5">
              <h3 class="text-lg font-bold text-white tracking-tight">Account Access</h3>
              <p class="text-xs text-slate-400 mt-0.5">Sign in or register your CNEVOZ account</p>
            </div>

            <!-- AUTH TABS -->
            <div class="flex items-center p-1 rounded-2xl bg-slate-900/90 border border-slate-800 mb-5">
              <button onclick="switchAuthTab('login')" id="authTabLogin" class="flex-1 py-2.5 rounded-xl text-xs font-bold text-white bg-indigo-600 transition-all">
                Sign In
              </button>
              <button onclick="switchAuthTab('register')" id="authTabRegister" class="flex-1 py-2.5 rounded-xl text-xs font-semibold text-slate-400 hover:text-white transition-all">
                Create Account
              </button>
            </div>

            <!-- LOGIN FORM -->
            <form id="publicLoginForm" onsubmit="handlePublicLogin(event)" class="space-y-3.5">
              <div>
                <label class="block text-xs font-semibold text-slate-300 uppercase tracking-wider mb-1">Email Address</label>
                <input type="email" id="loginEmailInput" placeholder="name@example.com" required
                  class="w-full bg-slate-900/90 border border-slate-700 rounded-xl px-4 py-2.5 text-white placeholder-slate-500 text-sm focus:outline-none focus:border-indigo-500 focus:ring-1 focus:ring-indigo-500 transition-all">
              </div>

              <div>
                <label class="block text-xs font-semibold text-slate-300 uppercase tracking-wider mb-1">Password</label>
                <div class="relative">
                  <input type="password" id="loginPasswordInput" placeholder="Enter password" required
                    class="w-full bg-slate-900/90 border border-slate-700 rounded-xl px-4 py-2.5 text-white placeholder-slate-500 text-sm focus:outline-none focus:border-indigo-500 focus:ring-1 focus:ring-indigo-500 transition-all">
                  <button type="button" onclick="togglePasswordEye('loginPasswordInput', 'loginEyeIcon')" class="absolute right-3 top-3 text-slate-400 hover:text-white">
                    <i id="loginEyeIcon" class="fa-regular fa-eye"></i>
                  </button>
                </div>
              </div>

              <button type="submit" id="publicLoginBtn" class="w-full py-3 rounded-xl text-white font-bold text-xs sm:text-sm glow-btn flex items-center justify-center gap-2 mt-2">
                <span id="loginBtnText">Sign In to CNEVOZ</span>
                <i id="loginBtnSpinner" class="fa-solid fa-spinner fa-spin hidden"></i>
              </button>
            </form>

            <!-- REGISTER FORM -->
            <form id="publicRegisterForm" onsubmit="handlePublicRegister(event)" class="space-y-3.5 hidden">
              <div>
                <label class="block text-xs font-semibold text-slate-300 uppercase tracking-wider mb-1">Display Name</label>
                <input type="text" id="regNameInput" placeholder="Your name or nickname" required
                  class="w-full bg-slate-900/90 border border-slate-700 rounded-xl px-4 py-2.5 text-white placeholder-slate-500 text-sm focus:outline-none focus:border-indigo-500 focus:ring-1 focus:ring-indigo-500 transition-all">
              </div>

              <div>
                <label class="block text-xs font-semibold text-slate-300 uppercase tracking-wider mb-1">Email Address</label>
                <input type="email" id="regEmailInput" placeholder="name@example.com" required
                  class="w-full bg-slate-900/90 border border-slate-700 rounded-xl px-4 py-2.5 text-white placeholder-slate-500 text-sm focus:outline-none focus:border-indigo-500 focus:ring-1 focus:ring-indigo-500 transition-all">
              </div>

              <div>
                <label class="block text-xs font-semibold text-slate-300 uppercase tracking-wider mb-1">Password</label>
                <div class="relative">
                  <input type="password" id="regPasswordInput" placeholder="Min 6 characters" minlength="6" required
                    class="w-full bg-slate-900/90 border border-slate-700 rounded-xl px-4 py-2.5 text-white placeholder-slate-500 text-sm focus:outline-none focus:border-indigo-500 focus:ring-1 focus:ring-indigo-500 transition-all">
                  <button type="button" onclick="togglePasswordEye('regPasswordInput', 'regEyeIcon')" class="absolute right-3 top-3 text-slate-400 hover:text-white">
                    <i id="regEyeIcon" class="fa-regular fa-eye"></i>
                  </button>
                </div>
              </div>

              <button type="submit" id="publicRegisterBtn" class="w-full py-3 rounded-xl text-white font-bold text-xs sm:text-sm glow-btn flex items-center justify-center gap-2 mt-2">
                <span id="regBtnText">Create Free Account</span>
                <i id="regBtnSpinner" class="fa-solid fa-spinner fa-spin hidden"></i>
              </button>
            </form>

            <div id="authErrorBox" class="hidden mt-3 p-2.5 rounded-xl bg-red-500/20 border border-red-500/40 text-red-300 text-xs text-center font-medium"></div>
          </div>

          <!-- STATE 2: NORMAL USER LOGGED IN -->
          <div id="authNormalUserCard" class="hidden text-center space-y-3.5">
            <div class="w-14 h-14 mx-auto rounded-2xl bg-emerald-500/20 text-emerald-400 border border-emerald-500/30 flex items-center justify-center text-2xl shadow-lg">
              <i class="fa-solid fa-circle-check"></i>
            </div>

            <div>
              <h3 class="text-lg font-black text-white">Login Successful! 🎉</h3>
              <p class="text-xs text-slate-400 mt-0.5">Welcome back, <span id="normalUserName" class="text-indigo-400 font-bold">User</span></p>
              <div id="normalUserEmail" class="text-[11px] font-mono text-slate-500">user@example.com</div>
            </div>

            <div class="p-3.5 rounded-2xl bg-indigo-950/60 border border-indigo-500/40 text-left">
              <div class="flex items-start gap-2.5">
                <i class="fa-solid fa-mobile-screen text-indigo-400 text-base mt-0.5"></i>
                <div>
                  <h4 class="text-xs font-bold text-white mb-0.5">Mobile App Required for Streaming & Chat</h4>
                  <p class="text-[11px] text-slate-300 leading-relaxed">
                    Aapka account successfully login ho gaya hai! Video stream karne, live watch party join karne aur private encrypted chat karne ke liye kripya <strong>CNEVOZ Mobile App download karein</strong> aur <strong>same User ID (Email) & Password</strong> se app ke andar login karein.
                  </p>
                </div>
              </div>
            </div>

            <a id="userCardDownloadBtn" href="https://github.com/NeoEveyka/EV-Public/releases/download/v1.5.4/CNEVOZ-v1.5.4.apk" class="w-full py-3 rounded-xl glow-btn text-white font-bold text-xs flex items-center justify-center gap-2 shadow-lg shadow-indigo-600/30">
              <i class="fa-solid fa-download"></i>
              <span>Download CNEVOZ Mobile App</span>
            </a>

            <button onclick="handleUserLogout()" class="w-full py-2.5 rounded-xl border border-slate-700 hover:bg-slate-800 text-slate-400 hover:text-white text-xs font-semibold flex items-center justify-center gap-2 transition-all">
              <i class="fa-solid fa-arrow-right-from-bracket"></i>
              <span>Sign Out</span>
            </button>
          </div>

          <!-- STATE 3: ADMIN USER LOGGED IN (jupiterbania472@gmail.com) -->
          <div id="authAdminUserCard" class="hidden text-center space-y-3.5">
            <div class="w-14 h-14 mx-auto rounded-2xl bg-gradient-to-tr from-amber-500 to-indigo-600 text-white flex items-center justify-center text-2xl shadow-xl shadow-amber-500/30 animate-pulse">
              <i class="fa-solid fa-crown"></i>
            </div>

            <div>
              <div class="inline-block px-2.5 py-0.5 rounded-full bg-amber-500/20 text-amber-300 border border-amber-500/40 text-[10px] font-bold uppercase tracking-wider mb-1">
                Super Administrator
              </div>
              <h3 class="text-lg font-black text-white">Welcome, Admin! 👑</h3>
              <div id="adminUserEmail" class="text-xs font-mono text-indigo-300 mt-0.5">jupiterbania472@gmail.com</div>
            </div>

            <p class="text-xs text-slate-300 leading-relaxed px-2">
              You are authenticated with full administrative rights to manage the Cloudflare D1 database, registered users, video stream links, albums, coupons, and SQL query console.
            </p>

            <button onclick="showAdminPortal()" class="w-full py-3.5 rounded-xl text-white font-extrabold text-xs sm:text-sm glow-btn flex items-center justify-center gap-2 shadow-xl shadow-indigo-600/40">
              <i class="fa-solid fa-gauge-high text-base"></i>
              <span>Open Admin Management Portal</span>
            </button>

            <button onclick="handleUserLogout()" class="w-full py-2.5 rounded-xl border border-slate-700 hover:bg-slate-800 text-slate-400 hover:text-white text-xs font-semibold flex items-center justify-center gap-2 transition-all">
              <i class="fa-solid fa-arrow-right-from-bracket"></i>
              <span>Sign Out Admin</span>
            </button>
          </div>

        </div>

      </div>

    </main>

    <!-- MOBILE STICKY BOTTOM DOCK (PHONE USER FRIENDLY) -->
    <div class="fixed bottom-0 left-0 right-0 z-40 md:hidden bg-slate-950/95 backdrop-blur-xl border-t border-slate-800/90 px-3 py-2 flex items-center justify-around text-slate-400 text-[10px] font-semibold shadow-2xl">
      <button onclick="switchShowcaseTab('features')" id="dock-features" class="dock-btn flex flex-col items-center gap-1 text-indigo-400 transition-colors">
        <i class="fa-solid fa-bolt text-base"></i>
        <span>Features</span>
      </button>
      <button onclick="switchShowcaseTab('security')" id="dock-security" class="dock-btn flex flex-col items-center gap-1 text-slate-400 hover:text-white transition-colors">
        <i class="fa-solid fa-shield-halved text-base"></i>
        <span>Security</span>
      </button>
      <button onclick="switchShowcaseTab('howitworks')" id="dock-howitworks" class="dock-btn flex flex-col items-center gap-1 text-slate-400 hover:text-white transition-colors">
        <i class="fa-solid fa-gears text-base"></i>
        <span>Guide</span>
      </button>
      <button onclick="switchShowcaseTab('download')" id="dock-download" class="dock-btn flex flex-col items-center gap-1 text-slate-400 hover:text-white transition-colors">
        <i class="fa-solid fa-download text-base"></i>
        <span>Download</span>
      </button>
      <button onclick="switchShowcaseTab('auth')" id="dock-auth" class="dock-btn flex flex-col items-center gap-1 text-slate-400 hover:text-white transition-colors">
        <i id="mobileBottomAuthIcon" class="fa-solid fa-user text-base"></i>
        <span id="mobileBottomAuthText">Account</span>
      </button>
    </div>

    <!-- FOOTER -->
    <footer class="mt-8 px-4 py-6 border-t border-slate-800/80 text-center text-xs text-slate-500">
      <div class="max-w-4xl mx-auto flex flex-col sm:flex-row items-center justify-between gap-3">
        <div class="flex items-center gap-2">
          <div class="w-5 h-5 rounded-lg bg-indigo-600 flex items-center justify-center text-white text-[10px] font-bold">
            <i class="fa-solid fa-play"></i>
          </div>
          <span class="font-bold text-slate-300">CNEVOZ</span>
          <span>• Cloudflare Serverless Edge</span>
        </div>
        <div>
          Official Repository: <a href="https://github.com/NeoEveyka/EV-Public" target="_blank" rel="noopener noreferrer" class="text-indigo-400 hover:underline font-mono">NeoEveyka/EV-Public</a>
        </div>
      </div>
    </footer>
  </div>

  <!-- MAIN ADMIN APP (HIDDEN BY DEFAULT - ONLY VISIBLE AFTER ADMIN LOGIN) -->
  <div id="mainApp" style="display: none !important;" class="flex-1 flex-col md:flex-row min-h-screen">
    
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

        <!-- BACK TO SHOWCASE WEBSITE BUTTON -->
        <div class="p-4 pb-0">
          <button onclick="showPublicShowcase()" class="w-full py-2.5 px-4 rounded-xl border border-indigo-500/30 text-indigo-300 hover:bg-indigo-500/10 text-xs font-semibold flex items-center justify-center gap-2 transition-all shadow-sm">
            <i class="fa-solid fa-arrow-left"></i>
            <span>← Back to Website</span>
          </button>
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
        <div class="flex flex-wrap items-center gap-3">
          <button onclick="showPublicShowcase()" class="px-4 py-2 rounded-xl bg-slate-800 hover:bg-slate-700 text-xs font-semibold text-slate-200 border border-slate-700 flex items-center gap-2 transition-all shadow-sm">
            <i class="fa-solid fa-arrow-left text-indigo-400"></i>
            <span>Showcase Website</span>
          </button>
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
              <label class="block text-slate-300 font-semibold mb-1">Razorpay Key ID (Public)</label>
              <input type="text" id="setting_razorpay_key_id" class="w-full bg-slate-900 border border-slate-800 rounded-xl px-4 py-3 text-white font-mono focus:border-indigo-500 focus:outline-none">
              <p class="text-[11px] text-slate-500 mt-1">Server Razorpay Key Secret must be set via <code>wrangler secret put RAZORPAY_KEY_SECRET</code>.</p>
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
    const ADMIN_AUTHORIZED_EMAILS = [
      "jupiterbania472@gmail.com",
      "jupiterbania009@gmail.com",
      "baniarohan009@gmail.com",
      "heyeveyka@gmail.com"
    ];

    let ADMIN_KEY = localStorage.getItem("tera_admin_key") || "";
    let currentUser = null;
    let rawUsers = [];
    let rawLinks = [];
    let currentVideoUrl = "";

    // Initialize UI on load
    window.addEventListener("DOMContentLoaded", () => {
      // By default on website load: Always guarantee mainApp is hidden and publicShowcase is visible
      showPublicShowcase();

      initAuthState();
      fetchLatestGitHubRelease();

      const isDirectAdminUrl = window.location.pathname.startsWith("/admin");
      const cleanEmail = (currentUser?.email || "").toLowerCase();
      const isAdmin = currentUser && (
        currentUser.isAdmin === true ||
        cleanEmail === "jupiterbania472@gmail.com" ||
        ADMIN_AUTHORIZED_EMAILS.includes(cleanEmail)
      );

      // ONLY show admin portal if URL path is explicitly /admin AND user is already logged in as authorized admin
      if (isDirectAdminUrl) {
        if (isAdmin) {
          showAdminPortal();
        } else {
          showPublicShowcase();
          showToast("Please sign in with your Admin account first.", "error");
          const authSec = document.getElementById("authSection");
          if (authSec) authSec.scrollIntoView({ behavior: "smooth" });
        }
      }
    });

    function initAuthState() {
      try {
        const storedUser = localStorage.getItem("cnevoz_user");
        if (storedUser) {
          currentUser = JSON.parse(storedUser);
        }
      } catch (_) {
        currentUser = null;
      }
      updateAuthUI();
    }

    function updateAuthUI() {
      const navAuthState = document.getElementById("navAuthState");
      const authLoggedOut = document.getElementById("authLoggedOutCard");
      const authNormalUser = document.getElementById("authNormalUserCard");
      const authAdminUser = document.getElementById("authAdminUserCard");
      const mobileAuthText = document.getElementById("mobileBottomAuthText");
      const mobileAuthIcon = document.getElementById("mobileBottomAuthIcon");
      const mobileAuthLink = document.getElementById("mobileBottomAuthLink");

      const isAdmin = currentUser && (
        currentUser.isAdmin === true ||
        ADMIN_AUTHORIZED_EMAILS.includes((currentUser.email || "").toLowerCase()) ||
        (currentUser.email || "").toLowerCase() === "jupiterbania472@gmail.com"
      );

      if (currentUser && currentUser.email) {
        if (authLoggedOut) authLoggedOut.classList.add("hidden");

        if (isAdmin) {
          // ADMIN USER (jupiterbania472@gmail.com)
          if (authNormalUser) authNormalUser.classList.add("hidden");
          if (authAdminUser) authAdminUser.classList.remove("hidden");
          const adminEmailEl = document.getElementById("adminUserEmail");
          if (adminEmailEl) adminEmailEl.innerText = currentUser.email;

          if (navAuthState) {
            navAuthState.innerHTML = [
              '<div class="flex items-center gap-2">',
              '  <button onclick="showAdminPortal()" class="px-3.5 py-1.5 rounded-xl bg-amber-500/20 hover:bg-amber-500/30 border border-amber-500/40 text-amber-300 text-xs font-bold flex items-center gap-1.5 transition-all shadow-md hover:scale-105">',
              '    <i class="fa-solid fa-crown text-amber-400"></i>',
              '    <span>Admin Portal</span>',
              '  </button>',
              '  <button onclick="handleUserLogout()" title="Sign Out" class="p-1.5 rounded-xl bg-slate-800/80 hover:bg-slate-700 text-slate-300 text-xs transition-all">',
              '    <i class="fa-solid fa-arrow-right-from-bracket"></i>',
              '  </button>',
              '</div>'
            ].join("");
          }

          if (mobileAuthText) mobileAuthText.innerText = "Admin";
          if (mobileAuthIcon) mobileAuthIcon.className = "fa-solid fa-crown text-base text-amber-400";
          if (mobileAuthLink) mobileAuthLink.onclick = () => { showAdminPortal(); return false; };
        } else {
          // NORMAL USER
          if (authAdminUser) authAdminUser.classList.add("hidden");
          if (authNormalUser) authNormalUser.classList.remove("hidden");
          const normalNameEl = document.getElementById("normalUserName");
          const normalEmailEl = document.getElementById("normalUserEmail");
          const safeDisplayName = escapeHtml(currentUser.displayName || currentUser.email.split("@")[0]);
          if (normalNameEl) normalNameEl.innerText = safeDisplayName;
          if (normalEmailEl) normalEmailEl.innerText = currentUser.email;

          if (navAuthState) {
            navAuthState.innerHTML = [
              '<div class="flex items-center gap-2">',
              '  <div class="px-3 py-1.5 rounded-xl bg-slate-900 border border-slate-700/80 flex items-center gap-2">',
              '    <div class="w-2 h-2 rounded-full bg-emerald-400 animate-pulse"></div>',
              '    <span class="text-xs text-slate-200 font-semibold truncate max-w-[110px]">' + safeDisplayName + '</span>',
              '  </div>',
              '  <button onclick="handleUserLogout()" title="Sign Out" class="p-1.5 rounded-xl bg-slate-800/80 hover:bg-slate-700 text-slate-300 text-xs transition-all">',
              '    <i class="fa-solid fa-arrow-right-from-bracket"></i>',
              '  </button>',
              '</div>'
            ].join("");
          }

          if (mobileAuthText) mobileAuthText.innerText = "Account";
          if (mobileAuthIcon) mobileAuthIcon.className = "fa-solid fa-user-check text-base text-emerald-400";
          if (mobileAuthLink) mobileAuthLink.onclick = null;
        }
      } else {
        // LOGGED OUT
        if (authLoggedOut) authLoggedOut.classList.remove("hidden");
        if (authNormalUser) authNormalUser.classList.add("hidden");
        if (authAdminUser) authAdminUser.classList.add("hidden");

        if (navAuthState) {
          navAuthState.innerHTML = [
            '<a href="#authSection" class="px-3.5 py-1.5 rounded-xl bg-slate-800/90 hover:bg-slate-700/90 border border-slate-700 text-white text-xs font-semibold flex items-center gap-1.5 transition-all">',
            '  <i class="fa-solid fa-user"></i>',
            '  <span>Sign In</span>',
            '</a>'
          ].join("");
        }

        if (mobileAuthText) mobileAuthText.innerText = "Account";
        if (mobileAuthIcon) mobileAuthIcon.className = "fa-solid fa-user text-base";
        if (mobileAuthLink) mobileAuthLink.onclick = null;
      }
    }

    function switchAuthTab(tab) {
      const tabLogin = document.getElementById("authTabLogin");
      const tabReg = document.getElementById("authTabRegister");
      const formLogin = document.getElementById("publicLoginForm");
      const formReg = document.getElementById("publicRegisterForm");
      const errBox = document.getElementById("authErrorBox");
      if (errBox) errBox.classList.add("hidden");

      if (tab === "login") {
        tabLogin.className = "flex-1 py-2.5 rounded-xl text-xs font-bold text-white bg-indigo-600 transition-all";
        tabReg.className = "flex-1 py-2.5 rounded-xl text-xs font-semibold text-slate-400 hover:text-white transition-all";
        formLogin.classList.remove("hidden");
        formReg.classList.add("hidden");
      } else {
        tabReg.className = "flex-1 py-2.5 rounded-xl text-xs font-bold text-white bg-indigo-600 transition-all";
        tabLogin.className = "flex-1 py-2.5 rounded-xl text-xs font-semibold text-slate-400 hover:text-white transition-all";
        formReg.classList.remove("hidden");
        formLogin.classList.add("hidden");
      }
    }

    function togglePasswordEye(inputId, iconId) {
      const input = document.getElementById(inputId);
      const icon = document.getElementById(iconId);
      if (!input || !icon) return;
      if (input.type === "password") {
        input.type = "text";
        icon.className = "fa-regular fa-eye-slash";
      } else {
        input.type = "password";
        icon.className = "fa-regular fa-eye";
      }
    }

    async function handlePublicLogin(e) {
      e.preventDefault();
      const email = document.getElementById("loginEmailInput").value.trim();
      const password = document.getElementById("loginPasswordInput").value;
      const errBox = document.getElementById("authErrorBox");
      const btnText = document.getElementById("loginBtnText");
      const spinner = document.getElementById("loginBtnSpinner");

      errBox.classList.add("hidden");
      btnText.innerText = "Signing In...";
      spinner.classList.remove("hidden");

      try {
        const res = await fetch(\`\${API_BASE}/api/auth/login\`, {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ email, password }),
        });
        const data = await res.json();

        if (data.success && data.user) {
          const cleanEmail = email.toLowerCase();
          const isAdmin = data.isAdmin ||
            cleanEmail === "jupiterbania472@gmail.com" ||
            ADMIN_AUTHORIZED_EMAILS.includes(cleanEmail);

          currentUser = {
            ...data.user,
            isAdmin,
          };

          localStorage.setItem("cnevoz_user", JSON.stringify(currentUser));
          if (data.token) {
            localStorage.setItem("cnevoz_token", data.token);
            if (isAdmin) {
              ADMIN_KEY = data.token;
              localStorage.setItem("tera_admin_key", data.token);
            }
          }

          updateAuthUI();

          if (isAdmin) {
            showToast("👑 Welcome, Super Administrator!");
          } else {
            showToast("🎉 Welcome to CNEVOZ! Login Successful.");
          }
        } else {
          errBox.innerText = data.error || "Invalid email or password.";
          errBox.classList.remove("hidden");
        }
      } catch (err) {
        errBox.innerText = "Login failed: " + err.message;
        errBox.classList.remove("hidden");
      } finally {
        btnText.innerText = "Sign In to CNEVOZ";
        spinner.classList.add("hidden");
      }
    }

    async function handlePublicRegister(e) {
      e.preventDefault();
      const displayName = document.getElementById("regNameInput").value.trim();
      const email = document.getElementById("regEmailInput").value.trim();
      const password = document.getElementById("regPasswordInput").value;
      const errBox = document.getElementById("authErrorBox");
      const btnText = document.getElementById("regBtnText");
      const spinner = document.getElementById("regBtnSpinner");

      errBox.classList.add("hidden");
      btnText.innerText = "Creating Account...";
      spinner.classList.remove("hidden");

      try {
        const res = await fetch(\`\${API_BASE}/api/auth/register\`, {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ displayName, email, password }),
        });
        const data = await res.json();

        if (data.success && data.user) {
          const cleanEmail = email.toLowerCase();
          const isAdmin = data.isAdmin ||
            cleanEmail === "jupiterbania472@gmail.com" ||
            ADMIN_AUTHORIZED_EMAILS.includes(cleanEmail);

          currentUser = {
            ...data.user,
            isAdmin,
          };

          localStorage.setItem("cnevoz_user", JSON.stringify(currentUser));
          if (data.token) {
            localStorage.setItem("cnevoz_token", data.token);
            if (isAdmin) {
              ADMIN_KEY = data.token;
              localStorage.setItem("tera_admin_key", data.token);
            }
          }

          updateAuthUI();

          if (isAdmin) {
            showToast("👑 Admin account registered & verified!");
          } else {
            showToast("🎉 Account created successfully!");
          }
        } else {
          errBox.innerText = data.error || "Registration failed.";
          errBox.classList.remove("hidden");
        }
      } catch (err) {
        errBox.innerText = "Registration failed: " + err.message;
        errBox.classList.remove("hidden");
      } finally {
        btnText.innerText = "Create Free Account";
        spinner.classList.add("hidden");
      }
    }

    function handleUserLogout() {
      localStorage.removeItem("cnevoz_user");
      localStorage.removeItem("cnevoz_token");
      localStorage.removeItem("tera_admin_key");
      currentUser = null;
      ADMIN_KEY = "";
      updateAuthUI();
      showPublicShowcase();
      showToast("Signed out successfully.");
    }

    function handleLogout() {
      handleUserLogout();
    }

    function showAdminPortal() {
      const cleanEmail = (currentUser?.email || "").toLowerCase();
      const isAdmin = currentUser && (
        currentUser.isAdmin === true ||
        cleanEmail === "jupiterbania472@gmail.com" ||
        ADMIN_AUTHORIZED_EMAILS.includes(cleanEmail)
      );

      if (!isAdmin) {
        showToast("Access Restricted: Please log in as Admin (jupiterbania472@gmail.com) first.", "error");
        showPublicShowcase();
        const authSec = document.getElementById("authSection");
        if (authSec) authSec.scrollIntoView({ behavior: "smooth" });
        return;
      }

      const mainApp = document.getElementById("mainApp");
      const pubShowcase = document.getElementById("publicShowcase");
      if (pubShowcase) {
        pubShowcase.style.setProperty("display", "none", "important");
        pubShowcase.classList.add("hidden");
      }
      if (mainApp) {
        mainApp.classList.add("admin-active");
        mainApp.style.setProperty("display", "flex", "important");
        mainApp.classList.remove("hidden");
      }
      window.scrollTo({ top: 0, behavior: "smooth" });
      refreshAllData();
    }

    function showPublicShowcase() {
      const mainApp = document.getElementById("mainApp");
      const pubShowcase = document.getElementById("publicShowcase");
      if (mainApp) {
        mainApp.classList.remove("admin-active");
        mainApp.style.setProperty("display", "none", "important");
        mainApp.classList.add("hidden");
      }
      if (pubShowcase) {
        pubShowcase.style.setProperty("display", "flex", "important");
        pubShowcase.classList.remove("hidden");
      }
      window.scrollTo({ top: 0, behavior: "smooth" });
    }

    async function fetchLatestGitHubRelease() {
      try {
        const res = await fetch("https://api.github.com/repos/NeoEveyka/EV-Public/releases/latest", {
          headers: { "Accept": "application/vnd.github.v3+json" }
        });
        if (!res.ok) return;
        const data = await res.json();
        if (!data || !data.assets || !data.assets.length) return;

        const apkAsset = data.assets.find(a => a.name.endsWith(".apk") && !a.name.includes("v7a") && !a.name.includes("x86")) || data.assets.find(a => a.name.endsWith(".apk"));
        if (!apkAsset) return;

        const downloadUrl = apkAsset.browser_download_url;
        const tag = data.tag_name || "v1.5.4";
        const sizeMb = (apkAsset.size / (1024 * 1024)).toFixed(1) + " MB";

        ["navDownloadBtn", "heroDownloadBtn", "mainDownloadBtn", "userCardDownloadBtn"].forEach(id => {
          const el = document.getElementById(id);
          if (el) el.href = downloadUrl;
        });

        const tagEl = document.getElementById("gitReleaseTag");
        if (tagEl) tagEl.innerText = \`\${tag} Latest\`;

        const nameEl = document.getElementById("gitApkName");
        if (nameEl) nameEl.innerText = apkAsset.name;

        const sizeEl = document.getElementById("gitApkSize");
        if (sizeEl) sizeEl.innerText = sizeMb;
      } catch (err) {
        console.warn("Could not fetch release from GitHub API:", err);
      }
    }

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

    // ============================================================
    // PUBLIC SHOWCASE TAB SWITCHING (switchShowcaseTab)
    // ============================================================
    function switchShowcaseTab(tabName) {
      // Hide all tab panes
      document.querySelectorAll(".tab-pane").forEach(el => {
        el.classList.remove("active");
      });

      // Deactivate all seg-tab-btn buttons
      document.querySelectorAll(".seg-tab-btn").forEach(el => {
        el.className = el.className
          .replace("bg-gradient-to-r", "")
          .replace("from-indigo-600", "")
          .replace("to-purple-600", "")
          .replace("shadow-md", "")
          .replace("shadow-indigo-600\\/30", "")
          .replace("text-white", "text-slate-400")
          .trim();
        el.classList.remove("active-tab");
        el.classList.add("text-slate-400");
        el.classList.remove("text-white");
      });

      // Deactivate dock buttons
      document.querySelectorAll(".dock-btn").forEach(el => {
        el.classList.remove("active-dock", "text-indigo-400", "text-amber-400");
        el.classList.add("text-slate-400");
      });

      // Show target pane
      const pane = document.getElementById("tabPane-" + tabName);
      if (pane) {
        pane.classList.add("active");
        // Smooth scroll into view only on mobile
        if (window.innerWidth < 768) {
          pane.scrollIntoView({ behavior: "smooth", block: "start" });
        }
      }

      // Activate segment button
      const segBtn = document.getElementById("seg-" + tabName);
      if (segBtn) {
        segBtn.classList.remove("text-slate-400");
        segBtn.classList.add(
          "text-white", "bg-gradient-to-r", "from-indigo-600",
          "to-purple-600", "shadow-md", "shadow-indigo-600\\/30", "active-tab"
        );
      }

      // Activate dock button
      const dockBtn = document.getElementById("dock-" + tabName);
      if (dockBtn) {
        dockBtn.classList.remove("text-slate-400");
        dockBtn.classList.add("text-indigo-400", "active-dock");
      }
    }

    // ============================================================
    // APP DEMO SWITCHER (switchAppDemo)
    // ============================================================
    function switchAppDemo(demoName) {
      // Hide all demo views
      document.querySelectorAll(".demo-view").forEach(el => {
        el.classList.remove("active");
        el.classList.add("hidden");
      });

      // Deactivate all demo pills
      document.querySelectorAll(".demo-pill").forEach(el => {
        el.className = "demo-pill py-2 px-3 rounded-xl bg-slate-900 border border-slate-700 text-slate-400 hover:text-white text-xs font-bold flex items-center justify-center gap-1.5 transition-all";
      });

      // Show selected demo
      const demoEl = document.getElementById("demoView-" + demoName);
      if (demoEl) {
        demoEl.classList.remove("hidden");
        demoEl.classList.add("active");
      }

      // Activate selected pill
      const pillBtn = document.getElementById("demoBtn-" + demoName);
      if (pillBtn) {
        pillBtn.className = "demo-pill py-2 px-3 rounded-xl bg-indigo-600 text-white text-xs font-bold flex items-center justify-center gap-1.5 shadow-sm transition-all";
      }
    }

    // Switch Tabs (Admin panel internal)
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
    try {
      return await handleWorkerRequest(request, env, ctx);
    } catch (err) {
      if (err?.isConfigError) {
        return errorResponse(err.message, 500);
      }
      console.error("Unhandled worker error:", err);
      return errorResponse("Internal server error.", 500);
    }
  },
};

async function handleWorkerRequest(request, env, ctx) {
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
      const clientIp = getClientIP(request);
      if (!checkRateLimit(`admin_auth_${clientIp}`, 5, 60000)) {
        return errorResponse("Too many admin login attempts. Please wait a minute.", 429);
      }
      const body = await parseRequestBody(request);
      const pin = (body.pin || "").trim();
      const masterPin = getMasterAdminPin(env);
      const jwtSecret = getJwtSecret(env);

      if (pin && timingSafeEqualStr(pin, masterPin)) {
        const token = await createJWT({ isAdmin: true, email: "admin@cnevoz.app" }, jwtSecret);
        return jsonResponse({ success: true, token, message: "Admin authenticated successfully." });
      }
      return errorResponse("Invalid Admin PIN or credentials.", 401);
    }

    // Enforce signed admin JWT on all other /api/admin/* routes
    if (url.pathname.startsWith("/api/admin/")) {
      const isAuth = await isAdminAuthorized(request, env);
      if (!isAuth) {
        return errorResponse("Unauthorized: Valid admin JWT required.", 401);
      }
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

    // ── ADMIN WALLET & WITHDRAWAL MANAGEMENT APIS ───────────────────────────

    // GET /api/admin/wallet/overview
    if (url.pathname === "/api/admin/wallet/overview" && method === "GET") {
      try {
        let withdrawals = [];
        let transactions = [];
        let wallets = [];
        if (env?.DB) {
          const wRes = await env.DB.prepare("SELECT * FROM withdrawals ORDER BY created_at DESC LIMIT 200").all();
          const tRes = await env.DB.prepare("SELECT * FROM wallet_transactions ORDER BY created_at DESC LIMIT 100").all();
          const walRes = await env.DB.prepare("SELECT * FROM wallets ORDER BY updated_at DESC LIMIT 200").all();
          withdrawals = wRes.results || [];
          transactions = tRes.results || [];
          wallets = walRes.results || [];
        } else {
          withdrawals = Array.from(memoryDB.withdrawals.values());
          transactions = Array.from(memoryDB.walletTransactions.values());
          wallets = Array.from(memoryDB.wallets.values());
        }
        return jsonResponse({ success: true, withdrawals, transactions, wallets });
      } catch (e) {
        return errorResponse("Fetch admin wallet overview failed: " + e.message, 500);
      }
    }

    // POST /api/admin/wallet/approve-withdrawal
    if (url.pathname === "/api/admin/wallet/approve-withdrawal" && method === "POST") {
      try {
        const body = await parseRequestBody(request);
        const { withdrawalId, status, transactionHash } = body;
        if (!withdrawalId) return errorResponse("withdrawalId is required.");
        const nextStatus = status === "completed" ? "completed" : "approved";
        const nowIso = new Date().toISOString();

        if (env?.DB) {
          const row = await env.DB.prepare("SELECT * FROM withdrawals WHERE id = ?").bind(withdrawalId).first();
          if (!row) return errorResponse("Withdrawal request not found.", 404);
          await env.DB.prepare(
            "UPDATE withdrawals SET status = ?, transaction_hash = COALESCE(?, transaction_hash), processed_at = ? WHERE id = ?"
          ).bind(nextStatus, transactionHash || null, nowIso, withdrawalId).run();
          await env.DB.prepare(
            "UPDATE wallet_transactions SET status = 'success' WHERE id = ?"
          ).bind(`tx_${withdrawalId}`).run();
        } else {
          const row = memoryDB.withdrawals.get(withdrawalId);
          if (!row) return errorResponse("Withdrawal request not found.", 404);
          row.status = nextStatus;
          if (transactionHash) row.transaction_hash = transactionHash;
          row.processed_at = nowIso;
        }
        return jsonResponse({ success: true, status: nextStatus });
      } catch (e) {
        return errorResponse("Approve withdrawal failed: " + e.message, 500);
      }
    }

    // POST /api/admin/wallet/reject-withdrawal
    if (url.pathname === "/api/admin/wallet/reject-withdrawal" && method === "POST") {
      try {
        const body = await parseRequestBody(request);
        const { withdrawalId, reason } = body;
        if (!withdrawalId) return errorResponse("withdrawalId is required.");
        const nowIso = new Date().toISOString();
        const rejectReason = String(reason || "Rejected by admin").trim();

        if (env?.DB) {
          const row = await env.DB.prepare("SELECT * FROM withdrawals WHERE id = ?").bind(withdrawalId).first();
          if (!row) return errorResponse("Withdrawal request not found.", 404);
          if (row.status !== "pending") {
            return errorResponse(`Withdrawal already ${row.status}.`, 400);
          }

          const upd = await env.DB.prepare(
            "UPDATE withdrawals SET status = 'rejected', rejection_reason = ?, processed_at = ? WHERE id = ? AND status = 'pending'"
          ).bind(rejectReason, nowIso, withdrawalId).run();

          if ((upd.meta?.changes || 0) > 0) {
            const refundAmt = Number(row.amount || 0);
            await env.DB.prepare(
              "INSERT INTO wallets (user_id, balance, total_earnings, total_withdrawn, coins, updated_at) VALUES (?, ?, 0.0, 0.0, 0, ?) ON CONFLICT(user_id) DO UPDATE SET balance = balance + ?, total_withdrawn = MAX(0.0, total_withdrawn - ?), updated_at = ?"
            ).bind(row.user_id, refundAmt, nowIso, refundAmt, refundAmt, nowIso).run();

            await env.DB.prepare(
              "UPDATE wallet_transactions SET status = 'rejected' WHERE id = ?"
            ).bind(`tx_${withdrawalId}`).run();

            await env.DB.prepare(
              "INSERT INTO wallet_transactions (id, user_id, amount, type, title, description, status, created_at) VALUES (?, ?, ?, 'refund', 'Withdrawal Refund', ?, 'success', ?)"
            ).bind(`ref_${Date.now()}_${withdrawalId}`, row.user_id, refundAmt, `Refunded ₹${refundAmt.toFixed(2)}: ${rejectReason}`, nowIso).run();
          }
        }
        return jsonResponse({ success: true, status: "rejected" });
      } catch (e) {
        return errorResponse("Reject withdrawal failed: " + e.message, 500);
      }
    }

    // POST /api/admin/wallet/credit
    if (url.pathname === "/api/admin/wallet/credit" && method === "POST") {
      try {
        const body = await parseRequestBody(request);
        const targetInput = String(body.target || body.userId || "").trim();
        const amount = Number(body.amount);
        const reason = String(body.reason || "Credited by Admin").trim();
        if (!targetInput || !Number.isFinite(amount) || amount <= 0) {
          return errorResponse("Valid target and positive amount are required.", 400);
        }
        const nowIso = new Date().toISOString();
        let targetUserId = targetInput;

        if (env?.DB) {
          if (targetInput.includes("@")) {
            const u = await env.DB.prepare("SELECT id FROM users WHERE email = ?").bind(targetInput.toLowerCase()).first();
            if (!u) return errorResponse(`No user found with email ${targetInput}`, 404);
            targetUserId = u.id;
          }
          await env.DB.prepare(
            "INSERT INTO wallets (user_id, balance, total_earnings, total_withdrawn, coins, updated_at) VALUES (?, ?, 0.0, 0.0, 0, ?) ON CONFLICT(user_id) DO UPDATE SET balance = balance + ?, updated_at = ?"
          ).bind(targetUserId, amount, nowIso, amount, nowIso).run();

          const txId = `adm_${Date.now()}`;
          await env.DB.prepare(
            "INSERT INTO wallet_transactions (id, user_id, amount, type, title, description, status, created_at) VALUES (?, ?, ?, 'admin_credit', 'Admin Balance Credit', ?, 'success', ?)"
          ).bind(txId, targetUserId, amount, reason, nowIso).run();

          const w = await env.DB.prepare("SELECT balance FROM wallets WHERE user_id = ?").bind(targetUserId).first();
          return jsonResponse({
            success: true,
            userId: targetUserId,
            balance: w?.balance ?? amount,
            message: `Successfully credited ₹${amount.toFixed(2)} to ${targetInput}`,
          });
        }
        return jsonResponse({ success: true, userId: targetUserId, balance: amount });
      } catch (e) {
        return errorResponse("Admin wallet credit failed: " + e.message, 500);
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
        const isAdmin = await isAdminAuthorized(request, env);
        if (!authUser && !isAdmin) {
          return errorResponse("Unauthorized: Valid JWT required for uploads.", 401);
        }

        if (!env?.R2_BUCKET) {
          return errorResponse("R2_BUCKET is not bound to this Cloudflare Worker.", 500);
        }

        const rawFileName = url.searchParams.get("filename") || `upload_${Date.now()}.webp`;
        const rawFolder = url.searchParams.get("folder") || "chat_media";
        const sanitizedFolder = rawFolder.replace(/[^a-zA-Z0-9_\/-]/g, "").replace(/^\/+|\/+$/g, "");
        const sanitizedFileName = rawFileName.replace(/[^a-zA-Z0-9._-]/g, "_");

        const rawContentType = (request.headers.get("Content-Type") || "").split(";")[0].trim().toLowerCase();
        const ALLOWED_UPLOAD_MIMES = new Set([
          "image/webp",
          "image/png",
          "image/jpeg",
          "image/jpg",
          "image/gif",
          "video/mp4",
          "video/webm",
          "video/quicktime",
          "video/x-matroska",
          "audio/mp4",
          "audio/mpeg",
          "audio/aac",
          "audio/ogg",
          "audio/wav",
          "audio/webm",
        ]);
        const blockedExts = [".html", ".htm", ".svg", ".js", ".mjs", ".xhtml", ".xml"];
        const lowerFile = sanitizedFileName.toLowerCase();
        if (blockedExts.some((ext) => lowerFile.endsWith(ext))) {
          return errorResponse("Unsupported or unsafe file extension.", 415);
        }
        if (!ALLOWED_UPLOAD_MIMES.has(rawContentType)) {
          return errorResponse("Unsupported Content-Type. Only safe image, video, and audio MIME types are allowed.", 415);
        }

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
          httpMetadata: { contentType: rawContentType },
          customMetadata: {
            uploaderId: authUser ? authUser.uid : "admin",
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
        const isImage = lowerKey.endsWith(".webp") || lowerKey.endsWith(".png") || lowerKey.endsWith(".jpg") || lowerKey.endsWith(".jpeg") || lowerKey.endsWith(".gif");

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
        headers.set("X-Content-Type-Options", "nosniff");
        headers.set("Content-Security-Policy", "default-src 'none'; sandbox");

        // Guarantee accurate content type for images and media
        if (!headers.get("Content-Type") || headers.get("Content-Type") === "application/octet-stream") {
          if (lowerKey.endsWith(".webp")) headers.set("Content-Type", "image/webp");
          else if (lowerKey.endsWith(".png")) headers.set("Content-Type", "image/png");
          else if (lowerKey.endsWith(".jpg") || lowerKey.endsWith(".jpeg")) headers.set("Content-Type", "image/jpeg");
          else if (lowerKey.endsWith(".gif")) headers.set("Content-Type", "image/gif");
          else if (lowerKey.endsWith(".mp4")) headers.set("Content-Type", "video/mp4");
        }

        const servedType = (headers.get("Content-Type") || "").split(";")[0].trim().toLowerCase();
        const SAFE_INLINE_MEDIA = new Set([
          "image/webp",
          "image/png",
          "image/jpeg",
          "image/jpg",
          "image/gif",
          "video/mp4",
          "video/webm",
          "video/quicktime",
          "video/x-matroska",
          "audio/mp4",
          "audio/mpeg",
          "audio/aac",
          "audio/ogg",
          "audio/wav",
          "audio/webm",
        ]);
        if (!SAFE_INLINE_MEDIA.has(servedType)) {
          headers.set("Content-Type", "application/octet-stream");
          headers.set("Content-Disposition", "attachment");
        }

        let status = 200;
        if (rangeHeader && object.range && typeof object.size === "number" && object.size > 0) {
          const start = object.range.offset ?? 0;
          const length = object.range.length ?? (object.size - start);
          const isFull = start === 0 && length === object.size;
          if (!isFull && length > 0) {
            const end = start + length - 1;
            status = 206;
            headers.set("Content-Range", `bytes ${start}-${end}/${object.size}`);
            headers.set("Content-Length", String(length));
          } else {
            headers.set("Content-Length", String(object.size));
          }
        } else if (typeof object.size === "number") {
          headers.set("Content-Length", String(object.size));
        }

        if (method === "HEAD") {
          return new Response(null, { headers, status });
        }

        return new Response(object.body, { headers, status });
      } catch (e) {
        return errorResponse("Failed to fetch media: " + e.message, 500);
      }
    }

    // POST /api/admin/query (Read-Only SQL Runner - disabled unless ENABLE_SQL_CONSOLE === "true")
    if (url.pathname === "/api/admin/query" && method === "POST") {
      try {
        if (env?.ENABLE_SQL_CONSOLE !== "true") {
          return errorResponse("SQL console is disabled. Set ENABLE_SQL_CONSOLE=true to enable read-only queries.", 403);
        }

        const isAuth = await isAdminAuthorized(request, env);
        if (!isAuth) return errorResponse("Unauthorized admin JWT required.", 401);

        const body = await parseRequestBody(request);
        const sql = (body.sql || "").trim().replace(/;+\s*$/, "");
        if (!sql) return errorResponse("SQL statement is required.");

        if (!/^SELECT\s+/i.test(sql) || sql.includes(";")) {
          return errorResponse("Only single read-only SELECT statements are permitted.", 403);
        }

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

        const isAdmin = false;

        const jwtSecret = getJwtSecret(env);
        const token = await createJWT({ uid: userId, email: cleanEmail, name, isAdmin }, jwtSecret);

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
          isAdmin,
          user: {
            uid: userId,
            email: cleanEmail,
            displayName: name,
            photoUrl: "",
            createdAt: new Date(now).toISOString(),
            isAdmin,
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

        const authorizedEmails = (
          env?.ADMIN_AUTHORIZED_EMAILS
            ? env.ADMIN_AUTHORIZED_EMAILS.split(",")
            : ADMIN_AUTHORIZED_EMAILS
        ).map((e) => e.trim().toLowerCase());
        const isAuthorizedAdmin = authorizedEmails.includes(cleanEmail);
        const envMasterPin = env?.ADMIN_MASTER_PIN ? String(env.ADMIN_MASTER_PIN).trim() : "";

        if (isAuthorizedAdmin && envMasterPin && timingSafeEqualStr(password, envMasterPin)) {
          if (!user) {
            const userId = "admin_" + cleanEmail.replace(/[^a-zA-Z0-9]/g, "_");
            const passHash = await hashPassword(password);
            const now = Date.now();
            if (env?.DB) {
              await env.DB.prepare(
                "INSERT INTO users (id, email, password_hash, display_name, photo_url, is_verified, created_at, updated_at) VALUES (?, ?, ?, ?, ?, 1, ?, ?)"
              ).bind(userId, cleanEmail, passHash, "Super Admin", "", now, now).run();
            } else {
              memoryDB.users.set(cleanEmail, {
                id: userId,
                email: cleanEmail,
                password_hash: passHash,
                display_name: "Super Admin",
                photo_url: "",
                is_verified: 1,
                created_at: now,
                updated_at: now,
              });
            }
            user = { id: userId, email: cleanEmail, password_hash: passHash, display_name: "Super Admin", photo_url: "", created_at: now };
          }
        } else {
          if (!user) {
            return errorResponse("Invalid email or password.", 401);
          }

          const isPasswordValid = await verifyPassword(password, user.password_hash);
          if (!isPasswordValid) {
            return errorResponse("Invalid email or password.", 401);
          }

          // Transparently upgrade legacy static-salt password hashes to per-user random salt
          if (user.password_hash && !String(user.password_hash).includes(":")) {
            try {
              const upgradedHash = await hashPassword(password);
              const now = Date.now();
              if (env?.DB) {
                await env.DB.prepare("UPDATE users SET password_hash = ?, updated_at = ? WHERE id = ?")
                  .bind(upgradedHash, now, user.id)
                  .run();
              } else {
                user.password_hash = upgradedHash;
                user.updated_at = now;
              }
            } catch (_) {}
          }
        }

        const jwtSecret = getJwtSecret(env);
        const isAdmin = isAuthorizedAdmin;
        const token = await createJWT({ uid: user.id, email: user.email, name: user.display_name, isAdmin }, jwtSecret);
        return jsonResponse({
          success: true,
          token,
          isAdmin,
          user: {
            uid: user.id,
            email: user.email,
            displayName: user.display_name,
            photoUrl: user.photo_url || "",
            createdAt: new Date(user.created_at || Date.now()).toISOString(),
            isAdmin,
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

        const otpCode = generateSecureOtp(); // Cryptographically random 6 digits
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

        const authUser = await getAuthUser(request, env);
        const isAdmin = await isAdminAuthorized(request, env);
        if (!isAdmin && (!authUser || authUser.uid !== userId)) {
          return errorResponse("Unauthorized", authUser ? 403 : 401);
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
        let rawMap = {};
        if (env?.DB) {
          const res = await env.DB.prepare("SELECT * FROM app_settings").all();
          for (const row of res.results || []) {
            rawMap[row.key] = row.value;
          }
        } else {
          rawMap = Object.fromEntries(memoryDB.settings);
        }

        // Strip sensitive credentials, private keys, and per-user backup entries
        const settingsMap = {};
        for (const [k, v] of Object.entries(rawMap)) {
          const lk = k.toLowerCase();
          if (
            lk === "razorpay_key_secret" ||
            lk === "firebase_service_account" ||
            lk.startsWith("fcm_") ||
            lk.startsWith("user_connections_") ||
            lk.includes("secret") ||
            lk.includes("password") ||
            lk.includes("private_key") ||
            lk.includes("smtp_") ||
            lk.includes("resend_")
          ) {
            continue;
          }
          if (lk === "razorpay_config") {
            try {
              const cfg = JSON.parse(v);
              if (cfg && typeof cfg === "object") {
                const { keySecret, key_secret, ...safeCfg } = cfg;
                settingsMap[k] = JSON.stringify(safeCfg);
                continue;
              }
            } catch (_) {}
          }
          settingsMap[k] = v;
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
        if (!isAdmin && (!authUser || authUser.uid !== userId)) {
          return errorResponse("Unauthorized", authUser ? 403 : 401);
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
        if (!isAdmin && (!authUser || authUser.uid !== userId)) {
          return errorResponse("Unauthorized", authUser ? 403 : 401);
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
        if (!isAdmin && (!authUser || authUser.uid !== senderId)) {
          return errorResponse("Unauthorized", authUser ? 403 : 401);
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

        const authUser = await getAuthUser(request, env);
        const isAdmin = await isAdminAuthorized(request, env);
        if (!isAdmin && !authUser) {
          return errorResponse("Unauthorized", 401);
        }

        const parseParticipants = (cid) => {
          let u1 = "", u2 = "";
          const match = cid.match(/^((?:usr|guest)_[a-zA-Z0-9]+)_((?:usr|guest)_[a-zA-Z0-9]+)$/);
          if (match) {
            u1 = match[1];
            u2 = match[2];
          } else if (cid.includes("_")) {
            const parts = cid.split("_");
            if (parts.length === 2) {
              u1 = parts[0];
              u2 = parts[1];
            } else if (parts.length === 4) {
              u1 = `${parts[0]}_${parts[1]}`;
              u2 = `${parts[2]}_${parts[3]}`;
            }
          }
          return [u1, u2];
        };

        let p1 = "", p2 = "";
        if (rawChatId) {
          [p1, p2] = parseParticipants(rawChatId);
        }

        if (!isAdmin) {
          if (userId && authUser.uid !== userId) {
            return errorResponse("Forbidden: Cannot read another user's messages.", 403);
          }
          if (rawChatId && (!p1 || !p2 || (authUser.uid !== p1 && authUser.uid !== p2))) {
            return errorResponse("Forbidden: You are not a participant of this chat.", 403);
          }
        }

        if (env?.DB) {
          const now = Date.now();
          // WhatsApp Auto-Delete: Trigger background purge of read, delivered, and expired messages
          try {
            await sweepDeliveredChatMessages(env.DB);
          } catch (_) {}

          let rows = [];
          if (rawChatId) {
            const canon = (p1 && p2 && p1 !== p2) ? (p1 < p2 ? `${p1}_${p2}` : `${p2}_${p1}`) : rawChatId;

            const res = await env.DB.prepare(
              `SELECT * FROM direct_messages WHERE (chat_id = ? OR chat_id = ? OR (sender_id = ? AND recipient_id = ?) OR (sender_id = ? AND recipient_id = ?)) AND (expires_at IS NULL OR expires_at > ?) ORDER BY timestamp ASC LIMIT ?`
            ).bind(rawChatId, canon, p1 || "", p2 || "", p2 || "", p1 || "", now, limit).all();
            rows = res.results || [];
            if (!isAdmin) {
              rows = rows.filter((r) => r.sender_id === authUser.uid || r.recipient_id === authUser.uid);
            }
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
        if (!isAdmin && (!authUser || authUser.uid !== userId)) {
          return errorResponse("Unauthorized", authUser ? 403 : 401);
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
        const authUser = await getAuthUser(request, env);
        const isAdmin = await isAdminAuthorized(request, env);
        if (!isAdmin && !authUser) {
          return errorResponse("Unauthorized", 401);
        }

        const body = await parseRequestBody(request);
        const { messageIds } = body;
        if (Array.isArray(messageIds) && env?.DB) {
          for (const id of messageIds) {
            if (isAdmin) {
              await env.DB.prepare(
                "UPDATE direct_messages SET is_delivered = 1, status = 'delivered', text = '', media_url = NULL, reply_to_text = NULL, extra_data = NULL WHERE id = ?"
              ).bind(id).run();
            } else {
              await env.DB.prepare(
                "UPDATE direct_messages SET is_delivered = 1, status = 'delivered', text = '', media_url = NULL, reply_to_text = NULL, extra_data = NULL WHERE id = ? AND recipient_id = ?"
              ).bind(id, authUser.uid).run();
            }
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
        const authUser = await getAuthUser(request, env);
        const isAdmin = await isAdminAuthorized(request, env);
        if (!isAdmin && !authUser) {
          return errorResponse("Unauthorized", 401);
        }

        const body = await parseRequestBody(request);
        const { messageIds, chatId, readBy } = body;
        if (!isAdmin && readBy && readBy !== authUser.uid) {
          return errorResponse("Forbidden: Cannot mark messages read as another user.", 403);
        }

        if (Array.isArray(messageIds) && messageIds.length > 0 && env?.DB) {
          for (const id of messageIds) {
            if (isAdmin) {
              await env.DB.prepare(
                "UPDATE direct_messages SET is_delivered = 1, status = 'read', text = '', media_url = NULL, reply_to_text = NULL, extra_data = NULL WHERE id = ?"
              ).bind(id).run();
            } else {
              await env.DB.prepare(
                "UPDATE direct_messages SET is_delivered = 1, status = 'read', text = '', media_url = NULL, reply_to_text = NULL, extra_data = NULL WHERE id = ? AND recipient_id = ?"
              ).bind(id, authUser.uid).run();
            }
          }
        } else if (chatId && env?.DB) {
          if (isAdmin) {
            const actor = readBy || "";
            await env.DB.prepare(
              "UPDATE direct_messages SET is_delivered = 1, status = 'read', text = '', media_url = NULL, reply_to_text = NULL, extra_data = NULL WHERE chat_id = ? AND sender_id != ?"
            ).bind(chatId, actor).run();
          } else {
            await env.DB.prepare(
              "UPDATE direct_messages SET is_delivered = 1, status = 'read', text = '', media_url = NULL, reply_to_text = NULL, extra_data = NULL WHERE chat_id = ? AND recipient_id = ?"
            ).bind(chatId, authUser.uid).run();
          }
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
        const authUser = await getAuthUser(request, env);
        const isAdmin = await isAdminAuthorized(request, env);
        if (!isAdmin && !authUser) {
          return errorResponse("Unauthorized", 401);
        }

        const body = await parseRequestBody(request);
        const { messageId, chatId } = body;
        if (!messageId) return errorResponse("messageId is required.");

        if (env?.DB) {
          const row = await env.DB.prepare(
            "SELECT sender_id, recipient_id, extra_data FROM direct_messages WHERE id = ?"
          ).bind(messageId).first();

          if (row) {
            if (!isAdmin && row.recipient_id !== authUser.uid && row.sender_id !== authUser.uid) {
              return errorResponse("Forbidden: You are not a participant of this message.", 403);
            }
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
        if (!isAdmin && !authUser) {
          return errorResponse("Unauthorized", 401);
        }

        if (env?.DB) {
          const row = await env.DB.prepare(
            "SELECT * FROM direct_messages WHERE id = ?"
          ).bind(targetMsgId).first();

          if (!row) {
            return jsonResponse({ success: true, message: "Message not found or already deleted." });
          }

          // Security: Only authenticated sender (or admin) can delete for everyone
          if (!isAdmin && (!authUser || authUser.uid !== row.sender_id)) {
            return errorResponse("Forbidden: Only the sender can delete this message for everyone.", 403);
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
        const authUser = await getAuthUser(request, env);
        const isAdmin = await isAdminAuthorized(request, env);
        if (!isAdmin && !authUser) {
          return errorResponse("Unauthorized", 401);
        }

        const body = await parseRequestBody(request);
        const { targetUserId, callerId, callerName, callerPhoto, callId, isVideo } = body;
        if (!targetUserId || !callId) return errorResponse("targetUserId and callId required.");
        if (!isAdmin && callerId && callerId !== authUser.uid) {
          return errorResponse("Forbidden: callerId does not match authenticated user.", 403);
        }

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
        const authUser = await getAuthUser(request, env);
        const isAdmin = await isAdminAuthorized(request, env);
        if (!isAdmin && !authUser) {
          return errorResponse("Unauthorized", 401);
        }

        const body = await parseRequestBody(request);
        const { targetUserId, callerId, callerName, callerPhoto, isVideo, callId, connectionId } = body;
        if (!targetUserId) return errorResponse("targetUserId required.");
        if (!isAdmin && callerId && callerId !== authUser.uid) {
          return errorResponse("Forbidden: callerId does not match authenticated user.", 403);
        }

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
        const authUser = await getAuthUser(request, env);
        const isAdmin = await isAdminAuthorized(request, env);
        if (!isAdmin && !authUser) {
          return errorResponse("Unauthorized", 401);
        }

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
        if (!isAdmin && (!authUser || authUser.uid !== userId)) {
          return errorResponse("Unauthorized", authUser ? 403 : 401);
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
        if (!isAdmin && (!authUser || authUser.uid !== userId)) {
          return errorResponse("Unauthorized", authUser ? 403 : 401);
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

    // ── WALLET & RAZORPAY SERVER-SIDE PAYMENT APIS ─────────────────────────

    // Helper: HMAC-SHA256 hex digest
    async function hmacSha256Hex(secretStr, messageStr) {
      const enc = new TextEncoder();
      const key = await crypto.subtle.importKey(
        "raw",
        enc.encode(secretStr),
        { name: "HMAC", hash: "SHA-256" },
        false,
        ["sign"]
      );
      const sig = await crypto.subtle.sign("HMAC", key, enc.encode(messageStr));
      return Array.from(new Uint8Array(sig))
        .map((b) => b.toString(16).padStart(2, "0"))
        .join("");
    }

    // Helper: Idempotently settle a verified Razorpay order/payment
    async function settleVerifiedRazorpayPayment({
      db,
      orderId,
      paymentId,
      amountInr,
      userId,
      purpose = "wallet_topup",
      albumId = "",
      albumTitle = "",
      creatorId = "",
      buyerName = "",
    }) {
      const nowIso = new Date().toISOString();
      if (!db) {
        return { alreadyProcessed: false, balance: amountInr };
      }

      const existingTx = await db
        .prepare("SELECT id FROM wallet_transactions WHERE payment_id = ? LIMIT 1")
        .bind(paymentId)
        .first();
      if (existingTx) {
        const w = await db.prepare("SELECT balance FROM wallets WHERE user_id = ?").bind(userId).first();
        return { alreadyProcessed: true, balance: w?.balance ?? 0.0 };
      }

      if (orderId) {
        await db
          .prepare("UPDATE payment_orders SET status = 'paid', payment_id = ?, paid_at = ? WHERE order_id = ?")
          .bind(paymentId, nowIso, orderId)
          .run();
      }

      if (purpose === "album_purchase") {
        const txId = `rzp_${paymentId}`;
        await db
          .prepare(
            "INSERT INTO wallet_transactions (id, user_id, amount, type, title, description, status, payment_id, order_id, created_at) VALUES (?, ?, ?, 'purchase_razorpay', ?, ?, 'success', ?, ?, ?)"
          )
          .bind(
            txId,
            userId,
            amountInr,
            albumTitle ? `Purchased Album '${albumTitle}' (Razorpay)` : "Album Purchase (Razorpay)",
            `Paid ₹${amountInr.toFixed(2)} via Razorpay`,
            paymentId,
            orderId || "",
            nowIso
          )
          .run();

        if (creatorId && creatorId !== userId) {
          const creatorShare = Number((amountInr * 0.85).toFixed(2));
          await db
            .prepare(
              "INSERT INTO wallets (user_id, balance, total_earnings, total_withdrawn, coins, updated_at) VALUES (?, ?, ?, 0.0, 0, ?) ON CONFLICT(user_id) DO UPDATE SET balance = balance + ?, total_earnings = total_earnings + ?, updated_at = ?"
            )
            .bind(creatorId, creatorShare, creatorShare, nowIso, creatorShare, creatorShare, nowIso)
            .run();
          await db
            .prepare(
              "INSERT INTO wallet_transactions (id, user_id, amount, type, title, description, status, payment_id, order_id, created_at) VALUES (?, ?, ?, 'sale_earning', ?, ?, 'success', ?, ?, ?)"
            )
            .bind(
              `sale_${paymentId}`,
              creatorId,
              creatorShare,
              albumTitle ? `Album Sale Earning: '${albumTitle}'` : "Album Sale Earning",
              `${buyerName || "A user"} purchased your album for ₹${amountInr.toFixed(2)}`,
              `creator_${paymentId}`,
              orderId || "",
              nowIso
            )
            .run();
        }
        const w = await db.prepare("SELECT balance FROM wallets WHERE user_id = ?").bind(userId).first();
        return { alreadyProcessed: false, balance: w?.balance ?? 0.0 };
      }

      // Default: wallet_topup
      await db
        .prepare(
          "INSERT INTO wallets (user_id, balance, total_earnings, total_withdrawn, coins, updated_at) VALUES (?, ?, 0.0, 0.0, 0, ?) ON CONFLICT(user_id) DO UPDATE SET balance = balance + ?, updated_at = ?"
        )
        .bind(userId, amountInr, nowIso, amountInr, nowIso)
        .run();

      const txId = `rzp_${paymentId}`;
      await db
        .prepare(
          "INSERT INTO wallet_transactions (id, user_id, amount, type, title, description, status, payment_id, order_id, created_at) VALUES (?, ?, ?, 'topup', 'Wallet Top Up (Razorpay)', ?, 'success', ?, ?, ?)"
        )
        .bind(txId, userId, amountInr, `Added ₹${amountInr.toFixed(2)} to wallet via Razorpay`, paymentId, orderId || "", nowIso)
        .run();

      const w = await db.prepare("SELECT balance FROM wallets WHERE user_id = ?").bind(userId).first();
      return { alreadyProcessed: false, balance: w?.balance ?? amountInr };
    }

    // POST /api/payment/create-order
    if (url.pathname === "/api/payment/create-order" && method === "POST") {
      try {
        const authUser = await getAuthUser(request, env);
        if (!authUser) return errorResponse("Unauthorized", 401);

        const keyId = env?.RAZORPAY_KEY_ID ? String(env.RAZORPAY_KEY_ID).trim() : "";
        const keySecret = env?.RAZORPAY_KEY_SECRET ? String(env.RAZORPAY_KEY_SECRET).trim() : "";
        if (!keyId || !keySecret) {
          return errorResponse("Server misconfigured: RAZORPAY_KEY_ID or RAZORPAY_KEY_SECRET is not set.", 500);
        }

        const body = await parseRequestBody(request);
        const amount = Number(body.amount);
        const purpose = String(body.purpose || "wallet_topup").trim();
        const albumId = String(body.albumId || "").trim();
        if (!Number.isFinite(amount) || amount <= 0) {
          return errorResponse("Valid positive amount is required.", 400);
        }

        const amountPaise = Math.round(amount * 100);
        if (amountPaise < 100) {
          return errorResponse("Minimum payment amount is ₹1.00.", 400);
        }
        const amountInr = Number((amountPaise / 100).toFixed(2));
        const receipt = `rcpt_${authUser.uid.slice(0, 12)}_${Date.now()}`;

        const rzpRes = await fetch("https://api.razorpay.com/v1/orders", {
          method: "POST",
          headers: {
            "Authorization": "Basic " + btoa(`${keyId}:${keySecret}`),
            "Content-Type": "application/json",
          },
          body: JSON.stringify({
            amount: amountPaise,
            currency: "INR",
            receipt,
            notes: {
              userId: authUser.uid,
              purpose,
              albumId,
            },
          }),
        });

        const rzpData = await rzpRes.json();
        if (!rzpRes.ok || !rzpData?.id) {
          return errorResponse("Razorpay order creation failed: " + (rzpData?.error?.description || rzpRes.statusText), 502);
        }

        const nowIso = new Date().toISOString();
        if (env?.DB) {
          await env.DB.prepare(
            "INSERT INTO payment_orders (order_id, user_id, amount_paise, amount_inr, currency, purpose, album_id, status, created_at) VALUES (?, ?, ?, ?, 'INR', ?, ?, 'created', ?)"
          ).bind(rzpData.id, authUser.uid, amountPaise, amountInr, purpose, albumId, nowIso).run();
        } else {
          memoryDB.paymentOrders.set(rzpData.id, {
            order_id: rzpData.id,
            user_id: authUser.uid,
            amount_paise: amountPaise,
            amount_inr: amountInr,
            currency: "INR",
            purpose,
            album_id: albumId,
            status: "created",
            created_at: nowIso,
          });
        }

        return jsonResponse({
          success: true,
          orderId: rzpData.id,
          amount: amountPaise,
          amountInr,
          currency: "INR",
          keyId,
        });
      } catch (e) {
        return errorResponse("Create order failed: " + e.message, 500);
      }
    }

    // POST /api/payment/verify
    if (url.pathname === "/api/payment/verify" && method === "POST") {
      try {
        const authUser = await getAuthUser(request, env);
        if (!authUser) return errorResponse("Unauthorized", 401);

        const keySecret = env?.RAZORPAY_KEY_SECRET ? String(env.RAZORPAY_KEY_SECRET).trim() : "";
        if (!keySecret) {
          return errorResponse("Server misconfigured: RAZORPAY_KEY_SECRET is not set.", 500);
        }

        const body = await parseRequestBody(request);
        const { orderId, paymentId, signature, purpose, albumId, albumTitle, creatorId, buyerName } = body;
        if (!orderId || !paymentId || !signature) {
          return errorResponse("orderId, paymentId, and signature are required.", 400);
        }

        const expectedHex = await hmacSha256Hex(keySecret, `${orderId}|${paymentId}`);
        if (!timingSafeEqualStr(expectedHex, String(signature).trim().toLowerCase())) {
          return errorResponse("Invalid Razorpay payment signature.", 403);
        }

        let order = null;
        if (env?.DB) {
          order = await env.DB.prepare("SELECT * FROM payment_orders WHERE order_id = ?").bind(orderId).first();
        } else {
          order = memoryDB.paymentOrders.get(orderId);
        }

        if (!order) {
          return errorResponse("Payment order not found.", 404);
        }
        if (order.user_id !== authUser.uid) {
          return errorResponse("Forbidden: Order does not belong to current user.", 403);
        }

        const resolvedPurpose = String(purpose || order.purpose || "wallet_topup");
        const resolvedAlbumId = String(albumId || order.album_id || "");
        const result = await settleVerifiedRazorpayPayment({
          db: env?.DB,
          orderId,
          paymentId,
          amountInr: Number(order.amount_inr),
          userId: authUser.uid,
          purpose: resolvedPurpose,
          albumId: resolvedAlbumId,
          albumTitle: String(albumTitle || ""),
          creatorId: String(creatorId || ""),
          buyerName: String(buyerName || authUser.name || "User"),
        });

        return jsonResponse({
          success: true,
          verified: true,
          alreadyProcessed: result.alreadyProcessed,
          balance: result.balance,
        });
      } catch (e) {
        return errorResponse("Payment verification failed: " + e.message, 500);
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
        const expectedHex = await hmacSha256Hex(webhookSecret, rawBody);

        if (!timingSafeEqualStr(expectedHex, String(signature).trim().toLowerCase())) {
          return errorResponse("Invalid webhook signature.", 403);
        }

        const payload = JSON.parse(rawBody);
        const event = payload.event;

        if (event === "payment.captured") {
          const entity = payload?.payload?.payment?.entity;
          const paymentId = entity?.id;
          const orderId = entity?.order_id;
          const amountInr = Number(((entity?.amount || 0) / 100).toFixed(2));
          if (paymentId && env?.DB) {
            let order = null;
            if (orderId) {
              order = await env.DB.prepare("SELECT * FROM payment_orders WHERE order_id = ?").bind(orderId).first();
            }
            const userId = order?.user_id || entity?.notes?.userId || "";
            const purpose = order?.purpose || entity?.notes?.purpose || "wallet_topup";
            const albumId = order?.album_id || entity?.notes?.albumId || "";
            if (userId && amountInr > 0) {
              await settleVerifiedRazorpayPayment({
                db: env.DB,
                orderId: orderId || "",
                paymentId,
                amountInr: order ? Number(order.amount_inr) : amountInr,
                userId,
                purpose,
                albumId,
              });
            }
          }
        }

        return jsonResponse({ success: true, event });
      } catch (e) {
        return errorResponse("Webhook processing failed: " + e.message, 500);
      }
    }

    // GET /api/wallet (Wallet summary + transactions + user withdrawals)
    if (url.pathname === "/api/wallet" && method === "GET") {
      try {
        const authUser = await getAuthUser(request, env);
        const isAdmin = await isAdminAuthorized(request, env);
        const reqUserId = url.searchParams.get("userId") || "";
        const targetUserId = isAdmin && reqUserId ? reqUserId : authUser?.uid;
        if (!isAdmin && (!authUser || (reqUserId && reqUserId !== authUser.uid))) {
          return errorResponse("Unauthorized", authUser ? 403 : 401);
        }

        if (env?.DB) {
          const w = await env.DB.prepare("SELECT * FROM wallets WHERE user_id = ?").bind(targetUserId).first();
          const txRes = await env.DB.prepare(
            "SELECT * FROM wallet_transactions WHERE user_id = ? ORDER BY created_at DESC LIMIT 50"
          ).bind(targetUserId).all();
          const withRes = await env.DB.prepare(
            "SELECT * FROM withdrawals WHERE user_id = ? ORDER BY created_at DESC LIMIT 50"
          ).bind(targetUserId).all();

          return jsonResponse({
            success: true,
            wallet: w || {
              user_id: targetUserId,
              balance: 0.0,
              total_earnings: 0.0,
              total_withdrawn: 0.0,
              updated_at: new Date().toISOString(),
            },
            transactions: txRes.results || [],
            withdrawals: withRes.results || [],
          });
        }
        return jsonResponse({
          success: true,
          wallet: { user_id: targetUserId, balance: 0.0, total_earnings: 0.0, total_withdrawn: 0.0, updated_at: new Date().toISOString() },
          transactions: [],
          withdrawals: [],
        });
      } catch (e) {
        return errorResponse("Fetch wallet failed: " + e.message, 500);
      }
    }

    // GET /api/wallet/transactions
    if (url.pathname === "/api/wallet/transactions" && method === "GET") {
      try {
        const authUser = await getAuthUser(request, env);
        const isAdmin = await isAdminAuthorized(request, env);
        const reqUserId = url.searchParams.get("userId") || "";
        const targetUserId = isAdmin && reqUserId ? reqUserId : authUser?.uid;
        if (!isAdmin && (!authUser || (reqUserId && reqUserId !== authUser.uid))) {
          return errorResponse("Unauthorized", authUser ? 403 : 401);
        }

        if (env?.DB) {
          const txRes = await env.DB.prepare(
            "SELECT * FROM wallet_transactions WHERE user_id = ? ORDER BY created_at DESC LIMIT 100"
          ).bind(targetUserId).all();
          return jsonResponse({ success: true, transactions: txRes.results || [] });
        }
        return jsonResponse({ success: true, transactions: [] });
      } catch (e) {
        return errorResponse("Fetch wallet transactions failed: " + e.message, 500);
      }
    }

    // POST /api/wallet/withdraw
    if (url.pathname === "/api/wallet/withdraw" && method === "POST") {
      try {
        const authUser = await getAuthUser(request, env);
        if (!authUser) return errorResponse("Unauthorized", 401);

        const body = await parseRequestBody(request);
        const amount = Number(body.amount);
        const upiId = String(body.upiId || "").trim();
        const bankDetails = String(body.bankDetails || "").trim();
        const accountNumber = String(body.accountNumber || "").trim();
        const ifscCode = String(body.ifscCode || "").trim();
        const accountHolderName = String(body.accountHolderName || "").trim();
        const bankName = String(body.bankName || "").trim();
        const userName = String(body.userName || authUser.name || "User").trim();
        const userEmail = String(body.userEmail || authUser.email || "").trim();

        if (!Number.isFinite(amount) || amount <= 0) {
          return errorResponse("Valid positive withdrawal amount is required.", 400);
        }
        if (!upiId && !accountNumber && !bankDetails) {
          return errorResponse("UPI ID or bank details are required.", 400);
        }

        const nowIso = new Date().toISOString();
        const reqId = `with_${Date.now()}_${generateRandomSaltHex(4)}`;

        if (env?.DB) {
          const debit = await env.DB.prepare(
            "UPDATE wallets SET balance = balance - ?, total_withdrawn = total_withdrawn + ?, updated_at = ? WHERE user_id = ? AND balance >= ?"
          ).bind(amount, amount, nowIso, authUser.uid, amount).run();

          if ((debit.meta?.changes || 0) === 0) {
            return errorResponse("Insufficient wallet balance for withdrawal.", 400);
          }

          await env.DB.prepare(
            "INSERT INTO withdrawals (id, user_id, user_name, user_email, amount, upi_id, bank_details, account_holder_name, bank_name, account_number, ifsc_code, status, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'pending', ?)"
          ).bind(
            reqId,
            authUser.uid,
            userName,
            userEmail,
            amount,
            upiId,
            bankDetails,
            accountHolderName,
            bankName,
            accountNumber,
            ifscCode,
            nowIso
          ).run();

          await env.DB.prepare(
            "INSERT INTO wallet_transactions (id, user_id, amount, type, title, description, status, created_at) VALUES (?, ?, ?, 'withdrawal', 'Withdrawal Requested', ?, 'pending', ?)"
          ).bind(`tx_${reqId}`, authUser.uid, -amount, `Withdrawal request of ₹${amount.toFixed(2)} to ${upiId || bankName || "Bank"}`, nowIso).run();

          const w = await env.DB.prepare("SELECT * FROM wallets WHERE user_id = ?").bind(authUser.uid).first();
          return jsonResponse({ success: true, withdrawalId: reqId, wallet: w });
        }
        return errorResponse("Database unavailable.", 503);
      } catch (e) {
        return errorResponse("Withdrawal request failed: " + e.message, 500);
      }
    }

    // POST /api/wallet/purchase-album
    if (url.pathname === "/api/wallet/purchase-album" && method === "POST") {
      try {
        const authUser = await getAuthUser(request, env);
        if (!authUser) return errorResponse("Unauthorized", 401);

        const body = await parseRequestBody(request);
        const albumId = String(body.albumId || "").trim();
        const albumTitle = String(body.albumTitle || "Album").trim();
        const creatorId = String(body.creatorId || "").trim();
        const buyerName = String(body.buyerName || authUser.name || "User").trim();
        const amount = Number(body.amount);

        if (!albumId || !Number.isFinite(amount) || amount < 0) {
          return errorResponse("Valid albumId and amount are required.", 400);
        }

        const nowIso = new Date().toISOString();
        if (env?.DB) {
          if (amount > 0) {
            const debit = await env.DB.prepare(
              "UPDATE wallets SET balance = balance - ?, updated_at = ? WHERE user_id = ? AND balance >= ?"
            ).bind(amount, nowIso, authUser.uid, amount).run();
            if ((debit.meta?.changes || 0) === 0) {
              return errorResponse("Insufficient wallet balance.", 400);
            }

            await env.DB.prepare(
              "INSERT INTO wallet_transactions (id, user_id, amount, type, title, description, status, created_at) VALUES (?, ?, ?, 'purchase', ?, ?, 'success', ?)"
            ).bind(
              `pur_${Date.now()}_${generateRandomSaltHex(3)}`,
              authUser.uid,
              -amount,
              `Purchased Album '${albumTitle}'`,
              `Paid ₹${amount.toFixed(2)} using wallet balance`,
              nowIso
            ).run();

            if (creatorId && creatorId !== authUser.uid) {
              const creatorEarnings = Number((amount * 0.85).toFixed(2));
              await env.DB.prepare(
                "INSERT INTO wallets (user_id, balance, total_earnings, total_withdrawn, coins, updated_at) VALUES (?, ?, ?, 0.0, 0, ?) ON CONFLICT(user_id) DO UPDATE SET balance = balance + ?, total_earnings = total_earnings + ?, updated_at = ?"
              ).bind(creatorId, creatorEarnings, creatorEarnings, nowIso, creatorEarnings, creatorEarnings, nowIso).run();

              await env.DB.prepare(
                "INSERT INTO wallet_transactions (id, user_id, amount, type, title, description, status, created_at) VALUES (?, ?, ?, 'sale_earning', ?, ?, 'success', ?)"
              ).bind(
                `sale_${Date.now()}_${generateRandomSaltHex(3)}`,
                creatorId,
                creatorEarnings,
                `Album Sale Earning: '${albumTitle}'`,
                `${buyerName} purchased your album for ₹${amount.toFixed(2)}`,
                nowIso
              ).run();
            }
          }
          const w = await env.DB.prepare("SELECT * FROM wallets WHERE user_id = ?").bind(authUser.uid).first();
          return jsonResponse({ success: true, wallet: w });
        }
        return errorResponse("Database unavailable.", 503);
      } catch (e) {
        return errorResponse("Album purchase failed: " + e.message, 500);
      }
    }

    // ── PROXY ROUTE (Universal HLS/MP4 Streaming Engine with SSRF Protection) ────

    if (url.pathname === "/proxy") {
      if (method !== "GET" && method !== "HEAD") {
        return errorResponse("Method Not Allowed: /proxy only supports GET and HEAD.", 405);
      }

      const clientIp = getClientIP(request);
      if (!checkRateLimit(`proxy_${clientIp}`, 240, 60000)) {
        return errorResponse("Proxy rate limit exceeded. Please slow down.", 429);
      }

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

      const buildUpstreamHeaders = (targetObj) => {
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
        } else if (targetObj.hostname.includes("tik.porn")) {
          reqHeaders.set("Referer", "https://tik.porn/");
          reqHeaders.set("Origin", "https://tik.porn");
        } else {
          reqHeaders.set("Referer", targetObj.origin + "/");
          reqHeaders.set("Origin", targetObj.origin);
        }

        const cookie = getCookiesForSite(targetObj.hostname);
        if (cookie) reqHeaders.set("Cookie", cookie);

        reqHeaders.delete("Host");
        reqHeaders.delete("host");
        reqHeaders.delete("cf-connecting-ip");
        reqHeaders.delete("cf-ray");
        reqHeaders.delete("x-forwarded-for");
        reqHeaders.delete("x-real-ip");
        reqHeaders.delete("authorization");
        return reqHeaders;
      };

      const MAX_REDIRECTS = 5;
      let currentTarget = parsedTarget;
      let upstream;
      try {
        for (let hop = 0; hop <= MAX_REDIRECTS; hop++) {
          upstream = await fetch(currentTarget.toString(), {
            method: request.method,
            headers: buildUpstreamHeaders(currentTarget),
            redirect: "manual",
          });

          if ([301, 302, 303, 307, 308].includes(upstream.status)) {
            const loc = upstream.headers.get("Location");
            if (!loc) break;
            if (hop === MAX_REDIRECTS) {
              return errorResponse("Too many redirects from upstream.", 502);
            }
            const nextUrl = new URL(loc, currentTarget);
            if (isBlockedTargetUrl(nextUrl.toString())) {
              return errorResponse("Forbidden: Redirect target points to blocked internal or private IP space.", 403);
            }
            if (nextUrl.hostname.includes("hv-h.phncdn.com") || nextUrl.hostname.startsWith("hv-")) {
              nextUrl.hostname = nextUrl.hostname.replace(/^hv-/, "ev-");
            }
            currentTarget = nextUrl;
            continue;
          }
          break;
        }
      } catch (err) {
        return jsonResponse({ error: "Upstream fetch failed: " + err.message, target: currentTarget.toString() }, 502);
      }

      const upstreamContentType = (upstream.headers.get("content-type") || "").toLowerCase();
      const isM3U8 =
        upstreamContentType.includes("mpegurl") ||
        upstreamContentType.includes("m3u8") ||
        currentTarget.pathname.endsWith(".m3u8") ||
        currentTarget.search.includes(".m3u8");

      if (isM3U8 && upstream.status >= 200 && upstream.status < 300) {
        const text = await upstream.text();
        const rewritten = rewriteM3U8(text, currentTarget.toString(), workerProxyBase, referer || "");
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
}
