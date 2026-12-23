@TestOn('browser')
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart' show debugPrintSynchronously;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neom_commons/ui/widgets/images/handled_cached_network_image.dart';
import 'package:neom_commons/ui/widgets/images/web_network_image_impl.dart';

// Real browser-decodable raster GIF image, with no HTTP server or external network.
String imageUrl(String name) =>
    'data:image/gif;base64,R0lGODlhAQABAIAAAP///wAAACH5BAEAAAAALAAAAAABAAEAAAICRAEAOw==#$name';

void phase(String value) =>
    debugPrintSynchronously('Image retry fixture: $value');

JSObject _createDomImg() {
  final doc = globalContext['document']! as JSObject;
  return doc.callMethod<JSObject>('createElement'.toJS, 'img'.toJS);
}

void _dispatchDomEvent(JSObject target, String type) {
  final eventCtor = globalContext['Event']! as JSFunction;
  final event = eventCtor.callAsConstructor<JSObject>(type.toJS);
  target.callMethod<JSBoolean>('dispatchEvent'.toJS, event);
}

String? _getSrcAttribute(JSObject img) {
  final raw = img.callMethod<JSAny?>('getAttribute'.toJS, 'src'.toJS);
  return raw != null && raw.isA<JSString>() ? (raw as JSString).toDart : null;
}

Future<void> waitForBrowserDecode(
  WidgetTester tester,
  JSObject image,
) async {
  await tester.runAsync(() async {
    final elapsed = Stopwatch()..start();
    while (true) {
      final completeVal = image['complete'];
      final widthVal = image['naturalWidth'];
      final complete =
          completeVal != null &&
          completeVal.isA<JSBoolean>() &&
          (completeVal as JSBoolean).toDart;
      final naturalWidth =
          widthVal != null && widthVal.isA<JSNumber>()
          ? (widthVal as JSNumber).toDartInt
          : 0;
      if (complete && naturalWidth > 0) break;
      if (elapsed.elapsed >= const Duration(seconds: 5)) {
        throw TestFailure(
          'Browser image did not decode within 5s '
          '(complete=$complete, naturalWidth=$naturalWidth).',
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  });
}

void main() {
  late List<JSObject> probes;
  late int errorsRemaining;

  setUp(() {
    probes = [];
    errorsRemaining = 1;
    debugWebNetworkImageProbeFactory = () {
      final image = _createDomImg();
      probes.add(image);
      if (errorsRemaining > 0) {
        errorsRemaining--;
        // Model a transient browser error before this valid image's real
        // decode event. A subsequent retry must let the browser load it.
        scheduleMicrotask(() => _dispatchDomEvent(image, 'error'));
      }
      return image;
    };
  });

  tearDown(() {
    debugWebNetworkImageProbeFactory = null;
    debugWebNetworkImageMaxConcurrentProbes = 6;
    debugWebNetworkImageProbeTimeout = const Duration(seconds: 25);
    resetWebNetworkImageStateForTesting();
  });

  for (final ownsTap in [false, true]) {
    testWidgets(
      'Retry reloads the same failed image and recovers with own tap=$ownsTap',
      (tester) async {
        final url = imageUrl('recover-$ownsTap');
        var ownTaps = 0;
        var parentTaps = 0;
        Widget subject() => MaterialApp(
          home: Scaffold(
            body: GestureDetector(
              onTap: () => parentTaps++,
              child: HandledCachedNetworkImage(
                url,
                height: 200,
                width: 200,
                enableFullScreen: false,
                function: ownsTap ? () => ownTaps++ : null,
                placeholder: const Text('Loading artwork'),
              ),
            ),
          ),
        );

        phase('own tap=$ownsTap: before initial pumpWidget');
        await tester.pumpWidget(subject());
        await tester.pump();
        phase('own tap=$ownsTap: initial failure rendered');
        expect(find.text('Failed to load'), findsOneWidget);
        expect(probes, hasLength(1));

        // Rebuilds and a revisit retain the failed outcome instead of
        // repeatedly requesting a broken image without a user action.
        await tester.pumpWidget(subject());
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(subject());
        await tester.pump();
        expect(probes, hasLength(1));
        expect(find.text('Retry (3)'), findsOneWidget);

        phase('own tap=$ownsTap: before Retry tap');
        await tester.tap(find.text('Retry (3)'));
        await tester.pump();
        phase('own tap=$ownsTap: Retry delivered');
        expect(probes, hasLength(2));
        expect(
          probes.map(_getSrcAttribute),
          everyElement(url),
        );
        expect(ownTaps, 0);
        expect(parentTaps, 0);

        // The second probe succeeds through the real browser image decoder.
        phase('own tap=$ownsTap: before real-zone decode wait');
        await waitForBrowserDecode(tester, probes.last);
        phase('own tap=$ownsTap: browser decode complete');
        await tester.pump();
        expect(find.text('Failed to load'), findsNothing);
        expect(find.text('Loading artwork'), findsNothing);
        expect(find.byType(HtmlElementView), findsOneWidget);

        await tester.tap(find.byType(HtmlElementView));
        await tester.pump();
        expect(ownTaps, ownsTap ? 1 : 0);
        expect(parentTaps, ownsTap ? 0 : 1);

        // Successful images continue to use the normal outcome cache.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(subject());
        expect(probes, hasLength(2));
        expect(find.byType(HtmlElementView), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
        phase('own tap=$ownsTap: completed');
      },
    );
  }

  testWidgets('manual retries are bounded and reset for a different image', (
    tester,
  ) async {
    errorsRemaining = 10;
    Widget subject(String url) => MaterialApp(
      home: Scaffold(
        body: HandledCachedNetworkImage(
          url,
          height: 200,
          width: 200,
          enableFullScreen: false,
          placeholder: const Text('Loading artwork'),
        ),
      ),
    );

    final url = imageUrl('bounded-retries');
    phase('budget: before initial pumpWidget');
    await tester.pumpWidget(subject(url));
    await tester.pump();
    for (var retries = 3; retries > 0; retries--) {
      await tester.tap(find.text('Retry ($retries)'));
      await tester.pump();
      await tester.pump();
    }
    expect(probes, hasLength(4));
    expect(find.text('Failed to load'), findsOneWidget);
    expect(find.textContaining('Retry ('), findsNothing);
    await tester.pump(const Duration(seconds: 30));
    expect(probes, hasLength(4));

    final nextUrl = imageUrl('new-image-new-budget');
    await tester.pumpWidget(subject(nextUrl));
    await tester.pump();
    expect(probes, hasLength(5));
    expect(_getSrcAttribute(probes.last), nextUrl);
    expect(find.text('Retry (3)'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    phase('budget: completed');
  });

  testWidgets(
    'late events from a previous image cannot replace a new failure',
    (tester) async {
      errorsRemaining = 2;
      Widget subject(String url) => MaterialApp(
        home: Scaffold(
          body: HandledCachedNetworkImage(
            url,
            height: 200,
            width: 200,
            enableFullScreen: false,
            placeholder: const Text('Loading artwork'),
          ),
        ),
      );

      phase('late events: before initial pumpWidget');
      await tester.pumpWidget(subject(imageUrl('old-event-source')));
      await tester.pump();
      final oldProbe = probes.single;
      final nextUrl = imageUrl('keep-new-failure');
      await tester.pumpWidget(subject(nextUrl));
      await tester.pump();
      expect(probes, hasLength(2));
      expect(find.text('Failed to load'), findsOneWidget);

      _dispatchDomEvent(oldProbe, 'load');
      await tester.pump();
      expect(find.text('Failed to load'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      phase('late events: completed');
      await tester.pumpWidget(subject(nextUrl));
      expect(probes, hasLength(2));
      expect(find.text('Failed to load'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'default real detached probe loads eagerly instead of stalling on shimmer',
    (tester) async {
      // Exercise the production _createHtmlImageElement() path without mocking.
      debugWebNetworkImageProbeFactory = null;
      final url = imageUrl('default-real-eager-probe');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HandledCachedNetworkImage(
              url,
              height: 200,
              width: 200,
              enableFullScreen: false,
              placeholder: const Text('Loading artwork'),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.runAsync(() async {
        final elapsed = Stopwatch()..start();
        while (find.byType(HtmlElementView).evaluate().isEmpty) {
          if (elapsed.elapsed >= const Duration(seconds: 5)) {
            throw TestFailure(
              'Default web probe stalled on placeholder for 5s '
              '(detached <img> may have loading="lazy").',
            );
          }
          await Future<void>.delayed(const Duration(milliseconds: 20));
          await tester.pump();
        }
      });

      expect(find.text('Loading artwork'), findsNothing);
      expect(find.text('Failed to load'), findsNothing);
      expect(find.byType(HtmlElementView), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'deduplicates simultaneous probes for the same URL and settles all widgets',
    (tester) async {
      errorsRemaining = 0;
      final url = imageUrl('shared-cover');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                HandledCachedNetworkImage(
                  url,
                  height: 120,
                  width: 80,
                  enableFullScreen: false,
                  placeholder: const Text('Loading A'),
                ),
                HandledCachedNetworkImage(
                  url,
                  height: 120,
                  width: 80,
                  enableFullScreen: false,
                  placeholder: const Text('Loading B'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();

      expect(probes, hasLength(1));
      await waitForBrowserDecode(tester, probes.single);
      await tester.pump();

      expect(find.text('Loading A'), findsNothing);
      expect(find.text('Loading B'), findsNothing);
      expect(find.byType(HtmlElementView), findsNWidgets(2));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'caps concurrent detached probes and drains queued images as slots free',
    (tester) async {
      errorsRemaining = 0;
      debugWebNetworkImageMaxConcurrentProbes = 2;
      final urls = List<String>.generate(
        5,
        (i) => imageUrl('queued-cover-$i'),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Wrap(
              children: [
                for (final u in urls)
                  HandledCachedNetworkImage(
                    u,
                    height: 80,
                    width: 60,
                    enableFullScreen: false,
                    placeholder: const Text('Queued'),
                  ),
              ],
            ),
          ),
        ),
      );

      // Only 2 probes start immediately; the remaining 3 wait in the queue.
      expect(probes, hasLength(2));

      await tester.runAsync(() async {
        final elapsed = Stopwatch()..start();
        while (find.byType(HtmlElementView).evaluate().length < urls.length) {
          if (elapsed.elapsed >= const Duration(seconds: 5)) {
            throw TestFailure(
              'Queued images did not finish draining within 5s '
              '(probes=${probes.length}, rendered=${find.byType(HtmlElementView).evaluate().length}).',
            );
          }
          await Future<void>.delayed(const Duration(milliseconds: 20));
          await tester.pump();
        }
      });

      expect(probes, hasLength(urls.length));
      expect(find.byType(HtmlElementView), findsNWidgets(urls.length));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
