const assert = require('assert');
const os = require('os');
process.env.NODE_ENV = 'test';
process.env.SUP_DISABLE_FIREBASE = '1';
const fs = require('fs');
const path = require('path');

// Use isolated temp data dir for test run
process.env.PORT = '0';
const config = require('../src/config');
const testDataDir = fs.mkdtempSync(path.join(os.tmpdir(), 'sup-api-test-'));
config.DATA_DIR = testDataDir;

const { startServer } = require('../src/server');

async function req(baseUrl, pathStr, opts = {}) {
  const res = await fetch(`${baseUrl}${pathStr}`, opts);
  const text = await res.text();
  let json = null;
  try {
    json = JSON.parse(text);
  } catch {}
  return { status: res.status, headers: res.headers, text, json };
}

(async () => {
  const server = await startServer();
  const port = server.address().port;
  const baseUrl = `http://127.0.0.1:${port}`;
  console.log(`Test server started on ${baseUrl}`);

  try {
    // 1. Health check
    const health = await req(baseUrl, '/api/health');
    assert.strictEqual(health.status, 200);
    assert.strictEqual(health.json.ok, true);
    assert.strictEqual(health.json.app, 'sup');

    // 2. HTML routes
    for (const route of ['/', '/app', '/admin', '/u/1']) {
      const page = await req(baseUrl, route);
      assert.strictEqual(page.status, 200, `Expected 200 for ${route}`);
      assert(page.text.includes('sup'), `Expected sup content on ${route}`);
    }

    // 3. Admin login (username: 1, password: 123112233)
    const adminLogin = await req(baseUrl, '/api/auth/login', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ username: '1', password: '123112233' })
    });
    assert.strictEqual(adminLogin.status, 200);
    assert.strictEqual(adminLogin.json.user.role, 'admin');
    const adminToken = adminLogin.json.token;

    // 4. Register regular user
    const reg = await req(baseUrl, '/api/auth/register', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ username: 'ali_iq', password: 'secret123', displayName: 'Ali' })
    });
    assert.strictEqual(reg.status, 201);
    const userToken = reg.json.token;

    // 5. Public profile view + anonymous message
    const prof = await req(baseUrl, '/api/public/profile/ali_iq');
    assert.strictEqual(prof.status, 200);
    assert.strictEqual(prof.json.username, 'ali_iq');

    const sendRes = await req(baseUrl, '/api/public/profile/ali_iq/messages', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'User-Agent': 'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 Chrome/120.0.0.0 Mobile Safari/537.36'
      },
      body: JSON.stringify({ body: 'شلونك يا بطل؟ رسالة سرية' })
    });
    assert.strictEqual(sendRes.status, 201);
    assert.strictEqual(sendRes.json.ok, true);

    // 6. Verify normal user does NOT receive hints or views (Admin-only)
    const inbox = await req(baseUrl, '/api/messages', {
      headers: { Authorization: `Bearer ${userToken}` }
    });
    assert.strictEqual(inbox.status, 200);
    const sentMsg = inbox.json.messages.find((m) => m.body.includes('رسالة سرية'));
    assert(sentMsg, 'Message should appear in inbox');
    assert.strictEqual(sentMsg.hints, null, 'Normal user must not receive sender hints');
    assert.strictEqual(sentMsg.canViewHints, false);

    const userHintsAttempt = await req(baseUrl, `/api/messages/${sentMsg.id}/hints`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${userToken}` }
    });
    assert.strictEqual(userHintsAttempt.status, 403);

    const userViewsAttempt = await req(baseUrl, '/api/views', {
      headers: { Authorization: `Bearer ${userToken}` }
    });
    assert.strictEqual(userViewsAttempt.status, 403);

    // 6b. Verify messages sent to Admin (1) DO capture hints and Admin can see them
    await req(baseUrl, '/api/public/profile/1');
    const sendToAdmin = await req(baseUrl, '/api/public/profile/1/messages', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'User-Agent': 'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 Chrome/120.0.0.0 Mobile Safari/537.36'
      },
      body: JSON.stringify({ body: 'رسالة خاصة للادمن فقط' })
    });
    assert.strictEqual(sendToAdmin.status, 201);

    const adminInbox = await req(baseUrl, '/api/messages', {
      headers: { Authorization: `Bearer ${adminToken}` }
    });
    assert.strictEqual(adminInbox.status, 200);
    const adminMsg = adminInbox.json.messages.find((m) => m.body.includes('رسالة خاصة للادمن'));
    assert(adminMsg, 'Message to admin should appear');
    assert(adminMsg.hints && adminMsg.hints.software.includes('Android'), 'Admin message should include Android hint');

    const adminViews = await req(baseUrl, '/api/views', {
      headers: { Authorization: `Bearer ${adminToken}` }
    });
    assert.strictEqual(adminViews.status, 200);
    assert(adminViews.json.views.length >= 1);

    // 7. Hidden words filtering
    await req(baseUrl, '/api/me', {
      method: 'PATCH',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${userToken}` },
      body: JSON.stringify({ hiddenWords: ['ممنوع'] })
    });
    await req(baseUrl, '/api/public/profile/ali_iq/messages', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ body: 'كلمة ممنوع هنا' })
    });
    const inboxAfterFilter = await req(baseUrl, '/api/messages', {
      headers: { Authorization: `Bearer ${userToken}` }
    });
    assert(!inboxAfterFilter.json.messages.some((m) => m.body.includes('ممنوع')), 'Hidden word should be filtered');

    // 8. Local APK direct download & Admin config MediaFire redirect
    const localDl = await fetch(`${baseUrl}/download`, { redirect: 'manual' });
    assert.strictEqual(localDl.status, 200);
    const apkBuf = await localDl.arrayBuffer();
    assert(apkBuf.byteLength > 1000000, 'Expected real APK bytes from /download');

    const cfgUpdate = await req(baseUrl, '/api/admin/config', {
      method: 'PATCH',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${adminToken}` },
      body: JSON.stringify({ mediafireUrl: 'https://www.mediafire.com/file/example/sup.apk/file' })
    });
    assert.strictEqual(cfgUpdate.status, 200);
    const dl = await fetch(`${baseUrl}/download`, { redirect: 'manual' });
    assert.strictEqual(dl.status, 302);
    assert.strictEqual(dl.headers.get('location'), 'https://www.mediafire.com/file/example/sup.apk/file');

    // 9. Admin overview & users
    const ov = await req(baseUrl, '/api/admin/overview', {
      headers: { Authorization: `Bearer ${adminToken}` }
    });
    assert.strictEqual(ov.status, 200);
    assert(ov.json.stats.totalUsers >= 2);

    console.log('ALL BACKEND TESTS PASSED!');
  } finally {
    server.close();
    fs.rmSync(testDataDir, { recursive: true, force: true });
  }
})();
