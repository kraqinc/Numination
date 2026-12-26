import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/api.dart';

class SharedChat {
  const SharedChat({
    required this.id,
    required this.ownerId,
    required this.title,
    required this.maxMembers,
    required this.createdAt,
    required this.membersCount,
    required this.myRole,
  });

  final String id;
  final String ownerId;
  final String title;
  final int maxMembers;
  final DateTime createdAt;
  final int membersCount;
  final String myRole;

  bool get canManage => myRole == 'owner' || myRole == 'admin';
  bool get isOwner => myRole == 'owner';

  factory SharedChat.fromJson(
    Map<String, dynamic> json, {
    required String currentUserId,
  }) {
    final memberships = (json['shared_chat_members'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);

    final ownMembership = memberships.where(
      (item) => item['user_id']?.toString() == currentUserId,
    );

    return SharedChat(
      id: json['id']?.toString() ?? '',
      ownerId: json['owner_id']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Chat grupal',
      maxMembers: (json['max_members'] as num?)?.toInt() ?? 10,
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now(),
      membersCount: memberships.length,
      myRole: ownMembership.isEmpty
          ? 'member'
          : ownMembership.first['role']?.toString() ?? 'member',
    );
  }
}

class SharedChatMember {
  const SharedChatMember({
    required this.userId,
    required this.name,
    required this.role,
    required this.joinedAt,
    this.avatarUrl,
  });

  final String userId;
  final String name;
  final String role;
  final DateTime joinedAt;
  final String? avatarUrl;

  factory SharedChatMember.fromJson(Map<String, dynamic> json) {
    return SharedChatMember(
      userId: json['user_id']?.toString() ?? '',
      name: json['display_name']?.toString().trim().isNotEmpty == true
          ? json['display_name'].toString()
          : 'Usuario',
      role: json['member_role']?.toString() ?? 'member',
      joinedAt: DateTime.tryParse(json['joined_at']?.toString() ?? '') ??
          DateTime.now(),
      avatarUrl: json['avatar_url']?.toString(),
    );
  }
}

class SharedChatInvite {
  const SharedChatInvite({
    required this.token,
    required this.expiresAt,
  });

  final String token;
  final DateTime expiresAt;
}

class SharedChatService {
  SharedChatService([SupabaseClient? client])
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  String? get currentUserId => _client.auth.currentUser?.id;

  Future<bool> hasBusinessAccess() async {
    final response = await ApiClient.get('/auth/me');
    final data = ApiClient.decode(response);
    final user = data is Map ? data['user'] : null;
    final plan = user is Map ? user['plan']?.toString() : null;
    return plan?.trim().toLowerCase() == 'business';
  }

  Future<List<SharedChat>> listChats() async {
    if (!await hasBusinessAccess()) {
      throw StateError('BUSINESS_PLAN_REQUIRED');
    }
    final userId = currentUserId;
    if (userId == null) throw StateError('AUTHENTICATION_REQUIRED');

    final rows = await _client
        .from('shared_chats')
        .select(
          'id, owner_id, title, max_members, created_at, updated_at, '
          'archived_at, shared_chat_members!shared_chat_members_chat_id_fkey'
          '(user_id, role)',
        )
        .isFilter('archived_at', null)
        .order('created_at', ascending: false);

    return rows
        .map(
          (row) => SharedChat.fromJson(
            Map<String, dynamic>.from(row),
            currentUserId: userId,
          ),
        )
        .toList(growable: false);
  }

  Future<String> createChat(String title) async {
    final result = await _client.rpc(
      'create_shared_chat',
      params: {'p_title': title.trim()},
    );
    final id = result?.toString() ?? '';
    if (id.isEmpty) throw StateError('SHARED_CHAT_CREATE_FAILED');
    return id;
  }

  Future<List<SharedChatMember>> getMembers(String chatId) async {
    final result = await _client.rpc(
      'get_shared_chat_members',
      params: {'p_chat_id': chatId},
    );
    final rows = (result as List? ?? const []);
    return rows
        .whereType<Map>()
        .map(
          (row) => SharedChatMember.fromJson(
            Map<String, dynamic>.from(row),
          ),
        )
        .toList(growable: false);
  }

  Stream<List<Map<String, dynamic>>> watchMessages(String chatId) {
    return _client
        .from('shared_chat_messages')
        .stream(primaryKey: ['id'])
        .eq('chat_id', chatId)
        .order('created_at')
        .map(
          (rows) => rows
              .map((row) => Map<String, dynamic>.from(row))
              .toList(growable: false),
        );
  }

  Future<void> sendMessage({
    required String chatId,
    required String content,
  }) async {
    final userId = currentUserId;
    if (userId == null) throw StateError('AUTHENTICATION_REQUIRED');

    await _client.from('shared_chat_messages').insert({
      'chat_id': chatId,
      'sender_id': userId,
      'kind': 'text',
      'content': content.trim(),
      'attachments': <dynamic>[],
      'metadata': <String, dynamic>{},
    });
  }

  Future<SharedChatInvite> createInvite({
    required String chatId,
    required int maxUses,
  }) async {
    final result = await _client.rpc(
      'create_shared_chat_invite',
      params: {
        'p_chat_id': chatId,
        'p_expires_in_hours': 168,
        'p_max_uses': maxUses,
      },
    );

    final rows = (result as List? ?? const []);
    if (rows.isEmpty || rows.first is! Map) {
      throw StateError('INVITE_CREATE_FAILED');
    }

    final row = Map<String, dynamic>.from(rows.first as Map);
    final token = row['invite_token']?.toString() ?? '';
    final expiresAt = DateTime.tryParse(
      row['invite_expires_at']?.toString() ?? '',
    );

    if (token.isEmpty || expiresAt == null) {
      throw StateError('INVITE_CREATE_FAILED');
    }

    return SharedChatInvite(token: token, expiresAt: expiresAt);
  }

  Future<String> joinChat(String value) async {
    final token = extractInviteToken(value);
    if (token.isEmpty) throw StateError('INVITE_INVALID_OR_EXPIRED');

    final result = await _client.rpc(
      'join_shared_chat',
      params: {'p_token': token},
    );
    final chatId = result?.toString() ?? '';
    if (chatId.isEmpty) throw StateError('INVITE_INVALID_OR_EXPIRED');
    return chatId;
  }

  Future<void> leaveChat(String chatId) async {
    await _client.rpc(
      'leave_shared_chat',
      params: {'p_chat_id': chatId},
    );
  }

  Future<void> removeMember({
    required String chatId,
    required String userId,
  }) async {
    await _client.rpc(
      'remove_shared_chat_member',
      params: {
        'p_chat_id': chatId,
        'p_user_id': userId,
      },
    );
  }

  static String extractInviteToken(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return '';

    final uri = Uri.tryParse(trimmed);
    final fromQuery = uri?.queryParameters['token'];
    if (fromQuery != null && fromQuery.trim().isNotEmpty) {
      return fromQuery.trim();
    }

    if (trimmed.startsWith('numination://')) return '';
    return trimmed;
  }

  static bool isBusinessPlanRequired(Object error) =>
      error.toString().toUpperCase().contains('BUSINESS_PLAN_REQUIRED');

  static String friendlyError(Object error, {required bool english}) {
    final raw = error.toString().toUpperCase();

    if (raw.contains('BUSINESS_PLAN_REQUIRED')) {
      return english
          ? 'Creating shared chats requires an active Business plan.'
          : 'Crear chats compartidos requiere un plan Business activo.';
    }
    if (raw.contains('INVITE_INVALID_OR_EXPIRED')) {
      return english
          ? 'This invite code is invalid or has expired.'
          : 'El código no es válido o ya venció.';
    }
    if (raw.contains('SHARED_CHAT_FULL') ||
        raw.contains('INVITE_USES_EXCEED_REMAINING_CAPACITY')) {
      return english
          ? 'This group has reached its 10-member limit.'
          : 'Este grupo alcanzó el límite de 10 integrantes.';
    }
    if (raw.contains('CHAT_ADMIN_REQUIRED')) {
      return english
          ? 'Only group admins can perform this action.'
          : 'Solo los administradores pueden realizar esta acción.';
    }
    if (raw.contains('NOT_A_CHAT_MEMBER') ||
        raw.contains('CHAT_MEMBERSHIP_REQUIRED')) {
      return english
          ? 'You are no longer a member of this group.'
          : 'Ya no formas parte de este grupo.';
    }
    if (raw.contains('AUTHENTICATION_REQUIRED')) {
      return english
          ? 'Your session expired. Sign in again.'
          : 'Tu sesión expiró. Inicia sesión de nuevo.';
    }
    return english
        ? 'Something went wrong. Check your connection and try again.'
        : 'Ocurrió un error. Comprueba tu conexión e inténtalo de nuevo.';
  }
}
