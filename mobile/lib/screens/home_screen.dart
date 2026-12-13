import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/sup_models.dart';
import '../services/api_client.dart';
import '../services/notification_service.dart';
import '../widgets/sup_helpers.dart';
import 'auth_screen.dart';
import 'hints_and_views_sheets.dart';
import 'message_detail_screen.dart';
import 'settings_and_admin_screens.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final PageController _pageCtrl = PageController();
  Timer? _livePollTimer;
  Set<String> _knownMessageIds = {};
  bool _initialLoaded = false;
  SupUser? _user;
  List<SupTemplate> _templates = [];
  List<SupMessage> _messages = [];
  int _tabIdx = 0; // 0 = PLAY, 1 = INBOX
  int _slideIdx = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NotificationService.instance.init();
    _loadAll();
    _livePollTimer = Timer.periodic(
      const Duration(seconds: 4),
      (_) => _pollMessages(),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _livePollTimer?.cancel();
    _pageCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _initialLoaded) {
      _pollMessages();
    }
  }

  Future<void> _pollMessages() async {
    if (!mounted || _loading || _user == null) return;
    try {
      final msgs = await ApiClient.instance.getMessages();
      if (!mounted) return;
      final incoming = msgs
          .where((m) => !_knownMessageIds.contains(m.id))
          .toList();
      _knownMessageIds = msgs.map((m) => m.id).toSet();
      setState(() => _messages = msgs);
      if (_initialLoaded && incoming.isNotEmpty) {
        HapticFeedback.mediumImpact();
        NotificationService.instance
            .showNewMessage(incoming.first.body)
            .catchError((_) => false);
        showSupToast(context, '💌 وصلتك رسالة مجهولة جديدة!');
      }
    } catch (_) {}
  }

  Future<void> _loadAll() async {
    try {
      final me = await ApiClient.instance.getMe();
      final msgs = await ApiClient.instance.getMessages();
      if (!mounted) return;
      _knownMessageIds = msgs.map((m) => m.id).toSet();
      _initialLoaded = true;
      NotificationService.instance.syncFcmToken();
      setState(() {
        _user = me.user;
        _templates = me.templates;
        _messages = msgs;
        _loading = false;
      });
    } catch (_) {
      await ApiClient.instance.setToken('');
      if (!mounted) return;
      Navigator.of(
        context,
      ).pushReplacement(MaterialPageRoute(builder: (_) => const AuthScreen()));
    }
  }

  String get _currentShareUrl {
    if (_user == null) return '';
    final t = _templates.isNotEmpty
        ? _templates[_slideIdx % _templates.length]
        : null;
    final suffix = (t != null && t.slug.isNotEmpty) ? '/${t.slug}' : '';
    return '${ApiClient.instance.baseUrl}/u/${_user!.username}$suffix';
  }

  Future<void> _pickAndUpload(String kind) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 960,
      imageQuality: 80,
    );
    if (picked == null) return;
    try {
      final updated = await ApiClient.instance.uploadImage(
        File(picked.path),
        kind,
      );
      if (mounted) {
        setState(() => _user = updated);
        showSupToast(context, 'تم رفع الصورة بنجاح');
      }
    } catch (e) {
      if (mounted) {
        showSupToast(context, e.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  void _openGearSheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: const Text(
                  'How to share the link',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  showSupToast(
                    context,
                    'انسخ الرابط ثم أضفه في ستوري إنستغرام عبر ملصق Link!',
                  );
                },
              ),
              ListTile(
                title: const Text(
                  'معاينة صفحة الإرسال العامة',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                onTap: () async {
                  Navigator.pop(ctx);
                  final uri = Uri.parse(_currentShareUrl);
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                },
              ),
              ListTile(
                title: const Text(
                  'Settings',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  if (_user == null) return;
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => SettingsScreen(
                        user: _user!,
                        onUserUpdated: (u) => setState(() => _user = u),
                      ),
                    ),
                  );
                },
              ),
              if (_user?.isAdmin == true)
                ListTile(
                  title: const Text(
                    '👑 لوحة تحكم الأدمن',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      color: Color(0xFFFF1E78),
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const AdminScreen()),
                    ).then((_) => _loadAll());
                  },
                ),
              ListTile(
                title: const Text(
                  'إلغاء',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.black54,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onTap: () => Navigator.pop(ctx),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _user == null) {
      return const Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFFFF1E78)),
        ),
      );
    }

    final hasUnread = _messages.any((m) => !m.isRead);

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _CircleNavBtn(icon: Icons.settings, onTap: _openGearSheet),
                  Row(
                    textDirection: TextDirection.ltr,
                    children: [
                      GestureDetector(
                        onTap: () => setState(() => _tabIdx = 0),
                        child: Text(
                          'PLAY',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                            color: _tabIdx == 0 ? Colors.black : Colors.black38,
                          ),
                        ),
                      ),
                      const SizedBox(width: 22),
                      GestureDetector(
                        onTap: () {
                          setState(() => _tabIdx = 1);
                          _loadAll();
                        },
                        child: Row(
                          textDirection: TextDirection.ltr,
                          children: [
                            Text(
                              'INBOX',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                                color: _tabIdx == 1
                                    ? Colors.black
                                    : Colors.black38,
                              ),
                            ),
                            if (hasUnread) ...[
                              const SizedBox(width: 5),
                              Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: Colors.red,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      if (_user!.isAdmin) ...[
                        _CircleNavBtn(
                          icon: Icons.admin_panel_settings,
                          color: const Color(0xFFFF1E78),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const AdminScreen(),
                            ),
                          ).then((_) => _loadAll()),
                        ),
                        const SizedBox(width: 6),
                        _CircleNavBtn(
                          icon: Icons.visibility_outlined,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const RecentViewsScreen(),
                            ),
                          ),
                        ),
                      ] else
                        const SizedBox(width: 40),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(child: _tabIdx == 0 ? _buildInboxTab() : _buildPlayTab()),
          ],
        ),
      ),
    );
  }

  Widget _buildInboxTab() {
    final avatarProvider = supImageProvider(_user!.avatarUrl);
    final cardPhotoProvider = supImageProvider(_user!.cardPhotoUrl);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        SizedBox(
          height: 245,
          child: PageView.builder(
            controller: _pageCtrl,
            itemCount: _templates.length,
            onPageChanged: (i) => setState(() => _slideIdx = i),
            itemBuilder: (_, i) {
              final t = _templates[i];
              final colors = t.gradientColors.map((c) => Color(c)).toList();
              final prompt = _user!.customPrompts[t.id]?.toString() ?? t.prompt;

              return Container(
                margin: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  gradient: cardPhotoProvider == null
                      ? LinearGradient(colors: colors)
                      : null,
                  image: cardPhotoProvider != null
                      ? DecorationImage(
                          image: cardPhotoProvider,
                          fit: BoxFit.cover,
                          colorFilter: ColorFilter.mode(
                            Colors.black.withValues(alpha: 0.48),
                            BlendMode.darken,
                          ),
                        )
                      : null,
                ),
                child: Stack(
                  children: [
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 22),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            GestureDetector(
                              onTap: () => _pickAndUpload('avatar'),
                              child: CircleAvatar(
                                radius: 34,
                                backgroundColor: Colors.white24,
                                backgroundImage: avatarProvider,
                                child: avatarProvider == null
                                    ? Text(
                                        (_user!.username.isNotEmpty
                                                ? _user!.username[0]
                                                : 'S')
                                            .toUpperCase(),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 26,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      )
                                    : null,
                              ),
                            ),
                            const SizedBox(height: 10),
                            if (t.badge.isNotEmpty) ...[
                              Text(
                                t.badge,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 19,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 4),
                            ],
                            Text(
                              prompt,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 12,
                      left: 12,
                      child: InkWell(
                        onTap: () => _pickAndUpload('card'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white24,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: Colors.white54),
                          ),
                          child: const Text(
                            '🖼️ رفع صورة',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(_templates.length, (i) {
            final active = i == _slideIdx;
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: active ? 18 : 7,
              height: 7,
              decoration: BoxDecoration(
                color: active ? Colors.black : Colors.black26,
                borderRadius: BorderRadius.circular(999),
              ),
            );
          }),
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFFF5F6F8),
            borderRadius: BorderRadius.circular(26),
          ),
          child: Column(
            children: [
              const Text(
                'الخطوة 1: انسخ رابطك',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              Text(
                _currentShareUrl,
                textDirection: TextDirection.ltr,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.black54,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () async {
                  await Clipboard.setData(
                    ClipboardData(text: _currentShareUrl),
                  );
                  if (mounted) showSupToast(context, 'تم نسخ رابطك السري!');
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFFF1E78),
                  side: const BorderSide(color: Color(0xFFFF1E78), width: 2),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 26,
                    vertical: 10,
                  ),
                ),
                child: const Text(
                  'انسخ الرابط',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFFF5F6F8),
            borderRadius: BorderRadius.circular(26),
          ),
          child: Column(
            children: [
              const Text(
                'الخطوة 2: شارك الرابط في قصة لك على إنستغرام',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFF1E78), Color(0xFFFF7B1C)],
                    ),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: ElevatedButton(
                    onPressed: () => Share.share(
                      'أرسل لي رسالة مجهولة عبر sup 🎭\n$_currentShareUrl',
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    child: const Text(
                      'شارك!',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPlayTab() {
    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: _loadAll,
          child: _messages.isEmpty
              ? ListView(
                  children: const [
                    SizedBox(height: 120),
                    Center(
                      child: Text(
                        'لا توجد رسائل بعد. شارك رابطك لتلقي رسائل مجهولة! 🎭',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.black54,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 100),
                  itemCount: _messages.length,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 1, color: Color(0xFFF3F4F6)),
                  itemBuilder: (_, i) {
                    final m = _messages[i];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        vertical: 6,
                        horizontal: 4,
                      ),
                      leading: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: m.isRead
                              ? const Color(0xFFF8FAFC)
                              : const Color(0xFFFFF0F5),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: m.isRead
                                ? const Color(0xFFE5E7EB)
                                : const Color(0xFFFFD6E6),
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          m.isRead ? '✉️' : '💌',
                          style: const TextStyle(fontSize: 22),
                        ),
                      ),
                      title: Text(
                        m.body,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Text(
                        formatRelativeTime(m.sentAt),
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.black54,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right,
                        color: Colors.black38,
                      ),
                      onTap: () async {
                        if (!m.isRead) {
                          setState(() => m.isRead = true);
                          ApiClient.instance.markRead(m.id).catchError((_) {});
                        }
                        if (!mounted) return;
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => MessageDetailScreen(
                              message: m,
                              isAdmin: _user!.isAdmin,
                              onChanged: _loadAll,
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
        ),
        Positioned(
          bottom: 20,
          left: 28,
          right: 28,
          child: SizedBox(
            height: 52,
            child: ElevatedButton(
              onPressed: () => setState(() => _tabIdx = 0),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.black,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              child: const Text(
                'تلق رسائل!',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CircleNavBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final Color? color;
  const _CircleNavBtn({required this.icon, required this.onTap, this.color});
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        width: 40,
        height: 40,
        decoration: const BoxDecoration(
          color: Color(0xFFF3F4F6),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: color ?? Colors.black87, size: 21),
      ),
    );
  }
}
