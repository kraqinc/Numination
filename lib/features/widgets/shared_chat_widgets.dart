import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../services/shared_chat_service.dart';

class SharedChatAvatar extends StatelessWidget {
  const SharedChatAvatar({
    super.key,
    this.size = 48,
    this.iconSize = 23,
  });

  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(size * 0.32),
        border: Border.all(
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.2),
        ),
      ),
      child: Icon(
        Icons.groups_2_rounded,
        size: iconSize,
        color: Theme.of(context).colorScheme.primary,
      ),
    );
  }
}

class SharedChatCard extends StatelessWidget {
  const SharedChatCard({
    super.key,
    required this.chat,
    required this.palette,
    required this.onTap,
  });

  final SharedChat chat;
  final AppPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final english = Localizations.localeOf(context).languageCode == 'en';
    final role = switch (chat.myRole) {
      'owner' => english ? 'Owner' : 'Propietario',
      'admin' => 'Admin',
      _ => english ? 'Member' : 'Miembro',
    };

    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: palette.border),
          ),
          child: Row(
            children: [
              const SharedChatAvatar(size: 52, iconSize: 25),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      chat.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      chat.membersCount.toString() +
                          ' / ' +
                          chat.maxMembers.toString() +
                          ' ' +
                          (english ? 'members' : 'integrantes'),
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _RoleTag(label: role, palette: palette),
                        const SizedBox(width: 8),
                        Text(
                          _formatDate(chat.createdAt, english),
                          style: TextStyle(
                            color: palette.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                color: palette.textSecondary,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDate(DateTime value, bool english) {
    final now = DateTime.now();
    final date = value.toLocal();
    if (now.difference(date).inDays == 0) {
      return english ? 'Today' : 'Hoy';
    }
    if (now.difference(date).inDays == 1) {
      return english ? 'Yesterday' : 'Ayer';
    }
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year}';
  }
}

class SharedChatPanel extends StatelessWidget {
  const SharedChatPanel({
    super.key,
    required this.palette,
    required this.child,
    this.padding = const EdgeInsets.all(18),
  });

  final AppPalette palette;
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: palette.border),
      ),
      child: child,
    );
  }
}

class SharedChatEmptyState extends StatelessWidget {
  const SharedChatEmptyState({
    super.key,
    required this.palette,
    required this.title,
    required this.description,
    this.icon = Icons.forum_outlined,
  });

  final AppPalette palette;
  final String title;
  final String description;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: palette.surfaceAlt,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Icon(icon, size: 31, color: palette.textSecondary),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 7),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 300),
              child: Text(
                description,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: palette.textSecondary,
                  height: 1.45,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoleTag extends StatelessWidget {
  const _RoleTag({required this.label, required this.palette});

  final String label;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: palette.surfaceAlt,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: palette.textSecondary,
          fontSize: 10,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
