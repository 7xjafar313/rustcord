const fs = require('fs');
const path = require('path');
const express = require('express');
const cors = require('cors');
const cookieParser = require('cookie-parser');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const multer = require('multer');

const config = require('./config');
const { StorageManager, createId } = require('./storage');
const { buildSenderHints, getOrCreateSenderSession, getClientIp, hashIp } = require('./hints');

const app = express();
const storage = new StorageManager();
const upload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: 10 * 1024 * 1024 }
});

const RESERVED_PATHS = new Set([
  'api',
  'app',
  'admin',
  'assets',
  'downloads',
  'download',
  'uploads',
  'u',
  'favicon.ico',
  'manifest.json',
  'robots.txt'
]);

const recentViewCooldown = new Map();
const messageStreams = new Map();

function pushRealtimeMessage(recipientUsername, msg) {
  const key = String(recipientUsername || '').toLowerCase();
  const clients = messageStreams.get(key);
  if (!clients || !clients.size) return;
  const payload = `event: message\ndata: ${JSON.stringify(msg)}\n\n`;
  for (const res of clients) {
    try {
      res.write(payload);
    } catch {
      clients.delete(res);
    }
  }
}

async function sendPushNotification(user, title, body, data = {}) {
  try {
    if (!storage.messaging || !user) return;
    const tokens = Array.isArray(user.fcmTokens) ? user.fcmTokens.filter(Boolean) : [];
    if (!tokens.length) return;
    const resp = await storage.messaging.sendEachForMulticast({
      tokens,
      notification: { title, body },
      data: Object.fromEntries(Object.entries(data).map(([k, v]) => [k, String(v ?? '')])),
      android: {
        priority: 'high',
        notification: {
          channelId: 'sup_messages_v2',
          sound: 'default',
          defaultSound: true,
          defaultVibrateTimings: true
        }
      }
    });
    const badTokens = [];
    resp.responses.forEach((r, idx) => {
      if (!r.success) {
        const code = r.error?.code || '';
        if (code === 'messaging/registration-token-not-registered' || code === 'messaging/invalid-registration-token') {
          badTokens.push(tokens[idx]);
        }
      }
    });
    if (badTokens.length > 0) {
      const cleaned = tokens.filter((t) => !badTokens.includes(t));
      await storage.updateUser(user.usernameLower, { fcmTokens: cleaned });
    }
  } catch (err) {
    console.warn('[fcm] push error:', err.message);
  }
}

app.set('trust proxy', true);
app.use(cors({ origin: true, credentials: true }));
app.use(cookieParser());
app.use(express.json({ limit: '2mb' }));
app.use(express.urlencoded({ extended: true }));

app.use('/assets', express.static(path.join(config.PUBLIC_DIR, 'assets')));
app.use('/downloads', express.static(path.join(config.PUBLIC_DIR, 'downloads')));
app.use('/uploads', express.static(config.UPLOAD_DIR));

function sanitizeUser(user) {
  if (!user) return null;
  const { passwordHash, ...safe } = user;
  return safe;
}

function signToken(user) {
  return jwt.sign(
    { username: user.usernameLower, role: user.role },
    config.JWT_SECRET,
    { expiresIn: '30d' }
  );
}

async function requireAuth(req, res, next) {
  try {
    const authHeader = req.headers.authorization || '';
    const token = authHeader.startsWith('Bearer ')
      ? authHeader.slice(7).trim()
      : (req.query?.token ? String(req.query.token).trim() : req.cookies?.sup_token);
    if (!token) return res.status(401).json({ error: 'يرجى تسجيل الدخول أولاً' });

    const payload = jwt.verify(token, config.JWT_SECRET);
    const user = await storage.getUserByUsername(payload.username);
    if (!user) return res.status(401).json({ error: 'الحساب غير موجود' });
    if (user.isBanned) return res.status(403).json({ error: 'تم حظر هذا الحساب من الإدارة' });

    req.user = user;
    next();
  } catch {
    return res.status(401).json({ error: 'انتهت صلاحية الجلسة، سجل الدخول مجدداً' });
  }
}

function requireAdmin(req, res, next) {
  if (!req.user || req.user.role !== 'admin') {
    return res.status(403).json({ error: 'صلاحيات الأدمن مطلوبة' });
  }
  next();
}

function resolveBaseUrl(req, appConfig) {
  if (appConfig?.publicBaseUrl && appConfig.publicBaseUrl.trim()) {
    return appConfig.publicBaseUrl.trim().replace(/\/+$/, '');
  }
  const proto = req.headers['x-forwarded-proto'] || req.protocol || 'http';
  const host = req.headers['x-forwarded-host'] || req.get('host');
  return `${proto}://${host}`;
}

function resolveDownloadTarget(appConfig) {
  if (appConfig?.mediafireUrl && appConfig.mediafireUrl.trim()) {
    return appConfig.mediafireUrl.trim();
  }
  const localApk = path.join(config.PUBLIC_DIR, 'downloads', 'sup.apk');
  if (fs.existsSync(localApk)) {
    return '/downloads/sup.apk';
  }
  return appConfig?.apkDownloadUrl || '/#download';
}

function getTemplateById(templateId) {
  return (
    config.PROMPT_TEMPLATES.find((t) => t.id === templateId || t.slug === templateId) ||
    config.PROMPT_TEMPLATES[0]
  );
}

// ==================== Health & Public Config ====================

app.get('/api/health', (req, res) => {
  res.json({
    ok: true,
    app: 'sup',
    storageMode: storage.mode,
    timestamp: new Date().toISOString()
  });
});

app.get('/api/public/config', async (req, res) => {
  const appConfig = await storage.getConfig();
  const baseUrl = resolveBaseUrl(req, appConfig);
  const localApkExists = fs.existsSync(path.join(config.PUBLIC_DIR, 'downloads', 'sup.apk'));
  res.json({
    appName: appConfig.appName || 'sup',
    baseUrl,
    downloadUrl: resolveDownloadTarget(appConfig),
    mediafireUrl: appConfig.mediafireUrl || '',
    localApkAvailable: localApkExists,
    announcementText: appConfig.announcementText || '',
    templates: config.PROMPT_TEMPLATES,
    randomQuestions: config.RANDOM_QUESTIONS
  });
});

// ==================== APK Direct Download Route ====================

app.get('/download', async (req, res) => {
  const appConfig = await storage.getConfig();
  const mediafire = (appConfig.mediafireUrl || '').trim();
  if (mediafire) {
    return res.redirect(mediafire);
  }
  const localApk = path.join(config.PUBLIC_DIR, 'downloads', 'sup.apk');
  if (fs.existsSync(localApk)) {
    return res.download(localApk, 'sup.apk');
  }
  return res.redirect('/?apk=pending#download');
});

// ==================== Authentication ====================

app.post('/api/auth/login', async (req, res) => {
  try {
    const rawInput = String(req.body?.username || '').trim();
    const password = String(req.body?.password || '');
    if (!rawInput || !password) {
      return res.status(400).json({ error: 'أدخل اسم المستخدم أو البريد وكلمة المرور' });
    }
    const lowerInput = rawInput.toLowerCase();
    let user = await storage.getUserByUsername(lowerInput);
    if (!user && lowerInput.includes('@')) {
      const allUsers = await storage.getAllUsers();
      user = allUsers.find((u) => (u.email || '').toLowerCase() === lowerInput) || null;
      if (!user) {
        const prefix = lowerInput.split('@')[0].replace(/[^a-z0-9_.]/g, '');
        if (prefix) user = await storage.getUserByUsername(prefix);
      }
    }
    if (!user) {
      return res.status(401).json({ error: 'بيانات الدخول غير صحيحة' });
    }
    const valid = await bcrypt.compare(password, user.passwordHash);
    if (!valid) {
      return res.status(401).json({ error: 'اسم المستخدم أو كلمة المرور غير صحيحة' });
    }
    if (user.isBanned) {
      return res.status(403).json({ error: 'تم حظر هذا الحساب' });
    }
    const loginIpHash = hashIp(getClientIp(req));
    if (user.lastIpHash !== loginIpHash) {
      await storage.updateUser(user.usernameLower, { lastIpHash: loginIpHash });
    }
    const token = signToken(user);
    res.cookie('sup_token', token, { httpOnly: false, sameSite: 'lax', maxAge: 1000 * 60 * 60 * 24 * 30 });
    res.json({ token, user: sanitizeUser(user) });
  } catch (err) {
    res.status(500).json({ error: 'حدث خطأ أثناء تسجيل الدخول' });
  }
});

app.post('/api/auth/register', async (req, res) => {
  try {
    const rawInput = String(req.body?.username || '').trim();
    const rawEmail = String(req.body?.email || '').trim().toLowerCase();
    const isEmailInput = rawInput.includes('@');
    const email = rawEmail || (isEmailInput ? rawInput.toLowerCase() : '');
    let rawUsername = isEmailInput
      ? rawInput.split('@')[0].replace(/[^a-zA-Z0-9_.]/g, '').slice(0, 24)
      : rawInput;
    const password = String(req.body?.password || '');
    const displayName = String(req.body?.displayName || rawUsername).trim().slice(0, 32);

    if (!/^[a-zA-Z0-9_.]{2,24}$/.test(rawUsername)) {
      return res.status(400).json({
        error: 'اسم المستخدم يجب أن يكون من 2 إلى 24 حرفاً (أحرف إنجليزية، أرقام، _ أو .)'
      });
    }
    const lower = rawUsername.toLowerCase();
    if (RESERVED_PATHS.has(lower)) {
      return res.status(400).json({ error: 'هذا الاسم محجوز للنظام، اختر اسماً آخر' });
    }
    if (password.length < 4) {
      return res.status(400).json({ error: 'كلمة المرور يجب أن تكون 4 أحرف على الأقل' });
    }

    let existing = await storage.getUserByUsername(lower);
    if (existing && isEmailInput) {
      const suffix = Math.floor(100 + Math.random() * 900);
      rawUsername = `${rawUsername.slice(0, 20)}${suffix}`;
      existing = await storage.getUserByUsername(rawUsername.toLowerCase());
    }
    if (existing) {
      return res.status(409).json({ error: 'اسم المستخدم مستخدم بالفعل' });
    }
    const finalLower = rawUsername.toLowerCase();

    const appConfig = await storage.getConfig();
    const passwordHash = await bcrypt.hash(password, 10);
    const user = await storage.createUser({
      id: createId('usr'),
      username: rawUsername,
      usernameLower: finalLower,
      email,
      displayName: displayName || rawUsername,
      passwordHash,
      role: 'user',
      isPro: false,
      isBanned: false,
      isPaused: false,
      avatarUrl: '',
      cardPhotoUrl: '',
      activeTemplate: 'default',
      customPrompts: {},
      hiddenWords: [],
      blockedSenders: [],
      settings: {
        postReminders: true,
        newMessages: true,
        teamMessages: true,
        advancedFiltering: true
      },
      lastIpHash: hashIp(getClientIp(req)),
      createdAt: new Date().toISOString()
    });

    await storage.createMessage({
      id: createId('msg'),
      recipientUsername: lower,
      templateId: 'default',
      promptText: 'أرسل لي رسائل دون الكشف عن هويتك!',
      body: `أهلاً ${rawUsername}! رابطك جاهز الآن، انسخه وشاركه على إنستغرام لاستقبال أولى رسائلك المجهولة 🎭🔥`,
      isRead: false,
      isFlagged: false,
      isHiddenByFilter: false,
      senderToken: 'user_sup001',
      senderHandle: '@Team_sup',
      senderAvatarEmoji: '🎭',
      hints: {
        ipHash: 'team_sup_system',
        rawIpForAdmin: '127.0.0.1',
        software: 'Sup Cloud Engine',
        sentFrom: 'Team sup Official',
        isp: 'sup Anonymous Network',
        city: 'Baghdad',
        country: 'Iraq',
        locationLabel: 'Baghdad, Iraq',
        lat: 33.3152,
        lon: 44.3661,
        capturedAt: new Date().toISOString()
      },
      sentAt: new Date().toISOString()
    });

    const token = signToken(user);
    res.cookie('sup_token', token, { httpOnly: false, sameSite: 'lax', maxAge: 1000 * 60 * 60 * 24 * 30 });
    res.status(201).json({ token, user: sanitizeUser(user) });
  } catch (err) {
    res.status(500).json({ error: 'تعذر إنشاء الحساب' });
  }
});

// ==================== Authenticated User Account ====================

app.get('/api/me', requireAuth, async (req, res) => {
  const appConfig = await storage.getConfig();
  const baseUrl = resolveBaseUrl(req, appConfig);
  const messages = await storage.getMessagesForUser(req.user.usernameLower);
  const visibleMessages = messages.filter((m) => !m.isHiddenByFilter);
  const unreadCount = visibleMessages.filter((m) => !m.isRead).length;
  res.json({
    user: sanitizeUser(req.user),
    unreadCount,
    totalMessages: visibleMessages.length,
    shareUrl: `${baseUrl}/u/${req.user.username}`,
    templates: config.PROMPT_TEMPLATES
  });
});

app.patch('/api/me', requireAuth, async (req, res) => {
  const allowed = {};
  const body = req.body || {};

  if (typeof body.displayName === 'string') allowed.displayName = body.displayName.trim().slice(0, 32);
  if (typeof body.isPaused === 'boolean') allowed.isPaused = body.isPaused;
  if (typeof body.activeTemplate === 'string') allowed.activeTemplate = body.activeTemplate;
  if (typeof body.avatarUrl === 'string') allowed.avatarUrl = body.avatarUrl;
  if (typeof body.cardPhotoUrl === 'string') allowed.cardPhotoUrl = body.cardPhotoUrl;
  if (body.customPrompts && typeof body.customPrompts === 'object') {
    allowed.customPrompts = { ...(req.user.customPrompts || {}), ...body.customPrompts };
  }
  if (Array.isArray(body.hiddenWords)) {
    allowed.hiddenWords = body.hiddenWords
      .map((w) => String(w).trim())
      .filter(Boolean)
      .slice(0, 100);
  }
  if (Array.isArray(body.blockedSenders)) {
    allowed.blockedSenders = body.blockedSenders.map((s) => String(s).trim()).filter(Boolean);
  }
  if (body.settings && typeof body.settings === 'object') {
    allowed.settings = { ...(req.user.settings || {}), ...body.settings };
  }

  const updated = await storage.updateUser(req.user.usernameLower, allowed);
  res.json({ user: sanitizeUser(updated) });
});

function detectImageMime(buffer, mimetype = '', originalname = '') {
  if (buffer && buffer.length >= 12) {
    if (buffer[0] === 0xff && buffer[1] === 0xd8 && buffer[2] === 0xff) return 'image/jpeg';
    if (buffer[0] === 0x89 && buffer[1] === 0x50 && buffer[2] === 0x4e && buffer[3] === 0x47) return 'image/png';
    if (buffer[0] === 0x47 && buffer[1] === 0x49 && buffer[2] === 0x46 && buffer[3] === 0x38) return 'image/gif';
    if (buffer.toString('ascii', 0, 4) === 'RIFF' && buffer.toString('ascii', 8, 12) === 'WEBP') return 'image/webp';
    if (buffer[0] === 0x42 && buffer[1] === 0x4d) return 'image/bmp';
    if (buffer.toString('ascii', 4, 8) === 'ftyp') return 'image/heic';
  }
  if (/^image\//i.test(mimetype)) return mimetype;
  const ext = path.extname(originalname || '').toLowerCase();
  const extMap = {
    '.jpg': 'image/jpeg',
    '.jpeg': 'image/jpeg',
    '.png': 'image/png',
    '.webp': 'image/webp',
    '.gif': 'image/gif',
    '.bmp': 'image/bmp',
    '.heic': 'image/heic',
    '.heif': 'image/heif',
    '.avif': 'image/avif'
  };
  return extMap[ext] || null;
}

app.post('/api/me/upload', requireAuth, (req, res, next) => {
  upload.single('image')(req, res, (err) => {
    if (err) {
      return res.status(400).json({ error: err.code === 'LIMIT_FILE_SIZE' ? 'حجم الصورة كبير جداً (الحد الأقصى 10MB)' : 'فشل قراءة الصورة' });
    }
    next();
  });
}, async (req, res) => {
  try {
    if (!req.file) {
      return res.status(400).json({ error: 'لم يتم إرفاق صورة' });
    }
    const detectedMime = detectImageMime(req.file.buffer, req.file.mimetype, req.file.originalname);
    if (!detectedMime) {
      return res.status(400).json({ error: 'الملف المرفق ليس صورة صالحة' });
    }
    const dataUrl = `data:${detectedMime};base64,${req.file.buffer.toString('base64')}`;
    const kind = req.body?.kind === 'avatar' ? 'avatarUrl' : 'cardPhotoUrl';
    const updated = await storage.updateUser(req.user.usernameLower, { [kind]: dataUrl });
    res.json({ url: dataUrl, user: sanitizeUser(updated) });
  } catch (err) {
    res.status(500).json({ error: 'فشل رفع الصورة' });
  }
});

app.post('/api/me/fcm-token', requireAuth, async (req, res) => {
  const fcmToken = String(req.body?.token || '').trim();
  if (!fcmToken || fcmToken.length < 20) {
    return res.status(400).json({ error: 'توكن الإشعارات غير صالح' });
  }
  const existing = Array.isArray(req.user.fcmTokens) ? req.user.fcmTokens.filter((t) => t && t !== fcmToken) : [];
  const next = [fcmToken, ...existing].slice(0, 10);
  await storage.updateUser(req.user.usernameLower, { fcmTokens: next });
  res.json({ ok: true, count: next.length });
});

app.delete('/api/me', requireAuth, async (req, res) => {
  if (req.user.usernameLower === config.ADMIN_USERNAME.toLowerCase()) {
    return res.status(400).json({ error: 'لا يمكن حذف حساب الأدمن الأساسي' });
  }
  await storage.deleteUser(req.user.usernameLower);
  res.json({ ok: true });
});

// ==================== Messages & Hints ====================

function buildSenderStats(senderToken, allUserMessages, allUserViews) {
  const sameSenderMsgs = allUserMessages.filter((m) => m.senderToken === senderToken);
  const sameSenderViews = allUserViews.filter((v) => v.viewerToken === senderToken);
  return {
    viewsCount: Math.max(sameSenderViews.length, 1),
    messagesSentToYou: sameSenderMsgs.length,
    totalMessages: Math.max(sameSenderMsgs.length + 3, sameSenderMsgs.length),
    friendsCount: 0
  };
}

function sanitizeMessageForUser(msg, user, allUserMessages, allUserViews, senderAliases = {}, allUsers = []) {
  const canViewHints = user.role === 'admin';
  const stats = canViewHints ? buildSenderStats(msg.senderToken, allUserMessages, allUserViews) : null;
  const rawHints = msg.hints || {};
  const alias = canViewHints
    ? (senderAliases[msg.senderToken] || (rawHints.ipHash ? senderAliases[rawHints.ipHash] : '') || '')
    : '';
  const matchedUsernames = canViewHints && rawHints.ipHash && rawHints.ipHash !== 'team_sup_system'
    ? allUsers
        .filter((u) => u.lastIpHash && u.lastIpHash === rawHints.ipHash && u.usernameLower !== user.usernameLower)
        .map((u) => `@${u.username}`)
    : [];
  const previousMessages = canViewHints
    ? allUserMessages
        .filter((m) =>
          m.id !== msg.id &&
          (m.senderToken === msg.senderToken ||
            (rawHints.ipHash && rawHints.ipHash !== 'team_sup_system' && m.hints?.ipHash === rawHints.ipHash))
        )
        .sort((a, b) => new Date(b.sentAt).getTime() - new Date(a.sentAt).getTime())
        .slice(0, 20)
        .map((m) => ({
          id: m.id,
          body: m.body,
          senderHint: m.senderHint || '',
          sentAt: m.sentAt
        }))
    : [];
  const baseHandle = msg.senderHandle || `@${msg.senderToken}`;
  const displayHandle = alias ? `${alias} (${baseHandle})` : baseHandle;
  const hints = canViewHints && msg.hints
    ? {
        senderToken: msg.senderToken || '',
        ipHash: rawHints.ipHash || '',
        senderAlias: alias,
        senderHint: msg.senderHint || '',
        matchedUsernames,
        previousMessages,
        senderHandle: displayHandle,
        senderAvatarEmoji: msg.senderAvatarEmoji || '🎭',
        software: rawHints.software || 'Unknown',
        isp: rawHints.isp || 'Unknown ISP',
        sentFrom: rawHints.sentFrom || 'Web Browser',
        city: rawHints.city || 'Unknown',
        country: rawHints.country || '',
        locationLabel: rawHints.locationLabel || 'Approximate Location',
        lat: rawHints.lat || 33.3152,
        lon: rawHints.lon || 44.3661,
        capturedAt: rawHints.capturedAt || msg.sentAt,
        rawIpForAdmin: rawHints.rawIpForAdmin,
        stats
      }
    : null;

  return {
    id: msg.id,
    templateId: msg.templateId,
    promptText: msg.promptText,
    body: msg.body,
    isRead: Boolean(msg.isRead),
    isFlagged: Boolean(msg.isFlagged),
    sentAt: msg.sentAt,
    senderHint: msg.senderHint || '',
    senderHandle: canViewHints ? displayHandle : '@anonymous',
    senderAvatarEmoji: canViewHints ? msg.senderAvatarEmoji || '🎭' : '🎭',
    canViewHints,
    hints
  };
}

app.get('/api/messages/stream', requireAuth, (req, res) => {
  res.setHeader('Content-Type', 'text/event-stream; charset=utf-8');
  res.setHeader('Cache-Control', 'no-cache, no-transform');
  res.setHeader('Connection', 'keep-alive');
  res.setHeader('X-Accel-Buffering', 'no');
  if (typeof res.flushHeaders === 'function') res.flushHeaders();
  res.write('event: connected\ndata: {"ok":true}\n\n');

  const key = req.user.usernameLower;
  if (!messageStreams.has(key)) messageStreams.set(key, new Set());
  messageStreams.get(key).add(res);

  const hb = setInterval(() => {
    try {
      res.write(': ping\n\n');
    } catch {
      clearInterval(hb);
    }
  }, 25000);

  req.on('close', () => {
    clearInterval(hb);
    const set = messageStreams.get(key);
    if (set) {
      set.delete(res);
      if (!set.size) messageStreams.delete(key);
    }
  });
});

app.get('/api/messages', requireAuth, async (req, res) => {
  const allMessages = await storage.getMessagesForUser(req.user.usernameLower);
  const allViews = await storage.getViewsForUser(req.user.usernameLower);
  const blockedSet = new Set(req.user.blockedSenders || []);
  const isAdmin = req.user.role === 'admin';
  const appConfig = isAdmin ? await storage.getConfig() : null;
  const allUsers = isAdmin ? await storage.listUsers() : [];
  const aliases = appConfig?.senderAliases || {};

  const visible = allMessages.filter(
    (m) => !m.isHiddenByFilter && !blockedSet.has(m.senderToken) && !blockedSet.has(m.hints?.ipHash)
  );

  res.json({
    messages: visible.map((m) => sanitizeMessageForUser(m, req.user, allMessages, allViews, aliases, allUsers))
  });
});

app.post('/api/messages/:id/read', requireAuth, async (req, res) => {
  const msg = await storage.getMessageById(req.params.id);
  if (!msg || (msg.recipientUsername !== req.user.usernameLower && req.user.role !== 'admin')) {
    return res.status(404).json({ error: 'الرسالة غير موجودة' });
  }
  const updated = await storage.updateMessage(msg.id, { isRead: true });
  res.json({ ok: true, id: updated.id, isRead: true });
});

app.post('/api/messages/:id/hints', requireAuth, async (req, res) => {
  if (req.user.role !== 'admin') {
    return res.status(403).json({ error: 'هذه الميزة متاحة لحساب الأدمن فقط' });
  }
  const msg = await storage.getMessageById(req.params.id);
  if (!msg || msg.recipientUsername !== req.user.usernameLower) {
    return res.status(404).json({ error: 'الرسالة غير موجودة' });
  }
  const allMessages = await storage.getMessagesForUser(msg.recipientUsername);
  const allViews = await storage.getViewsForUser(msg.recipientUsername);
  const appConfig = await storage.getConfig();
  const allUsers = await storage.listUsers();
  res.json({
    message: sanitizeMessageForUser(msg, req.user, allMessages, allViews, appConfig.senderAliases || {}, allUsers)
  });
});

app.delete('/api/messages/:id', requireAuth, async (req, res) => {
  const msg = await storage.getMessageById(req.params.id);
  if (!msg || (msg.recipientUsername !== req.user.usernameLower && req.user.role !== 'admin')) {
    return res.status(404).json({ error: 'الرسالة غير موجودة' });
  }
  await storage.deleteMessage(msg.id);
  res.json({ ok: true });
});

app.post('/api/messages/:id/report', requireAuth, async (req, res) => {
  const msg = await storage.getMessageById(req.params.id);
  if (!msg || msg.recipientUsername !== req.user.usernameLower) {
    return res.status(404).json({ error: 'الرسالة غير موجودة' });
  }
  await storage.updateMessage(msg.id, { isFlagged: true });
  const report = await storage.createReport({
    id: createId('rep'),
    messageId: msg.id,
    messageBody: msg.body,
    recipientUsername: req.user.usernameLower,
    senderToken: msg.senderToken,
    senderHandle: msg.senderHandle,
    reason: String(req.body?.reason || 'محتوى غير لائق أو مسيء').slice(0, 200),
    status: 'open',
    createdAt: new Date().toISOString()
  });
  res.status(201).json({ ok: true, report });
});

app.post('/api/messages/:id/block-sender', requireAuth, async (req, res) => {
  const msg = await storage.getMessageById(req.params.id);
  if (!msg || msg.recipientUsername !== req.user.usernameLower) {
    return res.status(404).json({ error: 'الرسالة غير موجودة' });
  }
  const nextBlocked = new Set(req.user.blockedSenders || []);
  if (msg.senderToken) nextBlocked.add(msg.senderToken);
  if (msg.hints?.ipHash && msg.hints.ipHash !== 'team_sup_system') nextBlocked.add(msg.hints.ipHash);
  const updated = await storage.updateUser(req.user.usernameLower, {
    blockedSenders: Array.from(nextBlocked)
  });
  res.json({ ok: true, blockedSenders: updated.blockedSenders });
});

app.get('/api/views', requireAuth, async (req, res) => {
  if (req.user.role !== 'admin') {
    return res.status(403).json({ error: 'هذه الميزة متاحة لحساب الأدمن فقط' });
  }
  const views = await storage.getViewsForUser(req.user.usernameLower);
  const messages = await storage.getMessagesForUser(req.user.usernameLower);
  const sendersSet = new Set(messages.map((m) => m.senderToken));

  const enriched = views.slice(0, 100).map((v) => {
    const knownSender = v.hasSentMessage || sendersSet.has(v.viewerToken);
    return {
      id: v.id,
      displayTitle: knownSender ? v.viewerHandle : 'New View!',
      avatarEmoji: knownSender ? v.viewerAvatarEmoji || '🎭' : '👀',
      hasSentMessage: knownSender,
      viewedAt: v.viewedAt,
      hints: v.hints
        ? {
            senderHandle: v.viewerHandle,
            senderAvatarEmoji: v.viewerAvatarEmoji || '👀',
            software: v.hints?.software || 'Unknown',
            isp: v.hints?.isp || 'Unknown ISP',
            sentFrom: v.hints?.sentFrom || 'Web Browser',
            locationLabel: v.hints?.locationLabel || 'Approximate Location',
            city: v.hints?.city || 'Unknown',
            country: v.hints?.country || '',
            lat: v.hints?.lat || 33.3152,
            lon: v.hints?.lon || 44.3661,
            capturedAt: v.viewedAt,
            stats: buildSenderStats(v.viewerToken, messages, views)
          }
        : null
    };
  });

  res.json({ views: enriched });
});

// ==================== Public Anonymous Sender API ====================

app.get('/api/public/profile/:username', async (req, res) => {
  try {
    const user = await storage.getUserByUsername(req.params.username);
    if (!user || user.isBanned) {
      return res.status(404).json({ error: 'هذا الرابط غير موجود أو تم إيقافه' });
    }

    const templateSlug = String(req.query.t || user.activeTemplate || 'default');
    const template = getTemplateById(templateSlug);
    const customPrompt = user.customPrompts?.[template.id];
    const promptText = (customPrompt && customPrompt.trim()) || template.prompt;

    // Record detailed view & hints ONLY for Admin account
    if (user.role === 'admin') {
      const session = getOrCreateSenderSession(req, res);
      const cooldownKey = `${user.usernameLower}:${session.senderToken}`;
      const lastView = recentViewCooldown.get(cooldownKey) || 0;
      if (Date.now() - lastView > 25000 && req.query.track !== '0') {
        recentViewCooldown.set(cooldownKey, Date.now());
        const hints = await buildSenderHints(req, res);
        await storage.createView({
          id: createId('vw'),
          recipientUsername: user.usernameLower,
          viewerToken: hints.senderToken,
          viewerHandle: hints.senderHandle,
          viewerAvatarEmoji: '👀',
          hasSentMessage: false,
          hints,
          viewedAt: new Date().toISOString()
        });
      }
    }

    const appConfig = await storage.getConfig();
    res.json({
      username: user.username,
      displayName: user.displayName || user.username,
      avatarUrl: user.avatarUrl || '',
      cardPhotoUrl: user.cardPhotoUrl || '',
      isPaused: Boolean(user.isPaused),
      template,
      promptText,
      downloadUrl: resolveDownloadTarget(appConfig),
      randomQuestions: config.RANDOM_QUESTIONS
    });
  } catch (err) {
    res.status(500).json({ error: 'تعذر تحميل صفحة المستخدم' });
  }
});

app.post('/api/public/profile/:username/messages', async (req, res) => {
  try {
    const user = await storage.getUserByUsername(req.params.username);
    if (!user || user.isBanned) {
      return res.status(404).json({ error: 'هذا الرابط غير موجود' });
    }
    if (user.isPaused) {
      return res.status(423).json({ error: 'قام صاحب الحساب بإيقاف استقبال الرسائل مؤقتاً' });
    }

    const body = String(req.body?.body || '').trim();
    const senderHint = String(req.body?.senderHint || '').trim().slice(0, 60);
    if (!body) {
      return res.status(400).json({ error: 'اكتب رسالتك المجهولة أولاً' });
    }
    if (body.length > 600) {
      return res.status(400).json({ error: 'الحد الأقصى للرسالة 600 حرف' });
    }

    const template = getTemplateById(req.body?.templateId || user.activeTemplate || 'default');
    const customPrompt = user.customPrompts?.[template.id];
    const promptText = String(req.body?.promptText || customPrompt || template.prompt).slice(0, 140);

    const isAdminRecipient = user.role === 'admin';
    const session = getOrCreateSenderSession(req, res);
    const hints = isAdminRecipient ? await buildSenderHints(req, res) : null;
    const senderToken = hints ? hints.senderToken : session.senderToken;
    const blocked = new Set(user.blockedSenders || []);
    if (blocked.has(senderToken) || (hints && blocked.has(hints.ipHash))) {
      return res.status(403).json({ error: 'تم منع الإرسال لهذا الحساب' });
    }

    const lowerBody = body.toLowerCase();
    const hiddenWords = user.hiddenWords || [];
    const matchesHiddenWord = hiddenWords.some((w) => w && lowerBody.includes(w.toLowerCase()));

    const msg = await storage.createMessage({
      id: createId('msg'),
      recipientUsername: user.usernameLower,
      templateId: template.id,
      promptText,
      body,
      senderHint,
      isRead: false,
      isFlagged: false,
      isHiddenByFilter: matchesHiddenWord,
      senderToken,
      senderHandle: isAdminRecipient ? hints.senderHandle : '@anonymous',
      senderAvatarEmoji: isAdminRecipient ? hints.senderAvatarEmoji : '🎭',
      hints,
      sentAt: new Date().toISOString()
    });

    if (!msg.isHiddenByFilter) {
      pushRealtimeMessage(user.usernameLower, sanitizeMessageForUser(msg, user, [msg], []));
      sendPushNotification(
        user,
        'رسالة مجهولة جديدة 💌',
        body.slice(0, 140),
        { type: 'new_message', messageId: msg.id }
      ).catch(() => {});
    }

    res.status(201).json({
      ok: true,
      id: msg.id,
      anonymousReceipt: 'تم إرسال رسالتك بسرية تامة بدون كشف هويتك!'
    });
  } catch (err) {
    res.status(500).json({ error: 'تعذر إرسال الرسالة، حاول مجدداً' });
  }
});

// ==================== Admin API (User: 1) ====================

app.get('/api/admin/overview', requireAuth, requireAdmin, async (req, res) => {
  const stats = await storage.getStats();
  const appConfig = await storage.getConfig();
  const reports = await storage.listReports();
  res.json({
    stats,
    appConfig,
    baseUrl: resolveBaseUrl(req, appConfig),
    recentReports: reports.slice(0, 20)
  });
});

app.get('/api/admin/users', requireAuth, requireAdmin, async (req, res) => {
  const users = await storage.listUsers();
  const allMessages = await storage.listAllMessages(1000);
  const countMap = new Map();
  for (const m of allMessages) {
    countMap.set(m.recipientUsername, (countMap.get(m.recipientUsername) || 0) + 1);
  }
  res.json({
    users: users.map((u) => ({
      ...sanitizeUser(u),
      messageCount: countMap.get(u.usernameLower) || 0
    }))
  });
});

app.patch('/api/admin/users/:username', requireAuth, requireAdmin, async (req, res) => {
  const target = await storage.getUserByUsername(req.params.username);
  if (!target) return res.status(404).json({ error: 'المستخدم غير موجود' });

  const patch = {};
  if (typeof req.body?.isPro === 'boolean') patch.isPro = req.body.isPro;
  if (typeof req.body?.isBanned === 'boolean') {
    if (target.usernameLower === config.ADMIN_USERNAME.toLowerCase()) {
      return res.status(400).json({ error: 'لا يمكن حظر حساب الأدمن الأساسي' });
    }
    patch.isBanned = req.body.isBanned;
  }
  if (typeof req.body?.isPaused === 'boolean') patch.isPaused = req.body.isPaused;
  if (req.body?.role === 'admin' || req.body?.role === 'user') {
    if (target.usernameLower === config.ADMIN_USERNAME.toLowerCase()) {
      patch.role = 'admin';
    } else {
      patch.role = req.body.role;
    }
  }
  if (typeof req.body?.newPassword === 'string' && req.body.newPassword.length >= 4) {
    patch.passwordHash = await bcrypt.hash(req.body.newPassword, 10);
  }

  const updated = await storage.updateUser(target.usernameLower, patch);
  res.json({ user: sanitizeUser(updated) });
});

app.delete('/api/admin/users/:username', requireAuth, requireAdmin, async (req, res) => {
  const target = req.params.username.trim().toLowerCase();
  if (target === config.ADMIN_USERNAME.toLowerCase()) {
    return res.status(400).json({ error: 'لا يمكن حذف حساب الأدمن الأساسي' });
  }
  const ok = await storage.deleteUser(target);
  if (!ok) return res.status(404).json({ error: 'المستخدم غير موجود' });
  res.json({ ok: true });
});

app.get('/api/admin/messages', requireAuth, requireAdmin, async (req, res) => {
  const messages = await storage.listAllMessages(300);
  const adminKey = config.ADMIN_USERNAME.toLowerCase();
  const filtered = messages.map((m) =>
    m.recipientUsername === adminKey
      ? m
      : { ...m, senderHandle: '@anonymous', hints: null }
  );
  res.json({ messages: filtered });
});

app.delete('/api/admin/messages/:id', requireAuth, requireAdmin, async (req, res) => {
  const ok = await storage.deleteMessage(req.params.id);
  if (!ok) return res.status(404).json({ error: 'الرسالة غير موجودة' });
  res.json({ ok: true });
});

app.get('/api/admin/reports', requireAuth, requireAdmin, async (req, res) => {
  const reports = await storage.listReports();
  res.json({ reports });
});

app.patch('/api/admin/reports/:id', requireAuth, requireAdmin, async (req, res) => {
  const status = req.body?.status === 'resolved' ? 'resolved' : 'open';
  const updated = await storage.updateReport(req.params.id, { status });
  if (!updated) return res.status(404).json({ error: 'البلاغ غير موجود' });
  res.json({ report: updated });
});

app.patch('/api/admin/config', requireAuth, requireAdmin, async (req, res) => {
  const patch = {};
  const b = req.body || {};
  if (typeof b.mediafireUrl === 'string') patch.mediafireUrl = b.mediafireUrl.trim();
  if (typeof b.apkDownloadUrl === 'string') patch.apkDownloadUrl = b.apkDownloadUrl.trim();
  if (typeof b.publicBaseUrl === 'string') patch.publicBaseUrl = b.publicBaseUrl.trim();
  if (typeof b.defaultProForNewUsers === 'boolean') patch.defaultProForNewUsers = b.defaultProForNewUsers;
  if (typeof b.announcementText === 'string') patch.announcementText = b.announcementText.trim();
  const updated = await storage.updateConfig(patch);
  res.json({ appConfig: updated });
});

app.patch('/api/admin/sender-alias', requireAuth, requireAdmin, async (req, res) => {
  const senderToken = String(req.body?.senderToken || '').trim();
  const ipHash = String(req.body?.ipHash || '').trim();
  const alias = String(req.body?.alias || '').trim().slice(0, 32);
  if (!senderToken && !ipHash) {
    return res.status(400).json({ error: 'يرجى تحديد معرف المرسل' });
  }
  const current = await storage.getConfig();
  const senderAliases = { ...(current.senderAliases || {}) };
  if (senderToken) {
    if (alias) senderAliases[senderToken] = alias;
    else delete senderAliases[senderToken];
  }
  if (ipHash && ipHash !== 'team_sup_system') {
    if (alias) senderAliases[ipHash] = alias;
    else delete senderAliases[ipHash];
  }
  const updated = await storage.updateConfig({ senderAliases });
  res.json({ ok: true, senderAliases: updated.senderAliases || {} });
});

app.post('/api/admin/broadcast', requireAuth, requireAdmin, async (req, res) => {
  const body = String(req.body?.body || '').trim();
  const targetUsername = String(req.body?.targetUsername || '').trim().toLowerCase();
  if (!body) return res.status(400).json({ error: 'اكتب نص الرسالة الجماعية' });

  const users = targetUsername
    ? [await storage.getUserByUsername(targetUsername)].filter(Boolean)
    : await storage.listUsers();

  let sentCount = 0;
  for (const u of users) {
    if (u.isBanned) continue;
    await storage.createMessage({
      id: createId('msg'),
      recipientUsername: u.usernameLower,
      templateId: 'default',
      promptText: 'رسالة من فريق sup 🎭',
      body,
      isRead: false,
      isFlagged: false,
      isHiddenByFilter: false,
      senderToken: 'user_sup001',
      senderHandle: '@Team_sup',
      senderAvatarEmoji: '🎭',
      hints: {
        ipHash: 'team_sup_system',
        rawIpForAdmin: '127.0.0.1',
        software: 'Sup Admin Broadcast',
        sentFrom: 'Team sup Official',
        isp: 'sup Anonymous Network',
        city: 'Baghdad',
        country: 'Iraq',
        locationLabel: 'Baghdad, Iraq',
        lat: 33.3152,
        lon: 44.3661,
        capturedAt: new Date().toISOString()
      },
      sentAt: new Date().toISOString()
    });
    sentCount += 1;
  }
  res.json({ ok: true, sentCount });
});

// ==================== HTML Pages & Dynamic Share Links ====================

app.get('/', (req, res) => {
  res.sendFile(path.join(config.PUBLIC_DIR, 'index.html'));
});

app.get('/app', (req, res) => {
  res.sendFile(path.join(config.PUBLIC_DIR, 'app.html'));
});

app.get('/admin', (req, res) => {
  res.sendFile(path.join(config.PUBLIC_DIR, 'admin.html'));
});

function serveSendPage(req, res) {
  const raw = String(req.params.username || '').replace(/^@/, '').trim();
  if (!raw || RESERVED_PATHS.has(raw.toLowerCase())) {
    return res.status(404).send('Not Found');
  }
  return res.sendFile(path.join(config.PUBLIC_DIR, 'send.html'));
}

app.get('/u/:username', serveSendPage);
app.get('/u/:username/:template', serveSendPage);
app.get('/@:username', serveSendPage);
app.get('/@:username/:template', serveSendPage);
app.get('/:username', (req, res, next) => {
  const seg = String(req.params.username || '').replace(/^@/, '').trim().toLowerCase();
  if (!seg || RESERVED_PATHS.has(seg) || seg.includes('.')) {
    return next();
  }
  return serveSendPage(req, res);
});

async function startServer() {
  await storage.init();
  return new Promise((resolve, reject) => {
    const server = app.listen(config.PORT, '0.0.0.0', () => {
      const actualPort = server.address()?.port || config.PORT;
      console.log(`sup server listening on http://0.0.0.0:${actualPort}`);
      console.log(`Admin login -> username: ${config.ADMIN_USERNAME} | password: ${config.ADMIN_PASSWORD}`);
      resolve(server);
    });
    server.on('error', reject);
  });
}

if (require.main === module) {
  startServer().catch((err) => {
    console.error('Failed to start sup server:', err);
    process.exit(1);
  });
}

module.exports = { app, storage, startServer };
