class SupTemplate {
  final String id;
  final String badge;
  final String prompt;
  final String slug;
  final List<int> gradientColors;

  SupTemplate({
    required this.id,
    required this.badge,
    required this.prompt,
    required this.slug,
    required this.gradientColors,
  });

  factory SupTemplate.fromJson(Map<String, dynamic> json) {
    final grads = (json['gradient'] as List?) ?? ['#FF1E78', '#FF7B1C'];
    return SupTemplate(
      id: json['id']?.toString() ?? 'default',
      badge: json['badge']?.toString() ?? '',
      prompt: json['prompt']?.toString() ?? 'أرسل لي رسائل دون الكشف عن هويتك!',
      slug: json['slug']?.toString() ?? '',
      gradientColors: grads.map((hex) {
        final clean = hex.toString().replaceFirst('#', '');
        return int.tryParse('FF$clean', radix: 16) ?? 0xFFFF1E78;
      }).toList(),
    );
  }
}

class SupUser {
  final String id;
  final String username;
  final String displayName;
  final String email;
  final String createdAt;
  final String role;
  final bool isPro;
  final bool isBanned;
  final bool isPaused;
  final String avatarUrl;
  final String cardPhotoUrl;
  final List<String> hiddenWords;
  final List<String> blockedSenders;
  final Map<String, dynamic> settings;
  final Map<String, dynamic> customPrompts;
  final int messageCount;

  SupUser({
    required this.id,
    required this.username,
    required this.displayName,
    this.email = '',
    this.createdAt = '',
    required this.role,
    required this.isPro,
    required this.isBanned,
    required this.isPaused,
    required this.avatarUrl,
    required this.cardPhotoUrl,
    required this.hiddenWords,
    required this.blockedSenders,
    required this.settings,
    required this.customPrompts,
    this.messageCount = 0,
  });

  bool get isAdmin => role == 'admin';

  factory SupUser.fromJson(Map<String, dynamic> json) {
    return SupUser(
      id: json['id']?.toString() ?? '',
      username: json['username']?.toString() ?? '',
      displayName: json['displayName']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      createdAt: json['createdAt']?.toString() ?? '',
      role: json['role']?.toString() ?? 'user',
      isPro: json['isPro'] == true,
      isBanned: json['isBanned'] == true,
      isPaused: json['isPaused'] == true,
      avatarUrl: json['avatarUrl']?.toString() ?? '',
      cardPhotoUrl: json['cardPhotoUrl']?.toString() ?? '',
      hiddenWords: ((json['hiddenWords'] as List?) ?? []).map((e) => e.toString()).toList(),
      blockedSenders: ((json['blockedSenders'] as List?) ?? []).map((e) => e.toString()).toList(),
      settings: Map<String, dynamic>.from((json['settings'] as Map?) ?? {}),
      customPrompts: Map<String, dynamic>.from((json['customPrompts'] as Map?) ?? {}),
      messageCount: (json['messageCount'] as num?)?.toInt() ?? 0,
    );
  }
}

class SenderHints {
  final String senderToken;
  final String ipHash;
  final String senderAlias;
  final String senderHint;
  final List<String> matchedUsernames;
  final List<Map<String, dynamic>> previousMessages;
  final String senderHandle;
  final String senderAvatarEmoji;
  final String software;
  final String isp;
  final String sentFrom;
  final String locationLabel;
  final double lat;
  final double lon;
  final String capturedAt;
  final String? rawIpForAdmin;
  final int viewsCount;
  final int messagesSentToYou;
  final int totalMessages;
  final int friendsCount;

  SenderHints({
    this.senderToken = '',
    this.ipHash = '',
    this.senderAlias = '',
    this.senderHint = '',
    this.matchedUsernames = const [],
    this.previousMessages = const [],
    required this.senderHandle,
    required this.senderAvatarEmoji,
    required this.software,
    required this.isp,
    required this.sentFrom,
    required this.locationLabel,
    required this.lat,
    required this.lon,
    required this.capturedAt,
    this.rawIpForAdmin,
    required this.viewsCount,
    required this.messagesSentToYou,
    required this.totalMessages,
    required this.friendsCount,
  });

  factory SenderHints.fromJson(Map<String, dynamic> json) {
    final stats = (json['stats'] as Map?) ?? {};
    return SenderHints(
      senderToken: json['senderToken']?.toString() ?? '',
      ipHash: json['ipHash']?.toString() ?? '',
      senderAlias: json['senderAlias']?.toString() ?? '',
      senderHint: json['senderHint']?.toString() ?? '',
      matchedUsernames: ((json['matchedUsernames'] as List?) ?? []).map((e) => e.toString()).toList(),
      previousMessages: ((json['previousMessages'] as List?) ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(),
      senderHandle: json['senderHandle']?.toString() ?? '@anonymous',
      senderAvatarEmoji: json['senderAvatarEmoji']?.toString() ?? '🎭',
      software: json['software']?.toString() ?? 'Unknown',
      isp: json['isp']?.toString() ?? 'Unknown ISP',
      sentFrom: json['sentFrom']?.toString() ?? 'Web Browser',
      locationLabel: json['locationLabel']?.toString() ?? 'Unknown',
      lat: (json['lat'] as num?)?.toDouble() ?? 33.3152,
      lon: (json['lon'] as num?)?.toDouble() ?? 44.3661,
      capturedAt: json['capturedAt']?.toString() ?? '',
      rawIpForAdmin: json['rawIpForAdmin']?.toString(),
      viewsCount: (stats['viewsCount'] as num?)?.toInt() ?? 1,
      messagesSentToYou: (stats['messagesSentToYou'] as num?)?.toInt() ?? 1,
      totalMessages: (stats['totalMessages'] as num?)?.toInt() ?? 1,
      friendsCount: (stats['friendsCount'] as num?)?.toInt() ?? 0,
    );
  }
}

class SupMessage {
  final String id;
  final String recipientUsername;
  final String templateId;
  final String promptText;
  final String body;
  final String senderHint;
  bool isRead;
  final String sentAt;
  final String senderHandle;
  final String senderAvatarEmoji;
  final SenderHints? hints;

  SupMessage({
    required this.id,
    required this.recipientUsername,
    required this.templateId,
    required this.promptText,
    required this.body,
    this.senderHint = '',
    required this.isRead,
    required this.sentAt,
    required this.senderHandle,
    required this.senderAvatarEmoji,
    this.hints,
  });

  factory SupMessage.fromJson(Map<String, dynamic> json) {
    return SupMessage(
      id: json['id']?.toString() ?? '',
      recipientUsername: json['recipientUsername']?.toString() ?? '',
      templateId: json['templateId']?.toString() ?? 'default',
      promptText: json['promptText']?.toString() ?? 'أرسل لي رسائل دون الكشف عن هويتك!',
      body: json['body']?.toString() ?? '',
      senderHint: json['senderHint']?.toString() ?? '',
      isRead: json['isRead'] == true,
      sentAt: json['sentAt']?.toString() ?? '',
      senderHandle: json['senderHandle']?.toString() ?? '@anonymous',
      senderAvatarEmoji: json['senderAvatarEmoji']?.toString() ?? '🎭',
      hints: json['hints'] is Map<String, dynamic>
          ? SenderHints.fromJson(json['hints'] as Map<String, dynamic>)
          : (json['hints'] is Map ? SenderHints.fromJson(Map<String, dynamic>.from(json['hints'] as Map)) : null),
    );
  }
}

class SupView {
  final String id;
  final String displayTitle;
  final String avatarEmoji;
  final String viewedAt;
  final SenderHints? hints;

  SupView({
    required this.id,
    required this.displayTitle,
    required this.avatarEmoji,
    required this.viewedAt,
    this.hints,
  });

  factory SupView.fromJson(Map<String, dynamic> json) {
    return SupView(
      id: json['id']?.toString() ?? '',
      displayTitle: json['displayTitle']?.toString() ?? 'New View!',
      avatarEmoji: json['avatarEmoji']?.toString() ?? '👀',
      viewedAt: json['viewedAt']?.toString() ?? '',
      hints: json['hints'] is Map
          ? SenderHints.fromJson(Map<String, dynamic>.from(json['hints'] as Map))
          : null,
    );
  }
}
