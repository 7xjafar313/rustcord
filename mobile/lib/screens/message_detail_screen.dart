import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/sup_models.dart';
import '../services/api_client.dart';
import '../widgets/sup_helpers.dart';
import 'hints_and_views_sheets.dart';

class MessageDetailScreen extends StatefulWidget {
  final SupMessage message;
  final bool isAdmin;
  final VoidCallback onChanged;

  const MessageDetailScreen({
    super.key,
    required this.message,
    this.isAdmin = false,
    required this.onChanged,
  });

  @override
  State<MessageDetailScreen> createState() => _MessageDetailScreenState();
}

class _MessageDetailScreenState extends State<MessageDetailScreen> {
  final GlobalKey _cardKey = GlobalKey();
  int _gradIdx = 0;
  int _platIdx = 2; // 0 snap, 1 x, 2 ig
  bool _hintsLoading = false;
  bool _sharing = false;
  bool _saving = false;

  Future<void> _seeHints() async {
    setState(() => _hintsLoading = true);
    try {
      final res = await ApiClient.instance.fetchHints(widget.message.id);
      if (!mounted) return;
      if (res.hints != null) {
        await showSenderHintsSheet(
          context,
          res.hints!,
          messageId: widget.message.id,
          onBlocked: () {
            widget.onChanged();
            Navigator.pop(context);
            showSupToast(context, 'تم حظر هذا المرسل');
          },
        );
      }
    } catch (e) {
      if (mounted) showSupToast(context, e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _hintsLoading = false);
    }
  }

  Future<void> _shareReplyCard() async {
    setState(() => _sharing = true);
    try {
      final boundary = _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;

      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/sup_reply_${DateTime.now().millisecondsSinceEpoch}.png');
      await file.writeAsBytes(byteData.buffer.asUint8List());

      await Share.shareXFiles([XFile(file.path)], text: 'أرسل لي رسالة مجهولة عبر sup 🎭');
    } catch (e) {
      if (mounted) showSupToast(context, 'تعذر إنشاء صورة الرد');
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _saveCardToGallery() async {
    setState(() => _saving = true);
    try {
      final boundary = _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;
      final bytes = byteData.buffer.asUint8List();

      final hasAccess = await Gal.hasAccess(toAlbum: true);
      if (!hasAccess) {
        await Gal.requestAccess(toAlbum: true);
      }
      await Gal.putImageBytes(
        bytes,
        album: 'sup',
        name: 'sup_msg_${DateTime.now().millisecondsSinceEpoch}',
      );
      if (mounted) showSupToast(context, 'تم حفظ صورة الرسالة في المعرض 📸');
    } catch (e) {
      if (mounted) showSupToast(context, 'تعذر حفظ الصورة في الجهاز');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final grad = kStoryGradients[_gradIdx % kStoryGradients.length];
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
                  IconButton(
                    icon: const Icon(Icons.close, size: 28),
                    onPressed: () => Navigator.pop(context),
                  ),
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(color: const Color(0xFFF3F4F6), borderRadius: BorderRadius.circular(999)),
                    child: Row(
                      children: ['👻', '𝕏', '📷'].asMap().entries.map((entry) {
                        final active = _platIdx == entry.key;
                        return GestureDetector(
                          onTap: () => setState(() => _platIdx = entry.key),
                          child: Container(
                            width: 34,
                            height: 34,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: active ? Colors.black : Colors.transparent,
                              shape: BoxShape.circle,
                            ),
                            child: Text(entry.value, style: TextStyle(color: active ? Colors.white : Colors.black87, fontSize: 15)),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.warning_amber_rounded, size: 26),
                    onPressed: () async {
                      await ApiClient.instance.reportMessage(widget.message.id, 'محتوى غير لائق');
                      if (context.mounted) showSupToast(context, 'تم إرسال البلاغ للإدارة');
                    },
                  ),
                ],
              ),
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: RepaintBoundary(
                key: _cardKey,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 28, offset: const Offset(0, 12))],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                        decoration: BoxDecoration(gradient: LinearGradient(colors: grad)),
                        child: Text(
                          widget.message.promptText,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800),
                        ),
                      ),
                      Container(
                        width: double.infinity,
                        constraints: const BoxConstraints(minHeight: 115),
                        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 28),
                        alignment: Alignment.center,
                        color: Colors.white,
                        child: Text(
                          widget.message.body,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF111827)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton.outlined(
                  icon: _saving
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.camera_alt_outlined),
                  onPressed: _saving ? null : _saveCardToGallery,
                ),
                const SizedBox(width: 14),
                GestureDetector(
                  onTap: () => setState(() => _gradIdx++),
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.16), blurRadius: 8)],
                      gradient: const SweepGradient(
                        colors: [Colors.red, Colors.orange, Colors.yellow, Colors.green, Colors.blue, Colors.purple, Colors.red],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                IconButton.outlined(
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  onPressed: () async {
                    await ApiClient.instance.deleteMessage(widget.message.id);
                    widget.onChanged();
                    if (context.mounted) Navigator.pop(context);
                  },
                ),
              ],
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
              child: Column(
                children: [
                  if (widget.isAdmin) ...[
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(colors: [Color(0xFFFF1E78), Color(0xFFFF5A36)]),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: ElevatedButton(
                          onPressed: _hintsLoading ? null : _seeHints,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                          ),
                          child: _hintsLoading
                              ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3))
                              : const Text('see hints', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton.icon(
                      onPressed: _sharing ? null : _shareReplyCard,
                      icon: const Icon(Icons.camera_alt_outlined),
                      label: Text(_sharing ? 'جاري التجهيز...' : 'رد', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.black,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
