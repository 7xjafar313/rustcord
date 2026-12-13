import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../models/sup_models.dart';
import '../services/api_client.dart';
import '../widgets/sup_helpers.dart';

Future<void> showSenderHintsSheet(
  BuildContext context,
  SenderHints hints, {
  String? messageId,
  VoidCallback? onBlocked,
}) async {
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (ctx) => DraggableScrollableSheet(
      initialChildSize: 0.9,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (ctx, scrollCtrl) => ListView(
        controller: scrollCtrl,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx)),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Color(0xFF8B2CF5), Color(0xFFFF1E78)]),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text('PRO', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
                  ),
                  const SizedBox(width: 8),
                  const Text('Sender Hints', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                ],
              ),
              const SizedBox(width: 48),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: const Color(0xFFF7F8FA), borderRadius: BorderRadius.circular(22)),
            child: Column(
              children: [
                CircleAvatar(
                  radius: 34,
                  backgroundColor: Colors.white,
                  child: Text(hints.senderAvatarEmoji, style: const TextStyle(fontSize: 30)),
                ),
                const SizedBox(height: 8),
                Text(hints.senderHandle, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final ctrl = TextEditingController(text: hints.senderAlias);
                    final newAlias = await showDialog<String>(
                      context: ctx,
                      builder: (dCtx) => AlertDialog(
                        title: const Text('تسمية هذا المرسل (عندك فقط)'),
                        content: TextField(
                          controller: ctrl,
                          decoration: const InputDecoration(hintText: 'مثال: أحمد / صديق الجامعة'),
                        ),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(dCtx), child: const Text('إلغاء')),
                          TextButton(
                            onPressed: () => Navigator.pop(dCtx, ctrl.text),
                            child: const Text('حفظ', style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                    );
                    ctrl.dispose();
                    if (newAlias == null) return;
                    await ApiClient.instance.adminSetSenderAlias(
                      senderToken: hints.senderToken,
                      ipHash: hints.ipHash,
                      alias: newAlias.trim(),
                    );
                    if (ctx.mounted) {
                      Navigator.pop(ctx);
                      showSupToast(context, newAlias.trim().isEmpty ? 'تم مسح التسمية' : 'تم حفظ الاسم: ${newAlias.trim()}');
                    }
                    onBlocked?.call();
                  },
                  icon: const Icon(Icons.edit, size: 16),
                  label: const Text('تسمية هذا المرسل (عندك فقط)', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _StatCell(label: 'Views', value: '${hints.viewsCount}'),
                    _StatCell(label: 'Friends', value: '${hints.friendsCount}'),
                    _StatCell(label: 'Messages', value: '${hints.totalMessages}'),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _SectionCard(
            title: 'النشاط',
            children: [
              _KvRow('Sent you ${hints.messagesSentToYou} message(s)', '✉️'),
              _KvRow('Viewed you ${hints.viewsCount} time(s)', '👁️'),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: const Color(0xFFF7F8FA), borderRadius: BorderRadius.circular(22)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('الموقع', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                const SizedBox(height: 4),
                Text('📍 ${hints.locationLabel}', style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.black87)),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox(
                    height: 170,
                    child: FlutterMap(
                      options: MapOptions(
                        initialCenter: LatLng(hints.lat, hints.lon),
                        initialZoom: 11,
                      ),
                      children: [
                        TileLayer(
                          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.sup.app.sup_app',
                        ),
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: LatLng(hints.lat, hints.lon),
                              width: 40,
                              height: 40,
                              child: const Icon(Icons.location_on, color: Color(0xFFFF1E78), size: 38),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _SectionCard(
            title: 'الهاتف',
            children: [
              _KvRow('software', hints.software),
              _KvRow('شركة خدمات الهاتف والإنترنت', hints.isp),
              _KvRow('Sent from', hints.sentFrom),
              _KvRow('وقت الإرسال', formatRelativeTime(hints.capturedAt)),
            ],
          ),
          const SizedBox(height: 12),
          _SectionCard(
            title: 'تحديد الهوية (للأدمن فقط) 🔍',
            children: [
              if (hints.senderHint.isNotEmpty)
                _KvRow('تلميح المرسل لنفسه', hints.senderHint),
              _KvRow(
                'حساب مسجل من نفس الشبكة',
                hints.matchedUsernames.isNotEmpty ? hints.matchedUsernames.join(', ') : 'غير مطابق لحساب مسجل',
              ),
              if (hints.rawIpForAdmin != null && hints.rawIpForAdmin!.isNotEmpty)
                _KvRow('عنوان IP', hints.rawIpForAdmin!),
              if (hints.ipHash.isNotEmpty)
                _KvRow('بصمة الشبكة', hints.ipHash),
            ],
          ),
          if (hints.previousMessages.isNotEmpty) ...[
            const SizedBox(height: 12),
            _SectionCard(
              title: 'سجل رسائل نفس المرسل (${hints.previousMessages.length}) 💬',
              children: hints.previousMessages.map((pm) {
                final pmBody = pm['body']?.toString() ?? '';
                final pmHint = pm['senderHint']?.toString() ?? '';
                final pmTime = formatRelativeTime(pm['sentAt']?.toString() ?? '');
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(pmBody, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                      const SizedBox(height: 2),
                      Text(
                        pmHint.isNotEmpty ? '$pmTime · تلميح: $pmHint' : pmTime,
                        style: const TextStyle(fontSize: 11, color: Colors.black54),
                      ),
                      const Divider(height: 10, color: Color(0xFFE5E7EB)),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
          if (messageId != null) ...[
            const SizedBox(height: 12),
            _SectionCard(
              title: 'Safety',
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.report_problem_outlined, color: Colors.orange),
                  title: const Text('تقرير المستخدم', style: TextStyle(fontWeight: FontWeight.w800)),
                  onTap: () async {
                    await ApiClient.instance.reportMessage(messageId, 'بلاغ من Sender Hints');
                    if (ctx.mounted) showSupToast(ctx, 'تم إرسال البلاغ');
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.block, color: Colors.red),
                  title: const Text('حظر المستخدم', style: TextStyle(fontWeight: FontWeight.w800, color: Colors.red)),
                  onTap: () async {
                    await ApiClient.instance.blockSender(messageId);
                    if (ctx.mounted) Navigator.pop(ctx);
                    onBlocked?.call();
                  },
                ),
              ],
            ),
          ],
        ],
      ),
    ),
  );
}

class _StatCell extends StatelessWidget {
  final String label;
  final String value;
  const _StatCell({required this.label, required this.value});
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.black54, fontWeight: FontWeight.w700)),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _SectionCard({required this.title, required this.children});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: const Color(0xFFF7F8FA), borderRadius: BorderRadius.circular(22)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
          const SizedBox(height: 6),
          ...children,
        ],
      ),
    );
  }
}

class _KvRow extends StatelessWidget {
  final String left;
  final String right;
  const _KvRow(this.left, this.right);
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(child: Text(left, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              right,
              textDirection: TextDirection.ltr,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class RecentViewsScreen extends StatefulWidget {
  const RecentViewsScreen({super.key});

  @override
  State<RecentViewsScreen> createState() => _RecentViewsScreenState();
}

class _RecentViewsScreenState extends State<RecentViewsScreen> {
  List<SupView> _views = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await ApiClient.instance.getViews();
      if (mounted) setState(() { _views = list; _loading = false; });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showSupToast(context, e.toString());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
        centerTitle: true,
        title: const Text('Recent Views', style: TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _views.isEmpty
                    ? const Center(child: Text('لا توجد مشاهدات للرابط بعد.', style: TextStyle(color: Colors.black54, fontWeight: FontWeight.bold)))
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _views.length,
                        separatorBuilder: (_, _) => const Divider(height: 1, color: Color(0xFFF3F4F6)),
                        itemBuilder: (_, i) {
                          final v = _views[i];
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor: const Color(0xFFF3F4F6),
                              child: Text(v.avatarEmoji, style: const TextStyle(fontSize: 22)),
                            ),
                            title: Text(v.displayTitle, textDirection: TextDirection.ltr, style: const TextStyle(fontWeight: FontWeight.w800)),
                            subtitle: Text(formatRelativeTime(v.viewedAt)),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () {
                              if (v.hints != null) {
                                showSenderHintsSheet(context, v.hints!);
                              } else {
                                showSupToast(context, 'المشاهد مجهول حالياً');
                              }
                            },
                          );
                        },
                      ),
          ),
          Container(
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFFF3F4F6), borderRadius: BorderRadius.circular(16)),
            child: const Text(
              '💡 This viewers list might not include some anonymous viewers',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.black54),
            ),
          ),
        ],
      ),
    );
  }
}
