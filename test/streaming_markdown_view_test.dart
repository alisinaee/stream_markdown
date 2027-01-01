// package:flutter/material.dart is deprecated in Flutter >=3.47, but
// Flutter >=3.24 compatibility requires keeping it.
// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stream_markdown/stream_markdown.dart';

void main() {
  testWidgets('streams headings, lists, quotes, tables, and links',
      (tester) async {
    final controller = StreamingMarkdownController();
    addTearDown(controller.dispose);
    String? tappedUrl;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: StreamingMarkdownView(
              controller: controller,
              onLinkTap: (url) => tappedUrl = url,
              streamingCursor: const SizedBox(
                key: ValueKey<String>('cursor'),
                width: 6,
                height: 12,
              ),
            ),
          ),
        ),
      ),
    );

    controller.append('# Overview\n\nCheck **bold** and ');
    await tester.pump();
    expect(find.byKey(const ValueKey<String>('cursor')), findsOneWidget);
    expect(find.textContaining('Overview'), findsOneWidget);

    controller.append('[Docs](https://pub.dev).\n\n');
    controller.append('| Key | Value |\n| --- | --- |\n| SDK | Dart |\n\n');
    controller.append('> Note inside quote\n\n---\n\n- [x] Shipped\n');
    controller.complete();
    await tester.pump();

    expect(find.byKey(const ValueKey<String>('cursor')), findsNothing);
    expect(find.text('SDK'), findsOneWidget);
    expect(find.text('Dart'), findsOneWidget);
    expect(find.textContaining('Note inside quote'), findsOneWidget);
    expect(find.byIcon(Icons.check_box_rounded), findsOneWidget);
    expect(find.byType(Divider), findsOneWidget);
    expect(controller.frozenCount, greaterThanOrEqualTo(5));
    expect(tappedUrl, isNull);
  });

  testWidgets('invokes onLinkTap when tapping a rendered link', (tester) async {
    final controller = StreamingMarkdownController(
      initialText: '[Tap here](https://example.com/docs)',
      isComplete: true,
    );
    addTearDown(controller.dispose);
    String? tappedUrl;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StreamingMarkdownView(
            controller: controller,
            onLinkTap: (url) => tappedUrl = url,
          ),
        ),
      ),
    );

    final topLeft = tester.getTopLeft(find.text('Tap here'));
    await tester.tapAt(topLeft + const Offset(12, 8));
    await tester.pump();
    expect(tappedUrl, 'https://example.com/docs');
  });

  testWidgets('renders custom GenUI tool card via MarkdownBlockRegistry',
      (tester) async {
    final controller = StreamingMarkdownController();
    addTearDown(controller.dispose);
    final registry = MarkdownBlockRegistry(
      builders: <String, MarkdownCustomBlockBuilder>{
        'tool': (context, block, theme) => Card(
              key: const ValueKey<String>('tool-card'),
              child: Text(
                block.isComplete
                    ? 'done:${block.code}'
                    : 'loading:${block.code}',
              ),
            ),
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StreamingMarkdownView(
            controller: controller,
            registry: registry,
          ),
        ),
      ),
    );

    controller.append('```TOOL\nrun_tests');
    await tester.pump();
    expect(find.byKey(const ValueKey<String>('tool-card')), findsOneWidget);
    expect(find.text('loading:run_tests'), findsOneWidget);

    controller.append('\n```\n');
    await tester.pump();
    expect(find.text('done:run_tests'), findsOneWidget);
  });

  testWidgets('code block Copy button writes clipboard and calls onCopy',
      (tester) async {
    String? clipboardText;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          final args = call.arguments as Map<Object?, Object?>;
          clipboardText = args['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    final controller = StreamingMarkdownController(
      initialText: '```dart\nprint("hello");\n```\n',
      isComplete: true,
    );
    addTearDown(controller.dispose);
    String? copiedArg;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StreamingMarkdownView(
            controller: controller,
            onCopy: (code) => copiedArg = code,
          ),
        ),
      ),
    );

    expect(find.text('dart'), findsOneWidget);
    expect(find.text('Copy'), findsOneWidget);

    await tester.tap(find.text('Copy'));
    await tester.pump();

    expect(clipboardText, 'print("hello");');
    expect(copiedArg, 'print("hello");');
    expect(find.text('Copied'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1600));
    expect(find.text('Copy'), findsOneWidget);
  });

  testWidgets('keeps frozen block widget subtree stable across appends',
      (tester) async {
    final controller = StreamingMarkdownController();
    addTearDown(controller.dispose);
    var customBuilds = 0;
    final registry = MarkdownBlockRegistry(
      builders: <String, MarkdownCustomBlockBuilder>{
        'card': (context, block, theme) {
          customBuilds++;
          return Text('card:${block.code}');
        },
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StreamingMarkdownView(
            controller: controller,
            registry: registry,
          ),
        ),
      ),
    );

    controller.append('```card\nfrozen\n```\n');
    await tester.pump();
    expect(controller.frozenCount, 1);
    expect(customBuilds, 1);

    controller.append('Streaming ');
    await tester.pump();
    controller.append('more ');
    await tester.pump();
    controller.append('tokens.');
    await tester.pump();

    // The frozen custom block widget was reused from cache without rebuilding.
    expect(customBuilds, 1);
  });

  test('MarkdownBlockRegistry supports register, unregister, and merge', () {
    final first = MarkdownBlockRegistry(
      builders: <String, MarkdownCustomBlockBuilder>{
        'chart': (_, __, ___) => const SizedBox(),
      },
    );
    expect(first.hasBuilder(' CHART '), isTrue);

    final second = MarkdownBlockRegistry();
    second.register('form', (_, __, ___) => const SizedBox());
    expect(second.tags, contains('form'));

    final merged = first.merge(second);
    expect(merged.tags, containsAll(<String>['chart', 'form']));

    second.unregister('FORM');
    expect(second.hasBuilder('form'), isFalse);
  });

  test('StreamingMarkdownTheme supports copyWith and lerp', () {
    final light = StreamingMarkdownTheme.fromTheme(ThemeData.light());
    final dark = StreamingMarkdownTheme.fromTheme(ThemeData.dark());
    final modified = light.copyWith(blockSpacing: 20, copyLabel: 'Copy code');
    expect(modified.blockSpacing, 20);
    expect(modified.copyLabel, 'Copy code');

    final mid = light.lerp(dark, 0.5);
    expect(mid.headingStyleFor(1), isNotNull);
    expect(mid.headingStyleFor(99), mid.headingStyleFor(6));
  });
}
