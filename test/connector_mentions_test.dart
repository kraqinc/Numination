import 'package:flutter_test/flutter_test.dart';
import 'package:numination/core/connector_mentions.dart';

void main() {
  group('ConnectorMentionParser', () {
    test('recognizes complete exact provider mentions case-insensitively', () {
      expect(ConnectorMentionParser.parse('Usa @SuPaBaSe y @GITHUB.'), [
        'supabase',
        'github',
      ]);
    });

    test('maps the common Supabase typo to the canonical provider ID', () {
      expect(ConnectorMentionParser.parse('Abre @supabse'), ['supabase']);
    });

    test('ignores incomplete and lookalike mentions', () {
      expect(ConnectorMentionParser.parse('@supab @supabasex'), isEmpty);
    });

    test('finds the active mention at a cursor in the middle of the text', () {
      final active = ConnectorMentionParser.activeAtCursor(
        'hola @sup y sigue',
        9,
      );
      expect(active?.query, 'sup');
      expect(active?.start, 5);
      expect(active?.end, 9);
    });
  });
}
