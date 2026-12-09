import 'package:flutter/material.dart';
import 'package:flutter_highlight/flutter_highlight.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:numination/core/theme.dart';
import 'package:numination/core/models.dart';
import 'package:numination/features/screens/numi_voice_screen.dart';
import 'package:numination/features/widgets/chat_sources.dart';
import 'package:numination/features/widgets/ai_response.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

void main() {
  const longText = 'Texto de una respuesta extensa para validar el flujo. ';
  final palette = AppPalette.of(AppThemeMode.light);

  testWidgets('renders long GFM tables, math and highlighted code', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    final content =
        '''
# Respuesta extensa

${longText * 120}

| Plataforma | Compatible |
| :-- | --: |
| Android | Sí |
| Web | Sí |

La fórmula es \$x^2 + y^2 = z^2\$.

> Cita importante.

```dart
final result = 42;
```
''';

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(palette),
        home: Scaffold(
          body: SingleChildScrollView(
            child: AiResponse(text: content, palette: palette),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Respuesta extensa'), findsOneWidget);
    expect(find.text('dart'), findsOneWidget);
    expect(find.text('Android'), findsOneWidget);
    expect(find.text('Cita importante.'), findsOneWidget);
    expect(find.byType(SelectableText), findsNothing);
    expect(find.byType(HighlightView), findsOneWidget);
  });

  testWidgets('updates progressively without losing a partial code fence', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    var content = '# Numi';
    late StateSetter update;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(palette),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return SingleChildScrollView(
                child: AiResponse(text: content, palette: palette),
              );
            },
          ),
        ),
      ),
    );
    expect(find.text('Numi'), findsOneWidget);

    update(() {
      content = '# Numi\n\nRespuesta parcial.\n\n~~~js\nconst value = 1;';
    });
    await tester.pumpAndSettle();
    expect(find.text('js'), findsOneWidget);
    expect(find.byType(HighlightView), findsOneWidget);

    update(() {
      content += '\n~~~';
    });
    await tester.pumpAndSettle();
    expect(find.byType(HighlightView), findsOneWidget);
  });

  testWidgets('voice opens ready instead of reporting an initial error', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildTheme(palette),
          home: NumiVoiceScreen(
            speech: stt.SpeechToText(),
            speechAvailable: false,
            localeId: 'es_CO',
            onSendPrompt: (_) async => 'Respuesta',
            onCancelResponse: () {},
            onSpeechHandlersChanged: (_, _) {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Listo para hablar'), findsOneWidget);
    expect(find.text('Error'), findsNothing);
  });

  testWidgets('keeps source URLs from history and renders clickable cards', (
    tester,
  ) async {
    final message = ChatMessageDto.fromJson({
      'id': 'message-1',
      'chatId': 'chat-1',
      'role': 'assistant',
      'content': 'Respuesta con referencia.',
      'createdAt': '2026-12-09T12:00:00Z',
      'sources': [
        {
          'title': 'Numi Docs',
          'url': 'https://example.com/docs',
          'snippet': 'Documentación de referencia.',
        },
      ],
    });
    expect(message.sources.single['url'], 'https://example.com/docs');

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(palette),
        home: Scaffold(
          body: ChatSources(sources: message.sources, palette: palette),
        ),
      ),
    );

    expect(find.text('Numi Docs'), findsOneWidget);
    expect(find.text('Documentación de referencia.'), findsOneWidget);
  });
}
