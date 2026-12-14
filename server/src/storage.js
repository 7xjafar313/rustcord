const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const bcrypt = require('bcryptjs');
const config = require('./config');

function createId(prefix = 'id') {
  return `${prefix}_${Date.now().toString(36)}_${crypto.randomBytes(4).toString('hex')}`;
}

function defaultState() {
  return {
    appConfig: {
      appName: 'sup',
      apkDownloadUrl: '/downloads/sup.apk',
      mediafireUrl: '',
      publicBaseUrl: '',
      defaultProForNewUsers: false,
      announcementText: 'أرسل رسائلك بسرية تامة 100% عبر sup'
    },
    users: {},
    messages: [],
    views: [],
    reports: []
  };
}

function parseFirebaseCreds() {
  if (process.env.SUP_DISABLE_FIREBASE === '1' || process.env.NODE_ENV === 'test') {
    return null;
  }
  const rawEnv = process.env.FIREBASE_SERVICE_ACCOUNT;
  if (rawEnv && rawEnv.trim()) {
    try {
      const trimmed = rawEnv.trim();
      if (trimmed.startsWith('{')) return JSON.parse(trimmed);
      return JSON.parse(Buffer.from(trimmed, 'base64').toString('utf8'));
    } catch (err) {
      console.warn('[storage] Invalid FIREBASE_SERVICE_ACCOUNT env JSON:', err.message);
    }
  }
  const localFile = path.join(__dirname, '..', 'firebase-service-account.json');
  if (fs.existsSync(localFile)) {
    try {
      return JSON.parse(fs.readFileSync(localFile, 'utf8'));
    } catch (err) {
      console.warn('[storage] Invalid firebase-service-account.json:', err.message);
    }
  }
  return null;
}

class StorageManager {
  constructor() {
    this.mode = 'local';
    this.dbFile = path.join(config.DATA_DIR, 'db.json');
    this.state = defaultState();
    this.writeQueue = Promise.resolve();
    this.firestore = null;
    this.messaging = null;
    this._cache = {
      config: null,
      users: new Map(),
      allUsersLoaded: false,
      messagesByUser: new Map(),
      allMessages: null,
      viewsByUser: new Map(),
      totalViewsCount: null,
      reports: null
    };
  }

  async init() {
    fs.mkdirSync(config.DATA_DIR, { recursive: true });
    fs.mkdirSync(config.UPLOAD_DIR, { recursive: true });

    const fbCreds = parseFirebaseCreds();
    if (fbCreds) {
      try {
        const admin = require('firebase-admin');
        if (!admin.apps.length) {
          admin.initializeApp({
            credential: admin.credential.cert(fbCreds)
          });
        }
        this.firestore = admin.firestore();
        this.messaging = admin.messaging();
        this.mode = 'firebase';
        console.log('[storage] Connected to Firebase Firestore (Cloud Mode)');
      } catch (err) {
        console.warn('[storage] Firebase init failed, falling back to local storage:', err.message);
        this.mode = 'local';
      }
    }

    if (this.mode === 'local') {
      if (fs.existsSync(this.dbFile)) {
        try {
          const loaded = JSON.parse(fs.readFileSync(this.dbFile, 'utf8'));
          this.state = {
            ...defaultState(),
            ...loaded,
            appConfig: { ...defaultState().appConfig, ...(loaded.appConfig || {}) },
            users: loaded.users || {},
            messages: Array.isArray(loaded.messages) ? loaded.messages : [],
            views: Array.isArray(loaded.views) ? loaded.views : [],
            reports: Array.isArray(loaded.reports) ? loaded.reports : []
          };
        } catch (err) {
          console.warn('[storage] Could not parse db.json, resetting clean state:', err.message);
          this.state = defaultState();
        }
      }
      await this._saveLocal();
      console.log(`[storage] Using local persistent store at ${this.dbFile}`);
    } else {
      await this._ensureFirebaseConfig();
    }

    await this._ensureAdminAccount();
  }

  async _saveLocal() {
    this.writeQueue = this.writeQueue.then(async () => {
      const tmp = `${this.dbFile}.tmp`;
      await fs.promises.writeFile(tmp, JSON.stringify(this.state, null, 2), 'utf8');
      await fs.promises.rename(tmp, this.dbFile);
    });
    return this.writeQueue;
  }

  async _ensureFirebaseConfig() {
    const ref = this.firestore.collection('sup_meta').doc('appConfig');
    const snap = await ref.get();
    if (!snap.exists) {
      const def = defaultState().appConfig;
      await ref.set(def);
      this._cache.config = { ...def };
    } else {
      this._cache.config = { ...defaultState().appConfig, ...(snap.data() || {}) };
    }
  }

  async _ensureAdminAccount() {
    const adminKey = config.ADMIN_USERNAME.toLowerCase();
    const existing = await this.getUserByUsername(adminKey);
    if (!existing) {
      const hash = await bcrypt.hash(config.ADMIN_PASSWORD, 10);
      await this.createUser({
        id: createId('usr'),
        username: config.ADMIN_USERNAME,
        usernameLower: adminKey,
        displayName: 'Admin',
        passwordHash: hash,
        role: 'admin',
        isPro: true,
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
        createdAt: new Date().toISOString()
      });
      await this._seedWelcomeMessages(config.ADMIN_USERNAME);
      console.log(`[auth] Seeded Admin account (username: "${config.ADMIN_USERNAME}")`);
    } else if (existing.role !== 'admin') {
      await this.updateUser(adminKey, { role: 'admin', isPro: true });
    }
  }

  async _seedWelcomeMessages(username) {
    const now = Date.now();
    const samples = [
      {
        id: createId('msg'),
        recipientUsername: username.toLowerCase(),
        templateId: 'default',
        promptText: 'أرسل لي رسائل دون الكشف عن هويتك!',
        body: 'أهلاً بك في تطبيق sup! شارك رابطك على إنستغرام أو تيك توك وابدأ باستقبال الرسائل المجهولة 🔥',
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
          capturedAt: new Date(now - 1000 * 60 * 15).toISOString()
        },
        sentAt: new Date(now - 1000 * 60 * 15).toISOString()
      },
      {
        id: createId('msg'),
        recipientUsername: username.toLowerCase(),
        templateId: 'default',
        promptText: 'أرسل لي رسائل دون الكشف عن هويتك!',
        body: 'صراحة ذوقك وتطبيقك الجديد مرتب كلش، محد رح يعرف منو دز الرسالة 😎🕶️',
        isRead: false,
        isFlagged: false,
        isHiddenByFilter: false,
        senderToken: 'user_4f136c',
        senderHandle: '@user_4f136c',
        senderAvatarEmoji: '🏈',
        hints: {
          ipHash: 'demo_hash_4f136c',
          rawIpForAdmin: '127.0.0.1',
          software: 'Android 14',
          sentFrom: 'Web Browser',
          isp: 'Earthlink Telecommunications',
          city: 'Basra',
          country: 'Iraq',
          locationLabel: 'Basra, Iraq',
          lat: 30.5085,
          lon: 47.7804,
          capturedAt: new Date(now - 1000 * 60 * 65).toISOString()
        },
        sentAt: new Date(now - 1000 * 60 * 65).toISOString()
      }
    ];
    for (const msg of samples) {
      await this.createMessage(msg);
    }
    await this.createView({
      id: createId('vw'),
      recipientUsername: username.toLowerCase(),
      viewerToken: 'user_4f136c',
      viewerHandle: '@user_4f136c',
      viewerAvatarEmoji: '🏈',
      hasSentMessage: true,
      hints: samples[1].hints,
      viewedAt: new Date(now - 1000 * 60 * 66).toISOString()
    });
    await this.createView({
      id: createId('vw'),
      recipientUsername: username.toLowerCase(),
      viewerToken: 'user_a82c91',
      viewerHandle: '@user_a82c91',
      viewerAvatarEmoji: '👀',
      hasSentMessage: false,
      hints: {
        ...samples[1].hints,
        city: 'Baghdad',
        locationLabel: 'Baghdad, Iraq',
        lat: 33.3152,
        lon: 44.3661
      },
      viewedAt: new Date(now - 1000 * 60 * 5).toISOString()
    });
  }

  async getConfig() {
    if (this.mode === 'firebase') {
      if (this._cache.config) return { ...this._cache.config };
      const snap = await this.firestore.collection('sup_meta').doc('appConfig').get();
      this._cache.config = { ...defaultState().appConfig, ...(snap.data() || {}) };
      return { ...this._cache.config };
    }
    return { ...this.state.appConfig };
  }

  async updateConfig(patch) {
    if (this.mode === 'firebase') {
      const ref = this.firestore.collection('sup_meta').doc('appConfig');
      await ref.set(patch, { merge: true });
      const base = this._cache.config || defaultState().appConfig;
      this._cache.config = { ...base, ...patch };
      return { ...this._cache.config };
    }
    this.state.appConfig = { ...this.state.appConfig, ...patch };
    await this._saveLocal();
    return { ...this.state.appConfig };
  }

  async getUserByUsername(username) {
    if (!username) return null;
    const key = String(username).trim().toLowerCase();
    if (this.mode === 'firebase') {
      if (this._cache.users.has(key)) {
        const cached = this._cache.users.get(key);
        return cached ? { ...cached } : null;
      }
      if (this._cache.allUsersLoaded) return null;
      const snap = await this.firestore.collection('sup_users').doc(key).get();
      const data = snap.exists ? snap.data() : null;
      this._cache.users.set(key, data);
      return data ? { ...data } : null;
    }
    return this.state.users[key] || null;
  }

  async listUsers() {
    if (this.mode === 'firebase') {
      if (!this._cache.allUsersLoaded) {
        const snap = await this.firestore.collection('sup_users').get();
        this._cache.users.clear();
        snap.docs.forEach((d) => {
          const u = d.data();
          this._cache.users.set(u.usernameLower || d.id, u);
        });
        this._cache.allUsersLoaded = true;
      }
      return Array.from(this._cache.users.values())
        .filter(Boolean)
        .map((u) => ({ ...u }))
        .sort((a, b) => (b.createdAt || '').localeCompare(a.createdAt || ''));
    }
    return Object.values(this.state.users).sort((a, b) => (b.createdAt || '').localeCompare(a.createdAt || ''));
  }

  async createUser(user) {
    const key = user.usernameLower || user.username.toLowerCase();
    const doc = { ...user, usernameLower: key };
    if (this.mode === 'firebase') {
      await this.firestore.collection('sup_users').doc(key).set(doc);
      this._cache.users.set(key, doc);
      return { ...doc };
    }
    this.state.users[key] = doc;
    await this._saveLocal();
    return doc;
  }

  async updateUser(username, patch) {
    const key = String(username).trim().toLowerCase();
    if (this.mode === 'firebase') {
      const existing = await this.getUserByUsername(key);
      if (!existing) return null;
      const ref = this.firestore.collection('sup_users').doc(key);
      await ref.set(patch, { merge: true });
      const updated = { ...existing, ...patch };
      this._cache.users.set(key, updated);
      return { ...updated };
    }
    if (!this.state.users[key]) return null;
    this.state.users[key] = { ...this.state.users[key], ...patch };
    await this._saveLocal();
    return this.state.users[key];
  }

  async deleteUser(username) {
    const key = String(username).trim().toLowerCase();
    if (this.mode === 'firebase') {
      await this.firestore.collection('sup_users').doc(key).delete();
      this._cache.users.delete(key);
      this._cache.messagesByUser.delete(key);
      this._cache.viewsByUser.delete(key);
      this._cache.allMessages = null;
      this._cache.totalViewsCount = null;
      const msgs = await this.firestore.collection('sup_messages').where('recipientUsername', '==', key).get();
      const batch = this.firestore.batch();
      msgs.docs.forEach((d) => batch.delete(d.ref));
      const views = await this.firestore.collection('sup_views').where('recipientUsername', '==', key).get();
      views.docs.forEach((d) => batch.delete(d.ref));
      await batch.commit();
      return true;
    }
    if (!this.state.users[key]) return false;
    delete this.state.users[key];
    this.state.messages = this.state.messages.filter((m) => m.recipientUsername !== key);
    this.state.views = this.state.views.filter((v) => v.recipientUsername !== key);
    await this._saveLocal();
    return true;
  }

  async createMessage(msg) {
    const doc = { ...msg, id: msg.id || createId('msg') };
    if (this.mode === 'firebase') {
      await this.firestore.collection('sup_messages').doc(doc.id).set(doc);
      const rKey = (doc.recipientUsername || '').toLowerCase();
      if (this._cache.messagesByUser.has(rKey)) {
        this._cache.messagesByUser.get(rKey).unshift(doc);
      }
      if (this._cache.allMessages) {
        this._cache.allMessages.unshift(doc);
      }
      return doc;
    }
    this.state.messages.unshift(doc);
    await this._saveLocal();
    return doc;
  }

  async getMessagesForUser(username) {
    const key = String(username).trim().toLowerCase();
    if (this.mode === 'firebase') {
      if (this._cache.messagesByUser.has(key)) {
        return [...this._cache.messagesByUser.get(key)];
      }
      const snap = await this.firestore.collection('sup_messages').where('recipientUsername', '==', key).get();
      const list = snap.docs.map((d) => d.data()).sort((a, b) => (b.sentAt || '').localeCompare(a.sentAt || ''));
      this._cache.messagesByUser.set(key, list);
      return [...list];
    }
    return this.state.messages
      .filter((m) => m.recipientUsername === key)
      .sort((a, b) => (b.sentAt || '').localeCompare(a.sentAt || ''));
  }

  async getMessageById(id) {
    if (this.mode === 'firebase') {
      for (const list of this._cache.messagesByUser.values()) {
        const hit = list.find((m) => m.id === id);
        if (hit) return { ...hit };
      }
      const snap = await this.firestore.collection('sup_messages').doc(id).get();
      return snap.exists ? snap.data() : null;
    }
    return this.state.messages.find((m) => m.id === id) || null;
  }

  async updateMessage(id, patch) {
    if (this.mode === 'firebase') {
      const existing = await this.getMessageById(id);
      if (!existing) return null;
      const ref = this.firestore.collection('sup_messages').doc(id);
      await ref.set(patch, { merge: true });
      const updated = { ...existing, ...patch };
      const rKey = (updated.recipientUsername || '').toLowerCase();
      if (this._cache.messagesByUser.has(rKey)) {
        const list = this._cache.messagesByUser.get(rKey);
        const idx = list.findIndex((m) => m.id === id);
        if (idx !== -1) list[idx] = updated;
      }
      if (this._cache.allMessages) {
        const idx = this._cache.allMessages.findIndex((m) => m.id === id);
        if (idx !== -1) this._cache.allMessages[idx] = updated;
      }
      return updated;
    }
    const idx = this.state.messages.findIndex((m) => m.id === id);
    if (idx === -1) return null;
    this.state.messages[idx] = { ...this.state.messages[idx], ...patch };
    await this._saveLocal();
    return this.state.messages[idx];
  }

  async deleteMessage(id) {
    if (this.mode === 'firebase') {
      await this.firestore.collection('sup_messages').doc(id).delete();
      for (const [k, list] of this._cache.messagesByUser.entries()) {
        const filtered = list.filter((m) => m.id !== id);
        if (filtered.length !== list.length) this._cache.messagesByUser.set(k, filtered);
      }
      if (this._cache.allMessages) {
        this._cache.allMessages = this._cache.allMessages.filter((m) => m.id !== id);
      }
      return true;
    }
    const before = this.state.messages.length;
    this.state.messages = this.state.messages.filter((m) => m.id !== id);
    if (this.state.messages.length !== before) {
      await this._saveLocal();
      return true;
    }
    return false;
  }

  async listAllMessages(limit = 200) {
    if (this.mode === 'firebase') {
      if (!this._cache.allMessages) {
        const snap = await this.firestore.collection('sup_messages').orderBy('sentAt', 'desc').limit(limit).get();
        this._cache.allMessages = snap.docs.map((d) => d.data());
      }
      return this._cache.allMessages.slice(0, limit);
    }
    return [...this.state.messages]
      .sort((a, b) => (b.sentAt || '').localeCompare(a.sentAt || ''))
      .slice(0, limit);
  }

  async createView(view) {
    const doc = { ...view, id: view.id || createId('vw') };
    if (this.mode === 'firebase') {
      await this.firestore.collection('sup_views').doc(doc.id).set(doc);
      const rKey = (doc.recipientUsername || '').toLowerCase();
      if (this._cache.viewsByUser.has(rKey)) {
        this._cache.viewsByUser.get(rKey).unshift(doc);
      }
      if (this._cache.totalViewsCount !== null) this._cache.totalViewsCount += 1;
      return doc;
    }
    this.state.views.unshift(doc);
    // keep recent 1500 views locally
    if (this.state.views.length > 1500) this.state.views = this.state.views.slice(0, 1500);
    await this._saveLocal();
    return doc;
  }

  async getViewsForUser(username) {
    const key = String(username).trim().toLowerCase();
    if (this.mode === 'firebase') {
      if (this._cache.viewsByUser.has(key)) {
        return [...this._cache.viewsByUser.get(key)];
      }
      const snap = await this.firestore.collection('sup_views').where('recipientUsername', '==', key).get();
      const list = snap.docs.map((d) => d.data()).sort((a, b) => (b.viewedAt || '').localeCompare(a.viewedAt || ''));
      this._cache.viewsByUser.set(key, list);
      return [...list];
    }
    return this.state.views
      .filter((v) => v.recipientUsername === key)
      .sort((a, b) => (b.viewedAt || '').localeCompare(a.viewedAt || ''));
  }

  async createReport(report) {
    const doc = { ...report, id: report.id || createId('rep') };
    if (this.mode === 'firebase') {
      await this.firestore.collection('sup_reports').doc(doc.id).set(doc);
      if (this._cache.reports) this._cache.reports.unshift(doc);
      return doc;
    }
    this.state.reports.unshift(doc);
    await this._saveLocal();
    return doc;
  }

  async listReports() {
    if (this.mode === 'firebase') {
      if (!this._cache.reports) {
        const snap = await this.firestore.collection('sup_reports').get();
        this._cache.reports = snap.docs.map((d) => d.data()).sort((a, b) => (b.createdAt || '').localeCompare(a.createdAt || ''));
      }
      return [...this._cache.reports];
    }
    return [...this.state.reports].sort((a, b) => (b.createdAt || '').localeCompare(a.createdAt || ''));
  }

  async updateReport(id, patch) {
    if (this.mode === 'firebase') {
      const ref = this.firestore.collection('sup_reports').doc(id);
      const snap = await ref.get();
      if (!snap.exists) return null;
      await ref.set(patch, { merge: true });
      const updated = { ...snap.data(), ...patch };
      if (this._cache.reports) {
        const idx = this._cache.reports.findIndex((r) => r.id === id);
        if (idx !== -1) this._cache.reports[idx] = updated;
      }
      return updated;
    }
    const idx = this.state.reports.findIndex((r) => r.id === id);
    if (idx === -1) return null;
    this.state.reports[idx] = { ...this.state.reports[idx], ...patch };
    await this._saveLocal();
    return this.state.reports[idx];
  }

  async getStats() {
    const users = await this.listUsers();
    const messages = await this.listAllMessages(1000);
    const reports = await this.listReports();
    let totalViews = this.state.views.length;
    if (this.mode === 'firebase') {
      if (this._cache.totalViewsCount === null) {
        this._cache.totalViewsCount = (await this.firestore.collection('sup_views').count().get()).data().count;
      }
      totalViews = this._cache.totalViewsCount;
    }
    return {
      storageMode: this.mode,
      totalUsers: users.length,
      proUsers: users.filter((u) => u.isPro).length,
      bannedUsers: users.filter((u) => u.isBanned).length,
      totalMessages: messages.length,
      totalViews,
      openReports: reports.filter((r) => r.status === 'open').length
    };
  }
}

module.exports = {
  StorageManager,
  createId
};
