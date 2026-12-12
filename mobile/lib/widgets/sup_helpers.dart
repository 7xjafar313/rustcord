import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';

const List<List<Color>> kStoryGradients = [
  [Color(0xFFFF1E78), Color(0xFFFF7B1C)],
  [Color(0xFF2E38C6), Color(0xFF8338EC)],
  [Color(0xFF5E17EB), Color(0xFFFF2E93)],
  [Color(0xFF0EA5E9), Color(0xFF6366F1)],
  [Color(0xFF10B981), Color(0xFF059669)],
  [Color(0xFF111827), Color(0xFF4B5563)],
];

Uint8List? decodeDataUrl(String url) {
  if (!url.startsWith('data:image')) return null;
  final comma = url.indexOf(',');
  if (comma == -1) return null;
  try {
    return base64Decode(url.substring(comma + 1));
  } catch (_) {
    return null;
  }
}

ImageProvider? supImageProvider(String url) {
  if (url.isEmpty) return null;
  final bytes = decodeDataUrl(url);
  if (bytes != null) return MemoryImage(bytes);
  if (url.startsWith('http')) return NetworkImage(url);
  return null;
}

String formatRelativeTime(String iso) {
  if (iso.isEmpty) return '';
  final dt = DateTime.tryParse(iso);
  if (dt == null) return '';
  final diff = DateTime.now().difference(dt);
  if (diff.inSeconds < 60) return 'منذ لحظات';
  if (diff.inMinutes < 60) return 'منذ ${diff.inMinutes} دقيقة';
  if (diff.inHours < 24) return 'منذ ${diff.inHours} ساعة';
  return 'منذ ${diff.inDays} يوم';
}

void showSupToast(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold)),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        duration: const Duration(seconds: 2),
      ),
    );
}
