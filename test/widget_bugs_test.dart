// ignore_for_file: deprecated_member_use

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stream_markdown/stream_markdown.dart';

Widget app(Widget child, {TextDirection direction = TextDirection.ltr, double scale = 1}) =>
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: Directionality(
              textDirection: direction,
              child: SingleChildScrollView(child: child),
            ),
          ),
        ),
      ),
    );

StreamingMarkdownController done(String text) {
  final controller = StreamingMarkdownController(initialText: text, isComplete: true);
  addTearDown(controller.dispose);
  return controller;
}

/// The recognizer of the first link span on screen.
TapGestureRecognizer linkRecognizer(WidgetTester tester) {
  TapGestureRecognizer? found;
  for (final paragraph in tester.renderObjectList<RenderParagraph>(find.byType(RichText))) {
    paragraph.text.visitChildren((span) {
      if (span is TextSpan && span.recognizer is TapGestureRecognizer) {
        found ??= span.recognizer! as TapGestureRecognizer;
      }
      return true;
    });
  }
  return found!;
}

void main() {
  testWidgets('setText replaces frozen blocks that have the same ids', (tester) async {
    final controller = done('# Old title\n');
    await tester.pumpWidget(app(StreamingMarkdownView(controller: controller)));
    controller.setText('# New title\n', isComplete: true);
    await tester.pump();
    expect(find.text('New title'), findsOneWidget);
    expect(find.text('Old title'), findsNothing);
  });

  testWidgets('frozen blocks do not rebuild when the parent passes new callbacks', (tester) async {
    final controller = done('```card\nx\n```\n');
    var builds = 0;
    final registry = MarkdownBlockRegistry(
      builders: {
        'card': (context, block, theme) {
          builds++;
          return const Text('card');
        },
      },
    );
    for (var i = 0; i < 3; i++) {
      await tester.pumpWidget(
        app(
          StreamingMarkdownView(
            controller: controller,
            registry: registry,
            onLinkTap: (url) => debugPrint('$i'),
            onCopy: (code) => debugPrint('$i'),
          ),
        ),
      );
    }
    expect(builds, 1);
  });

  testWidgets('a throwing builder does not take the message down', (tester) async {
    final controller = done('before\n\n```boom\nx\n```\n\nafter\n');
    final registry = MarkdownBlockRegistry(
      builders: {'boom': (context, block, theme) => throw StateError('boom')},
    );
    await tester.pumpWidget(
      app(StreamingMarkdownView(controller: controller, registry: registry)),
    );
    expect(tester.takeException(), isStateError);
    expect(find.text('before'), findsOneWidget);
    expect(find.text('after'), findsOneWidget);
  });

  testWidgets('a builder context follows inherited changes', (tester) async {
    final controller = done('```card\nx\n```\n');
    final registry = MarkdownBlockRegistry(
      builders: {
        'card': (context, block, theme) => Text('w${MediaQuery.sizeOf(context).width.round()}'),
      },
    );
    final view = app(StreamingMarkdownView(controller: controller, registry: registry));
    await tester.pumpWidget(view);
    expect(find.text('w800'), findsOneWidget);
    tester.view.physicalSize = Size(500 * tester.view.devicePixelRatio, 1800);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pump();
    expect(find.text('w500'), findsOneWidget);
  });

  testWidgets('a custom block keeps its state when it freezes', (tester) async {
    final controller = StreamingMarkdownController();
    addTearDown(controller.dispose);
    final registry = MarkdownBlockRegistry(
      builders: {'card': (context, block, theme) => const _Stateful()},
    );
    await tester.pumpWidget(
      app(StreamingMarkdownView(controller: controller, registry: registry)),
    );
    controller.append('```card\nx');
    await tester.pump();
    final state = tester.state(find.byType(_Stateful));
    controller.append('\n```\n');
    await tester.pump();
    expect(controller.frozenCount, 1);
    expect(tester.state(find.byType(_Stateful)), same(state));
  });

  testWidgets('a link can be tapped while its paragraph is still streaming', (tester) async {
    final controller = StreamingMarkdownController();
    addTearDown(controller.dispose);
    String? tapped;
    await tester.pumpWidget(
      app(StreamingMarkdownView(controller: controller, onLinkTap: (url) => tapped = url)),
    );
    controller.append('[docs](https://pub.dev) and');
    await tester.pump();
    final gesture = await tester.startGesture(
      tester.getTopLeft(find.byType(RichText).first) + const Offset(8, 8),
    );
    controller.append(' more');
    await tester.pump();
    await gesture.up();
    await tester.pump();
    expect(tapped, 'https://pub.dev');
  });

  testWidgets('recognizers are reused, then disposed with the view', (tester) async {
    final controller = StreamingMarkdownController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      app(StreamingMarkdownView(controller: controller, onLinkTap: (url) {})),
    );
    controller.append('[docs](https://pub.dev) and');
    await tester.pump();
    final first = linkRecognizer(tester);
    controller.append(' more');
    await tester.pump();
    expect(linkRecognizer(tester), same(first));
  });

  testWidgets('javascript and data addresses reach onLinkTap unchanged', (tester) async {
    for (final url in ['javascript:alert(1)', 'data:text/html;base64,AAAA']) {
      String? tapped;
      await tester.pumpWidget(
        app(
          StreamingMarkdownView(
            key: ValueKey(url),
            controller: done('[go]($url)'),
            onLinkTap: (value) => tapped = value,
          ),
        ),
      );
      linkRecognizer(tester).onTap!();
      expect(tapped, url);
    }
  });

  testWidgets('headings are headers and links are links for screen readers', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      app(
        StreamingMarkdownView(
          controller: done('# Title\n\n[docs](https://pub.dev)\n\n- [x] shipped\n'),
          onLinkTap: (url) {},
        ),
      ),
    );
    expect(
        tester.getSemantics(find.text('Title')), matchesSemantics(isHeader: true, label: 'Title'));
    expect(find.semantics.byFlag(SemanticsFlag.isLink), findsOne);
    expect(find.semantics.byFlag(SemanticsFlag.isChecked), findsOne);
    semantics.dispose();
  });

  testWidgets('copying across blocks in a SelectionArea keeps line breaks', (tester) async {
    String? selected;
    final key = GlobalKey<SelectionAreaState>();
    await tester.pumpWidget(
      app(
        SelectionArea(
          key: key,
          onSelectionChanged: (content) => selected = content?.plainText,
          child: StreamingMarkdownView(
            controller: done('# Title\n\nBody text\n\n- item\n\n```\ncode\n```\n'),
          ),
        ),
      ),
    );
    // Drag with the mouse from the top left to below the last block.
    final view = find.byType(StreamingMarkdownView);
    final gesture = await tester.startGesture(
      tester.getTopLeft(view) + const Offset(1, 1),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    await gesture.moveTo(tester.getBottomRight(view) + const Offset(-1, 20));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    final copied = selected;
    expect(copied, contains('Title\nBody text\n'));
    expect(copied, contains('• item\n'));
    expect(copied, contains('code'));
  });

  testWidgets('right to left lists indent and quote from the right', (tester) async {
    await tester.pumpWidget(
      app(
        StreamingMarkdownView(controller: done('- یک\n  - دو\n\n> نقل\n')),
        direction: TextDirection.rtl,
      ),
    );
    expect(
      tester.getTopRight(find.text('دو')).dx,
      lessThan(tester.getTopRight(find.text('یک')).dx),
    );
  });

  testWidgets('large text on a narrow screen does not overflow', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      app(
        StreamingMarkdownView(
          controller: done('99. ninety nine\n100. hundred\n\n```averylonglanguagename\nx\n```\n'),
        ),
        scale: 3,
      ),
    );
    expect(tester.takeException(), isNull);
    // The number stays on one line.
    expect(tester.getSize(find.text('100.')).height, tester.getSize(find.text('99.')).height);
    expect(tester.getSize(find.text('100.')).height, lessThan(100));
  });

  testWidgets('a code block does not fill a tall parent', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: StreamingMarkdownView(controller: done('```\nx\n```\n')),
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byType(StreamingMarkdownView)).height, lessThan(200));
  });

  testWidgets('works in a ListView and with dark theme', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: ListView(
            children: [
              StreamingMarkdownView(controller: done('# a\n\n|x|\n|-|\n|1|\n\n```\nc\n```\n')),
              StreamingMarkdownView(controller: done('> q\n')),
            ],
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('switching controller drops the old content and listener', (tester) async {
    final first = done('first\n');
    final second = done('second\n');
    await tester.pumpWidget(app(StreamingMarkdownView(controller: first)));
    await tester.pumpWidget(app(StreamingMarkdownView(controller: second)));
    first.append('stale');
    await tester.pump();
    expect(find.text('second'), findsOneWidget);
    expect(find.textContaining('first'), findsNothing);
  });

  testWidgets('an append does not build frozen blocks again', (tester) async {
    final controller = StreamingMarkdownController();
    addTearDown(controller.dispose);
    final builds = <String, int>{};
    final registry = MarkdownBlockRegistry(
      builders: {
        'card': (context, block, theme) {
          builds.update(block.code, (n) => n + 1, ifAbsent: () => 1);
          return Text(block.code);
        },
      },
    );
    await tester.pumpWidget(
      app(StreamingMarkdownView(controller: controller, registry: registry)),
    );
    // Enough blocks for several groups.
    for (var i = 0; i < 100; i++) {
      controller.append('```card\n$i\n```\n');
      await tester.pump();
    }
    for (var i = 0; i < 20; i++) {
      controller.append('word ');
      await tester.pump();
    }
    expect(builds.values, everyElement(1));
    expect(builds, hasLength(100));
  });

  testWidgets('images go to the builder, or show their text', (tester) async {
    final controller = done('![alt text](a.png)');
    await tester.pumpWidget(app(StreamingMarkdownView(controller: controller)));
    expect(find.text('alt text'), findsOneWidget);
    await tester.pumpWidget(
      app(
        StreamingMarkdownView(
          controller: controller,
          imageBuilder: (context, url, alt) => Text('image $url'),
        ),
      ),
    );
    expect(find.text('image a.png'), findsOneWidget);
  });

  testWidgets('disposing while streaming is safe', (tester) async {
    final controller = StreamingMarkdownController();
    await tester.pumpWidget(app(StreamingMarkdownView(controller: controller)));
    controller.append('```\nstill going');
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    // A stream that was not cancelled may still deliver.
    controller.append('late');
    controller.complete();
    controller.clear();
    controller.setText('x');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a lone surrogate never reaches the text engine', (tester) async {
    final controller = StreamingMarkdownController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(app(StreamingMarkdownView(controller: controller)));
    for (final unit in '🚀 go &#xD800; \uDC00'.split('')) {
      controller.append(unit);
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
  });
}

class _Stateful extends StatefulWidget {
  const _Stateful();

  @override
  State<_Stateful> createState() => _StatefulState();
}

class _StatefulState extends State<_Stateful> {
  @override
  Widget build(BuildContext context) => const Text('stateful');
}
