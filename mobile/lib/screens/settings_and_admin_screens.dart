import 'package:flutter/material.dart';
import '../models/sup_models.dart';
import '../services/api_client.dart';
import '../services/notification_service.dart';
import '../widgets/sup_helpers.dart';
import 'auth_screen.dart';

class SettingsScreen extends StatefulWidget {
  final SupUser user;
  final ValueChanged<SupUser> onUserUpdated;

  const SettingsScreen({super.key, required this.user, required this.onUserUpdated});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late SupUser _user;

  @override
  void initState() {
    super.initState();
    _user = widget.user;
  }

  Future<void> _patch(Map<String, dynamic> data) async {
    final updated = await ApiClient.instance.updateMe(data);
    setState(() => _user = updated);
    widget.onUserUpdated(updated);
  }

  Future<void> _openHiddenWords() async {
    final ctrl = TextEditingController();
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(18, 18, 18, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Hidden words', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: ctrl,
                      decoration: InputDecoration(
                        hintText: 'أضف كلمة أو إيموجي لحجبه',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () async {
                      final w = ctrl.text.trim();
                      if (w.isEmpty) return;
                      final next = {..._user.hiddenWords, w}.toList();
                      await _patch({'hiddenWords': next});
                      ctrl.clear();
                      setSheet(() {});
                    },
                    child: const Text('Add'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: _user.hiddenWords
                    .map(
                      (w) => Chip(
                        label: Text(w),
                        onDeleted: () async {
                          final next = _user.hiddenWords.where((e) => e != w).toList();
                          await _patch({'hiddenWords': next});
                          setSheet(() {});
                        },
                      ),
                    )
                    .toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openBlockedUsers() async {
    await showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Blocked users', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              const SizedBox(height: 12),
              if (_user.blockedSenders.isEmpty)
                const Padding(padding: EdgeInsets.all(16), child: Text('No blocked users', style: TextStyle(color: Colors.black54)))
              else
                ..._user.blockedSenders.map(
                  (b) => ListTile(
                    title: Text(b, textDirection: TextDirection.ltr),
                    trailing: TextButton(
                      onPressed: () async {
                        final next = _user.blockedSenders.where((e) => e != b).toList();
                        await _patch({'blockedSenders': next});
                        setSheet(() {});
                      },
                      child: const Text('فك الحظر'),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final newMsgs = _user.settings['newMessages'] != false;
    final teamMsgs = _user.settings['teamMessages'] != false;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
        centerTitle: true,
        title: const Text('Settings', style: TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Padding(padding: EdgeInsets.only(bottom: 6), child: Text('Preferences ⭐', style: TextStyle(color: Colors.black54, fontWeight: FontWeight.w800))),
          _GroupBox(children: [
            SwitchListTile(
              title: const Text('New messages', style: TextStyle(fontWeight: FontWeight.w800)),
              value: newMsgs,
              onChanged: (v) => _patch({'settings': {..._user.settings, 'newMessages': v}}),
            ),
            SwitchListTile(
              title: const Text('Team sup messages', style: TextStyle(fontWeight: FontWeight.w800)),
              value: teamMsgs,
              onChanged: (v) => _patch({'settings': {..._user.settings, 'teamMessages': v}}),
            ),
          ]),
          const SizedBox(height: 14),
          const Padding(padding: EdgeInsets.only(bottom: 6), child: Text('Safety controls ⚠️', style: TextStyle(color: Colors.black54, fontWeight: FontWeight.w800))),
          _GroupBox(children: [
            ListTile(
              title: const Text('Hidden words', style: TextStyle(fontWeight: FontWeight.w800)),
              trailing: const Icon(Icons.chevron_right),
              onTap: _openHiddenWords,
            ),
            ListTile(
              title: const Text('Blocked users', style: TextStyle(fontWeight: FontWeight.w800)),
              trailing: const Icon(Icons.chevron_right),
              onTap: _openBlockedUsers,
            ),
            SwitchListTile(
              title: const Text('Pause my link', style: TextStyle(fontWeight: FontWeight.w800)),
              value: _user.isPaused,
              onChanged: (v) => _patch({'isPaused': v}),
            ),
          ]),
          const SizedBox(height: 14),
          const Padding(padding: EdgeInsets.only(bottom: 6), child: Text('Account', style: TextStyle(color: Colors.black54, fontWeight: FontWeight.w800))),
          _GroupBox(children: [
            ListTile(
              leading: const Icon(Icons.notifications_active_outlined, color: Color(0xFFFF1E78)),
              title: const Text('تفعيل وتجربة الإشعارات', style: TextStyle(fontWeight: FontWeight.w800)),
              subtitle: const Text('يضمن وصول تنبيهات الرسائل على هذا الجهاز'),
              onTap: () async {
                await NotificationService.instance.init(requestPermission: true);
                final ok = await NotificationService.instance.showNewMessage('الإشعارات تعمل بنجاح على جهازك ✅', title: 'اختبار إشعارات sup 🔔');
                if (context.mounted) {
                  showSupToast(context, ok ? 'تم إرسال إشعار تجريبي!' : 'تحقق من إذن الإشعارات في إعدادات الهاتف');
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.dns_outlined),
              title: const Text('السيرفر المتصل', style: TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(ApiClient.instance.baseUrl, textDirection: TextDirection.ltr),
            ),
            ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('تسجيل الخروج', style: TextStyle(fontWeight: FontWeight.w800)),
              onTap: () async {
                await ApiClient.instance.setToken('');
                if (!context.mounted) return;
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const AuthScreen()),
                  (_) => false,
                );
              },
            ),
            if (!_user.isAdmin)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: const Text('Delete account', style: TextStyle(fontWeight: FontWeight.w800, color: Colors.red)),
                onTap: () async {
                  await ApiClient.instance.deleteAccount();
                  if (!context.mounted) return;
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(builder: (_) => const AuthScreen()),
                    (_) => false,
                  );
                },
              ),
          ]),
        ],
      ),
    );
  }
}

class _GroupBox extends StatelessWidget {
  final List<Widget> children;
  const _GroupBox({required this.children});
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(color: const Color(0xFFF7F8FA), borderRadius: BorderRadius.circular(20)),
      child: Column(children: children),
    );
  }
}

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  Map<String, dynamic> _stats = {};
  List<SupUser> _users = [];
  List<SupMessage> _messages = [];
  List<Map<String, dynamic>> _reports = [];
  final _mfCtrl = TextEditingController();
  final _baseCtrl = TextEditingController();
  final _annCtrl = TextEditingController();
  final _bcTargetCtrl = TextEditingController();
  final _bcCtrl = TextEditingController();
  final _userSearchCtrl = TextEditingController();
  bool _defaultProForNewUsers = false;
  String _userQuery = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _mfCtrl.dispose();
    _baseCtrl.dispose();
    _annCtrl.dispose();
    _bcTargetCtrl.dispose();
    _bcCtrl.dispose();
    _userSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        ApiClient.instance.adminOverview(),
        ApiClient.instance.adminUsers(),
        ApiClient.instance.adminMessages(),
        ApiClient.instance.adminReports(),
      ]);
      if (!mounted) return;
      final ov = results[0] as Map<String, dynamic>;
      final users = results[1] as List<SupUser>;
      final msgs = results[2] as List<SupMessage>;
      final reports = results[3] as List<Map<String, dynamic>>;
      final cfg = (ov['appConfig'] as Map?) ?? {};
      _mfCtrl.text = cfg['mediafireUrl']?.toString() ?? '';
      _baseCtrl.text = cfg['publicBaseUrl']?.toString() ?? '';
      _annCtrl.text = cfg['announcementText']?.toString() ?? '';
      setState(() {
        _stats = Map<String, dynamic>.from((ov['stats'] as Map?) ?? {});
        _defaultProForNewUsers = cfg['defaultProForNewUsers'] == true;
        _users = users;
        _messages = msgs;
        _reports = reports;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showSupToast(context, e.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  Future<void> _confirmDeleteUser(SupUser u) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف المستخدم'),
        content: Text('هل تريد حذف حساب @${u.username} وجميع رسائله نهائياً؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ApiClient.instance.adminDeleteUser(u.username);
      if (mounted) showSupToast(context, 'تم حذف @${u.username}');
      _load();
    }
  }

  Future<void> _promptResetPassword(SupUser u) async {
    final ctrl = TextEditingController();
    final newPass = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('تعيين كلمة مرور جديدة لـ @${u.username}'),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(hintText: '4 أحرف على الأقل'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('حفظ', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (newPass == null) return;
    if (newPass.length < 4) {
      if (mounted) showSupToast(context, 'كلمة المرور يجب أن تكون 4 أحرف على الأقل');
      return;
    }
    await ApiClient.instance.adminUpdateUser(u.username, {'newPassword': newPass});
    if (mounted) showSupToast(context, 'تم تحديث كلمة المرور بنجاح');
  }

  void _openUserDetails(SupUser u) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('بيانات الحساب: @${u.username}', textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              const SizedBox(height: 12),
              Text('الاسم الظاهر: ${u.displayName.isEmpty ? u.username : u.displayName}', style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text('البريد الإلكتروني (Gmail): ${u.email.isEmpty ? 'غير مسجّل' : u.email}', textDirection: TextDirection.ltr, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              const Text('كلمة المرور: مشفّرة (محمية بتشفير bcrypt)', style: TextStyle(fontWeight: FontWeight.w700, color: Colors.black54)),
              const SizedBox(height: 6),
              Text('الدور: ${u.isAdmin ? 'أدمن' : 'مستخدم'} · الحالة: ${u.isBanned ? 'محظور' : 'نشط'} · الرسائل: ${u.messageCount}', style: const TextStyle(fontWeight: FontWeight.w700)),
              if (u.createdAt.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text('تاريخ التسجيل: ${u.createdAt.split('T').first}', style: const TextStyle(fontSize: 12, color: Colors.black54)),
              ],
              const SizedBox(height: 14),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF1E78), foregroundColor: Colors.white),
                onPressed: () {
                  Navigator.pop(ctx);
                  _promptResetPassword(u);
                },
                icon: const Icon(Icons.key),
                label: const Text('تعيين كلمة مرور جديدة'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filteredUsers = _users.where((u) {
      if (_userQuery.isEmpty) return true;
      return u.username.toLowerCase().contains(_userQuery) ||
          u.displayName.toLowerCase().contains(_userQuery);
    }).toList();

    return DefaultTabController(
      length: 5,
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F5F8),
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          elevation: 0,
          title: const Text('لوحة تحكم sup (الأدمن)', style: TextStyle(fontWeight: FontWeight.w900)),
          actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh))],
          bottom: const TabBar(
            isScrollable: true,
            labelColor: Color(0xFFFF1E78),
            unselectedLabelColor: Colors.black54,
            indicatorColor: Color(0xFFFF1E78),
            tabs: [
              Tab(text: '⚙️ الإعدادات'),
              Tab(text: '👥 المستخدمون'),
              Tab(text: '💌 الرسائل والتلميحات'),
              Tab(text: '⚠️ البلاغات'),
              Tab(text: '📢 رسالة عامة'),
            ],
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  // 1. Config & Stats
                  ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          _MiniStat('المستخدمون', '${_stats['totalUsers'] ?? 0}'),
                          _MiniStat('الرسائل', '${_stats['totalMessages'] ?? 0}'),
                          _MiniStat('المشاهدات', '${_stats['totalViews'] ?? 0}'),
                          _MiniStat('البلاغات', '${_stats['totalReports'] ?? _reports.length}'),
                          _MiniStat('وضع التخزين', '${_stats['storageMode'] ?? 'local'}'),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text('إعدادات التحميل والرابط العام', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                            const SizedBox(height: 12),
                            const Text('رابط تحميل التطبيق المباشر (MediaFire URL)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _mfCtrl,
                              textDirection: TextDirection.ltr,
                              decoration: InputDecoration(
                                hintText: 'https://www.mediafire.com/file/...',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text('اتركه فارغاً ليتم التحميل مباشرة من نفس الموقع (/download).', style: TextStyle(fontSize: 11, color: Colors.black54)),
                            const SizedBox(height: 12),
                            const Text('الدومين العام المخصص (Render)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _baseCtrl,
                              textDirection: TextDirection.ltr,
                              decoration: InputDecoration(
                                hintText: 'https://rust-cord.onrender.com',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                            ),
                            const SizedBox(height: 12),
                            const Text('نص الإعلان الترحيبي', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _annCtrl,
                              decoration: InputDecoration(
                                hintText: 'أرسل رسائلك بسرية تامة 100% عبر sup',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                            ),
                            const SizedBox(height: 8),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('تفعيل Sender Hints (PRO) تلقائياً للمستخدمين الجدد', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                              value: _defaultProForNewUsers,
                              onChanged: (v) => setState(() => _defaultProForNewUsers = v),
                            ),
                            const SizedBox(height: 8),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF1E78), foregroundColor: Colors.white),
                              onPressed: () async {
                                await ApiClient.instance.adminUpdateConfig({
                                  'mediafireUrl': _mfCtrl.text.trim(),
                                  'publicBaseUrl': _baseCtrl.text.trim(),
                                  'announcementText': _annCtrl.text.trim(),
                                  'defaultProForNewUsers': _defaultProForNewUsers,
                                });
                                if (!context.mounted) return;
                                showSupToast(context, 'تم حفظ الإعدادات بنجاح');
                              },
                              child: const Text('حفظ الإعدادات'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  // 2. Users
                  Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
                        child: TextField(
                          controller: _userSearchCtrl,
                          onChanged: (v) => setState(() => _userQuery = v.trim().toLowerCase()),
                          decoration: InputDecoration(
                            hintText: 'بحث باليوزر...',
                            prefixIcon: const Icon(Icons.search),
                            filled: true,
                            fillColor: Colors.white,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                          ),
                        ),
                      ),
                      Expanded(
                        child: ListView.builder(
                          padding: const EdgeInsets.all(14),
                          itemCount: filteredUsers.length,
                          itemBuilder: (_, i) {
                            final u = filteredUsers[i];
                            return Card(
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                              child: ListTile(
                                onTap: () => _openUserDetails(u),
                                title: Text(
                                  '@${u.username} ${u.isAdmin ? '(أدمن)' : ''}',
                                  textDirection: TextDirection.ltr,
                                  style: const TextStyle(fontWeight: FontWeight.w800),
                                ),
                                subtitle: Text(
                                  '${u.email.isNotEmpty ? '${u.email}\n' : ''}${u.isBanned ? 'محظور' : 'نشط'} · PRO: ${u.isPro ? 'نعم' : 'لا'} · رسائل: ${u.messageCount} · كلمة المرور: مشفّرة',
                                  style: TextStyle(color: u.isBanned ? Colors.red : Colors.black54, fontWeight: FontWeight.w600, fontSize: 12),
                                ),
                                isThreeLine: u.email.isNotEmpty,
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: 'تغيير كلمة المرور',
                                      icon: const Icon(Icons.key, color: Colors.blueGrey),
                                      onPressed: () => _promptResetPassword(u),
                                    ),
                                    IconButton(
                                      tooltip: 'تبديل PRO',
                                      icon: Icon(Icons.star, color: u.isPro ? Colors.purple : Colors.grey),
                                      onPressed: () async {
                                        await ApiClient.instance.adminUpdateUser(u.username, {'isPro': !u.isPro});
                                        _load();
                                      },
                                    ),
                                    if (!u.isAdmin && u.username != '1') ...[
                                      IconButton(
                                        tooltip: u.isBanned ? 'فك الحظر' : 'حظر',
                                        icon: Icon(Icons.block, color: u.isBanned ? Colors.red : Colors.grey),
                                        onPressed: () async {
                                          await ApiClient.instance.adminUpdateUser(u.username, {'isBanned': !u.isBanned});
                                          _load();
                                        },
                                      ),
                                      IconButton(
                                        tooltip: 'حذف المستخدم',
                                        icon: const Icon(Icons.delete_outline, color: Colors.red),
                                        onPressed: () => _confirmDeleteUser(u),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),

                  // 3. Messages & Hints
                  _messages.isEmpty
                      ? const Center(child: Text('لا توجد رسائل بعد', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.black54)))
                      : ListView.builder(
                          padding: const EdgeInsets.all(14),
                          itemCount: _messages.length,
                          itemBuilder: (_, i) {
                            final m = _messages[i];
                            final loc = [m.hints?.locationLabel, m.hints?.isp].where((e) => e != null && e.isNotEmpty).join(' · ');
                            final dev = [m.hints?.software, m.hints?.sentFrom, m.hints?.rawIpForAdmin].where((e) => e != null && e.isNotEmpty).join(' · ');
                            return Card(
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text('إلى @${m.recipientUsername}', textDirection: TextDirection.ltr, style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFFFF1E78))),
                                        IconButton(
                                          icon: const Icon(Icons.delete_outline, color: Colors.red),
                                          onPressed: () async {
                                            await ApiClient.instance.adminDeleteMessage(m.id);
                                            _load();
                                          },
                                        ),
                                      ],
                                    ),
                                    Text(m.body, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                                    const SizedBox(height: 6),
                                    Text('المرسل: ${m.senderHandle}', style: const TextStyle(fontSize: 12, color: Colors.black54, fontWeight: FontWeight.w700)),
                                    if (loc.isNotEmpty) Text('الموقع وISP: $loc', style: const TextStyle(fontSize: 12, color: Colors.black54)),
                                    if (dev.isNotEmpty) Text('الجهاز وIP: $dev', textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 12, color: Colors.black54)),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),

                  // 4. Reports
                  _reports.isEmpty
                      ? const Center(child: Text('لا توجد بلاغات حالياً', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.black54)))
                      : ListView.builder(
                          padding: const EdgeInsets.all(14),
                          itemCount: _reports.length,
                          itemBuilder: (_, i) {
                            final r = _reports[i];
                            final status = r['status']?.toString() ?? 'open';
                            final isOpen = status == 'open';
                            return Card(
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                              child: ListTile(
                                title: Text(r['messageBody']?.toString() ?? '—', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                                subtitle: Text('المبلغ: @${r['reporterUsername'] ?? ''} · السبب: ${r['reason'] ?? ''}\nالحالة: ${isOpen ? 'مفتوح' : 'تمت المراجعة'}'),
                                isThreeLine: true,
                                trailing: isOpen
                                    ? TextButton(
                                        onPressed: () async {
                                          await ApiClient.instance.adminResolveReport(r['id'].toString(), 'resolved');
                                          if (!context.mounted) return;
                                          showSupToast(context, 'تم إغلاق البلاغ');
                                          _load();
                                        },
                                        child: const Text('تمت المراجعة'),
                                      )
                                    : const Icon(Icons.check_circle, color: Colors.green),
                              ),
                            );
                          },
                        ),

                  // 5. Broadcast
                  ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text('إرسال رسالة من فريق sup', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                            const SizedBox(height: 12),
                            const Text('اسم المستخدم المستهدف (اتركه فارغاً للإرسال للجميع)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _bcTargetCtrl,
                              textDirection: TextDirection.ltr,
                              decoration: InputDecoration(
                                hintText: 'الكل',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                            ),
                            const SizedBox(height: 12),
                            const Text('نص الرسالة', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _bcCtrl,
                              maxLines: 4,
                              decoration: InputDecoration(
                                hintText: 'اكتب رسالتك للمستخدمين...',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                            ),
                            const SizedBox(height: 12),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(backgroundColor: Colors.black, foregroundColor: Colors.white),
                              onPressed: () async {
                                if (_bcCtrl.text.trim().isEmpty) return;
                                final target = _bcTargetCtrl.text.trim();
                                final count = await ApiClient.instance.adminBroadcast(
                                  _bcCtrl.text.trim(),
                                  targetUsername: target.isEmpty ? null : target,
                                );
                                _bcCtrl.clear();
                                _bcTargetCtrl.clear();
                                if (!context.mounted) return;
                                showSupToast(context, 'تم الإرسال إلى $count مستخدم');
                              },
                              child: const Text('إرسال الآن'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  const _MiniStat(this.label, this.value);
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 156,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: Colors.black54, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
        ],
      ),
    );
  }
}
