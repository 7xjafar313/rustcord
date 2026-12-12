import 'package:flutter/material.dart';
import '../models/sup_models.dart';
import '../services/api_client.dart';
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
  final _mfCtrl = TextEditingController();
  final _baseCtrl = TextEditingController();
  final _bcCtrl = TextEditingController();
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
    _bcCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final ov = await ApiClient.instance.adminOverview();
      final users = await ApiClient.instance.adminUsers();
      final msgs = await ApiClient.instance.adminMessages();
      if (!mounted) return;
      final cfg = (ov['appConfig'] as Map?) ?? {};
      _mfCtrl.text = cfg['mediafireUrl']?.toString() ?? '';
      _baseCtrl.text = cfg['publicBaseUrl']?.toString() ?? '';
      setState(() {
        _stats = Map<String, dynamic>.from((ov['stats'] as Map?) ?? {});
        _users = users;
        _messages = msgs;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showSupToast(context, e.toString());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F5F8),
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          elevation: 0,
          title: const Text('لوحة تحكم الأدمن (sup)', style: TextStyle(fontWeight: FontWeight.w900)),
          actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh))],
          bottom: const TabBar(
            labelColor: Color(0xFFFF1E78),
            unselectedLabelColor: Colors.black54,
            tabs: [
              Tab(text: 'الإعدادات'),
              Tab(text: 'المستخدمون'),
              Tab(text: 'الرسائل'),
            ],
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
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
                            const Text('رابط MediaFire لتحميل APK', style: TextStyle(fontWeight: FontWeight.w900)),
                            const SizedBox(height: 8),
                            TextField(
                              controller: _mfCtrl,
                              textDirection: TextDirection.ltr,
                              decoration: InputDecoration(
                                hintText: 'https://www.mediafire.com/file/...',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                            ),
                            const SizedBox(height: 12),
                            const Text('الدومين العام (Render)', style: TextStyle(fontWeight: FontWeight.w900)),
                            const SizedBox(height: 8),
                            TextField(
                              controller: _baseCtrl,
                              textDirection: TextDirection.ltr,
                              decoration: InputDecoration(
                                hintText: 'https://your-app.onrender.com',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                            ),
                            const SizedBox(height: 12),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF1E78), foregroundColor: Colors.white),
                              onPressed: () async {
                                await ApiClient.instance.adminUpdateConfig({
                                  'mediafireUrl': _mfCtrl.text.trim(),
                                  'publicBaseUrl': _baseCtrl.text.trim(),
                                });
                                if (context.mounted) showSupToast(context, 'تم حفظ إعدادات التحميل والدومين');
                              },
                              child: const Text('حفظ الإعدادات'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text('إرسال إعلان جماعي (Team sup)', style: TextStyle(fontWeight: FontWeight.w900)),
                            const SizedBox(height: 8),
                            TextField(
                              controller: _bcCtrl,
                              maxLines: 3,
                              decoration: InputDecoration(
                                hintText: 'اكتب الرسالة العامة لجميع المستخدمين...',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                            ),
                            const SizedBox(height: 10),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(backgroundColor: Colors.black, foregroundColor: Colors.white),
                              onPressed: () async {
                                if (_bcCtrl.text.trim().isEmpty) return;
                                final count = await ApiClient.instance.adminBroadcast(_bcCtrl.text.trim());
                                _bcCtrl.clear();
                                if (context.mounted) showSupToast(context, 'تم الإرسال إلى $count مستخدم');
                              },
                              child: const Text('إرسال للجميع'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  ListView.builder(
                    padding: const EdgeInsets.all(14),
                    itemCount: _users.length,
                    itemBuilder: (_, i) {
                      final u = _users[i];
                      return Card(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                        child: ListTile(
                          title: Text('@${u.username} ${u.isAdmin ? '(Admin)' : ''}', textDirection: TextDirection.ltr, style: const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text('PRO: ${u.isPro ? 'نعم' : 'لا'} · رسائل: ${u.messageCount}'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: Icon(Icons.star, color: u.isPro ? Colors.purple : Colors.grey),
                                onPressed: () async {
                                  await ApiClient.instance.adminUpdateUser(u.username, {'isPro': !u.isPro});
                                  _load();
                                },
                              ),
                              if (u.username != '1')
                                IconButton(
                                  icon: Icon(Icons.block, color: u.isBanned ? Colors.red : Colors.grey),
                                  onPressed: () async {
                                    await ApiClient.instance.adminUpdateUser(u.username, {'isBanned': !u.isBanned});
                                    _load();
                                  },
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  ListView.builder(
                    padding: const EdgeInsets.all(14),
                    itemCount: _messages.length,
                    itemBuilder: (_, i) {
                      final m = _messages[i];
                      return Card(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                        child: ListTile(
                          title: Text(m.body, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text('إلى @${m.recipientUsername} · ${m.hints?.locationLabel ?? ''} · ${m.hints?.rawIpForAdmin ?? ''}'),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline, color: Colors.red),
                            onPressed: () async {
                              await ApiClient.instance.adminDeleteMessage(m.id);
                              _load();
                            },
                          ),
                        ),
                      );
                    },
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
