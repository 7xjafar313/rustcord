const crypto = require('crypto');
const UAParser = require('ua-parser-js');

const AVATAR_EMOJIS = ['🎭', '🕶️', '🦊', '👾', '🌙', '⚡', '🎧', '💎', '🏈', '🔥'];
const geoCache = new Map();
const GEO_TTL_MS = 1000 * 60 * 60; // 1 hour

function normalizeIp(rawIp) {
  if (!rawIp) return '127.0.0.1';
  const first = String(rawIp).split(',')[0].trim();
  if (first.startsWith('::ffff:')) return first.slice(7);
  return first;
}

function getClientIp(req) {
  const forwarded = req.headers['x-forwarded-for'] || req.headers['cf-connecting-ip'] || req.headers['x-real-ip'];
  return normalizeIp(forwarded || req.socket?.remoteAddress || '127.0.0.1');
}

function isPrivateIp(ip) {
  if (!ip) return true;
  if (ip === '127.0.0.1' || ip === '::1' || ip === 'localhost') return true;
  if (ip.startsWith('10.') || ip.startsWith('192.168.') || ip.startsWith('fc') || ip.startsWith('fd')) return true;
  if (/^172\.(1[6-9]|2\d|3[0-1])\./.test(ip)) return true;
  return false;
}

function hashIp(ip) {
  return crypto.createHash('sha256').update(`sup-ip:${ip}`).digest('hex').slice(0, 16);
}

function getOrCreateSenderSession(req, res) {
  let token = req.cookies?.sup_sid || req.headers['x-sup-sender'];
  if (!token || !/^user_[a-f0-9]{6}$/i.test(token)) {
    const ip = getClientIp(req);
    const seed = `${ip}:${crypto.randomBytes(6).toString('hex')}:${Date.now()}`;
    const hex = crypto.createHash('sha256').update(seed).digest('hex').slice(0, 6);
    token = `user_${hex}`;
    if (res && typeof res.cookie === 'function') {
      res.cookie('sup_sid', token, {
        httpOnly: true,
        sameSite: 'lax',
        maxAge: 1000 * 60 * 60 * 24 * 365
      });
    }
  }
  const idx = parseInt(token.slice(-2), 16) % AVATAR_EMOJIS.length;
  return {
    senderToken: token,
    senderHandle: `@${token}`,
    senderAvatarEmoji: AVATAR_EMOJIS[Number.isNaN(idx) ? 0 : idx]
  };
}

function parseDeviceInfo(req) {
  const uaString = req.headers['user-agent'] || '';
  const parser = new UAParser(uaString);
  const res = parser.getResult();
  const osName = res.os?.name || 'Unknown OS';
  const osVer = res.os?.version ? ` ${res.os.version}` : '';
  const software = `${osName}${osVer}`.trim();

  let sentFrom = 'Web Browser';
  if (/Instagram/i.test(uaString)) sentFrom = 'Instagram In-App Browser';
  else if (/Snapchat/i.test(uaString)) sentFrom = 'Snapchat Browser';
  else if (/SupAndroidApp/i.test(uaString)) sentFrom = 'Sup Android App';
  else if (res.browser?.name) sentFrom = `${res.browser.name} (Web Browser)`;

  return {
    software,
    sentFrom,
    userAgent: uaString.slice(0, 220)
  };
}

async function fetchJsonWithTimeout(url, timeoutMs = 1500) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    const resp = await fetch(url, { signal: controller.signal });
    if (!resp.ok) return null;
    return await resp.json();
  } catch {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

async function resolveGeoInfo(ip) {
  if (isPrivateIp(ip)) {
    return {
      city: 'Baghdad',
      country: 'Iraq (تشغيل محلي)',
      locationLabel: 'Local Network · تشغيل محلي',
      isp: 'Localhost / Wi-Fi LAN',
      lat: 33.3152,
      lon: 44.3661
    };
  }

  const cached = geoCache.get(ip);
  if (cached && Date.now() - cached.ts < GEO_TTL_MS) {
    return cached.data;
  }

  let data = null;
  const primary = await fetchJsonWithTimeout(`http://ip-api.com/json/${encodeURIComponent(ip)}?fields=status,country,city,lat,lon,isp,org`);
  if (primary && primary.status === 'success') {
    data = {
      city: primary.city || 'Unknown',
      country: primary.country || 'Unknown',
      locationLabel: [primary.city, primary.country].filter(Boolean).join(', ') || 'Unknown',
      isp: primary.isp || primary.org || 'Unknown ISP',
      lat: Number(primary.lat) || 33.3152,
      lon: Number(primary.lon) || 44.3661
    };
  } else {
    const fallback = await fetchJsonWithTimeout(`https://ipwho.is/${encodeURIComponent(ip)}`);
    if (fallback && fallback.success) {
      data = {
        city: fallback.city || 'Unknown',
        country: fallback.country || 'Unknown',
        locationLabel: [fallback.city, fallback.country].filter(Boolean).join(', ') || 'Unknown',
        isp: fallback.connection?.isp || fallback.connection?.org || 'Unknown ISP',
        lat: Number(fallback.latitude) || 33.3152,
        lon: Number(fallback.longitude) || 44.3661
      };
    }
  }

  if (!data) {
    data = {
      city: 'Unknown',
      country: 'Network',
      locationLabel: 'Approximate Location',
      isp: 'Internet Service Provider',
      lat: 33.3152,
      lon: 44.3661
    };
  }

  geoCache.set(ip, { ts: Date.now(), data });
  return data;
}

async function buildSenderHints(req, res) {
  const ip = getClientIp(req);
  const ipHash = hashIp(ip);
  const session = getOrCreateSenderSession(req, res);
  const device = parseDeviceInfo(req);
  const geo = await resolveGeoInfo(ip);

  return {
    ...session,
    ipHash,
    rawIpForAdmin: ip,
    software: device.software,
    sentFrom: device.sentFrom,
    userAgent: device.userAgent,
    isp: geo.isp,
    city: geo.city,
    country: geo.country,
    locationLabel: geo.locationLabel,
    lat: geo.lat,
    lon: geo.lon,
    capturedAt: new Date().toISOString()
  };
}

module.exports = {
  buildSenderHints,
  getOrCreateSenderSession,
  getClientIp,
  hashIp
};
