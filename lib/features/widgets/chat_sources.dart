import 'package:flutter/material.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/error_messages.dart';
import '../../core/theme.dart';

class ChatSources extends StatelessWidget {
  const ChatSources({super.key, required this.sources, required this.palette});

  final List<Map<String, dynamic>> sources;
  final AppPalette palette;

  List<Map<String, String>> get _validSources => sources
      .map((source) {
        final url = source['url']?.toString().trim() ?? '';
        final uri = Uri.tryParse(url);
        if (uri == null ||
            !const {'http', 'https'}.contains(uri.scheme.toLowerCase()) ||
            uri.host.isEmpty ||
            uri.userInfo.isNotEmpty) {
          return null;
        }
        return <String, String>{
          'title': source['title']?.toString().trim().isNotEmpty == true
              ? source['title'].toString().trim()
              : uri.host,
          'url': uri.toString(),
          'snippet': source['snippet']?.toString().trim() ?? '',
        };
      })
      .whereType<Map<String, String>>()
      .take(8)
      .toList(growable: false);

  Future<void> _open(String value) async {
    final uri = Uri.tryParse(value);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final items = _validSources;
    if (items.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 7),
          child: Text(
            AppErrorMessages.isEnglish ? 'Sources' : 'Fuentes',
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: .25,
            ),
          ),
        ),
        for (final source in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Material(
              color: palette.surfaceAlt.withValues(alpha: .7),
              borderRadius: BorderRadius.circular(13),
              child: InkWell(
                onTap: () => _open(source['url']!),
                borderRadius: BorderRadius.circular(13),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(color: palette.border),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.globe,
                        size: 15,
                        color: palette.textSecondary,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              source['title']!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: palette.textPrimary,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (source['snippet']!.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(
                                source['snippet']!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: palette.textSecondary,
                                  fontSize: 11,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        LucideIcons.externalLink,
                        size: 14,
                        color: palette.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
