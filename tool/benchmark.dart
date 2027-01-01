// How long one append takes as a message grows. Run: flutter test tool/benchmark.dart
// Debug mode in the test environment: compare the rows with each other, not with an app.
// ignore_for_file: avoid_print, deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stream_markdown/stream_markdown.dart';

const String _section = '''
## A heading

A paragraph with **bold**, *italic*, `code` and a [link](https://example.com) in it, long enough to
wrap onto a second line on a phone.

- one item
- another item with `code`

| Key | Value |
| --- | ---: |
| a | 1 |

```dart
void main() => print('hi');
```

''';

String _document(int bytes) => _section * (bytes ~/ _section.length + 1);

double _median(List<int> values) => (values..sort())[values.length ~/ 2] / 1000;

void main() {
  const sizes = [2, 20, 200];

  // Semantics is what a screen reader reads. Flutter updates it only while one is on.
  for (final semantics in [false, true]) {
    final name = semantics ? 'screen reader on' : 'screen reader off';
    testWidgets('append to a message of many blocks, $name', semanticsEnabled: semantics, (
      tester,
    ) async {
      for (final size in sizes) {
        final controller = StreamingMarkdownController(initialText: _document(size * 1024));
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(child: StreamingMarkdownView(controller: controller)),
            ),
          ),
        );
        final parse = <int>[];
        final frame = <int>[];
        for (var i = 0; i < 200; i++) {
          final watch = Stopwatch()..start();
          controller.append(i % 20 == 19 ? 'end.\n\n' : 'word ');
          parse.add(watch.elapsedMicroseconds);
          await tester.pump();
          frame.add(watch.elapsedMicroseconds);
        }
        print(
          '$name, $size KB, ${controller.blocks.length} blocks: '
          'parse ${_median(parse)} ms, parse and frame ${_median(frame)} ms',
        );
        await tester.pumpWidget(const SizedBox());
        controller.dispose();
      }
    });
  }

  test('append to one open code block', () {
    for (final size in sizes) {
      final parser = IncrementalMarkdownParser()
        ..append('```\n${'final value = 42;\n' * (size * 1024 ~/ 18)}');
      final times = <int>[];
      for (var i = 0; i < 100; i++) {
        final watch = Stopwatch()..start();
        parser.append('word ');
        times.add(watch.elapsedMicroseconds);
      }
      print('$size KB code block: parse ${_median(times)} ms');
    }
  });
}
