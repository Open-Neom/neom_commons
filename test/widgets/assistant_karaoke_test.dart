import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neom_commons/ui/widgets/assistant/assistant_karaoke.dart';

void main() {
  const accent = Color(0xFF46F0EF);
  const sentence = 'La comunidad abre caminos para compartir lo que sabemos.';
  const longAnswer = '$sentence $sentence $sentence $sentence';
  final viewport = find.byKey(const ValueKey('assistant-karaoke-scroll'));

  Future<void> show(
    WidgetTester tester, {
    String text = longAnswer,
    bool speaking = true,
    double progress = 0,
    int? word,
    double height = 149,
    double scale = 1,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: SizedBox(
              width: 280,
              height: height,
              child: AssistantKaraoke(
                text: text,
                progress: progress,
                activeWordIndex: word,
                speaking: speaking,
                accent: accent,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  ScrollPosition position(WidgetTester tester) =>
      tester.widget<SingleChildScrollView>(viewport).controller!.position;

  Iterable<String> highlighted(WidgetTester tester) sync* {
    final richText = find.descendant(
      of: viewport,
      matching: find.byType(RichText),
    );
    for (final rich in tester.widgetList<RichText>(richText)) {
      final root = rich.text as TextSpan;
      for (final span in root.children ?? const <InlineSpan>[]) {
        if (span is TextSpan &&
            span.style?.color == accent &&
            span.style?.shadows?.isNotEmpty == true) {
          yield span.text!;
        }
      }
    }
  }

  testWidgets('Highlights visible words and accepts exact playback timing', (
    tester,
  ) async {
    const text = '¡**Hola**! Mi nombre es Blup.';
    await show(tester, text: text);
    expect(highlighted(tester), ['¡Hola!']);
    await show(tester, text: text, progress: .5);
    expect(highlighted(tester), ['nombre']);
    await show(tester, text: text, progress: 1);
    expect(highlighted(tester), ['Blup.']);
    await show(tester, text: text, progress: .95, word: 1);
    expect(highlighted(tester), ['Mi']);
    await show(tester, text: text, progress: double.nan);
    expect(highlighted(tester), ['¡Hola!']);
    await show(tester, text: text, word: -1);
    expect(highlighted(tester), isEmpty);
    await show(tester, text: '');
    expect(viewport, findsNothing);
  });

  testWidgets('Reading continues after speech without losing the last line', (
    tester,
  ) async {
    await show(tester);
    await show(tester, progress: 1);
    final end = position(tester).maxScrollExtent;
    expect(end, greaterThan(0));
    expect(position(tester).pixels, closeTo(end, 1));
    await show(tester, speaking: false);
    expect(position(tester).pixels, closeTo(end, 1));
    expect(highlighted(tester), isEmpty);
    await tester.drag(viewport, const Offset(0, 94));
    await tester.pumpAndSettle();
    expect(position(tester).pixels, lessThan(end));
    await show(tester, text: sentence, speaking: false);
    expect(position(tester).pixels, 0);
  });

  testWidgets('Tight and accessible cards keep the active word in view', (
    tester,
  ) async {
    for (final height in [208.0, 94.0, 28.0, 54.0]) {
      await show(tester, progress: .75, height: height, scale: 1.45);
      expect(highlighted(tester), ['La']);
      expect(tester.getSize(viewport).height, lessThanOrEqualTo(height));
      expect(tester.takeException(), isNull);
    }
  });
}
