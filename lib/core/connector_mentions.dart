class ConnectorMentionMatch {
  const ConnectorMentionMatch({
    required this.start,
    required this.end,
    required this.query,
  });

  final int start;
  final int end;
  final String query;
}

/// Shared, deliberately exact parsing for connector mentions in the chat composer.
class ConnectorMentionParser {
  static const providers = <String>{
    'google',
    'microsoft',
    'github',
    'notion',
    'figma',
    'vercel',
    'supabase',
    'linear',
  };
  static const aliases = <String, String>{'supabse': 'supabase'};

  static String canonicalProvider(String value) {
    final normalized = value.toLowerCase();
    return aliases[normalized] ?? normalized;
  }

  static ConnectorMentionMatch? activeAtCursor(String text, int cursor) {
    if (cursor < 0 || cursor > text.length) return null;
    final match = RegExp(
      r'(^|\s)@([A-Za-z0-9_-]*)$',
    ).firstMatch(text.substring(0, cursor));
    if (match == null) return null;
    final prefix = match.group(1) ?? '';
    return ConnectorMentionMatch(
      start: match.start + prefix.length,
      end: cursor,
      query: (match.group(2) ?? '').toLowerCase(),
    );
  }

  /// Returns only complete, supported connector IDs. Partial input such as
  /// `@supab` is intentionally ignored.
  static List<String> parse(String text) {
    final found = <String>{};
    for (final match in RegExp(r'(^|\s)@([A-Za-z0-9_-]+)\b').allMatches(text)) {
      final provider = canonicalProvider(match.group(2) ?? '');
      if (providers.contains(provider)) found.add(provider);
    }
    return List.unmodifiable(found);
  }
}
