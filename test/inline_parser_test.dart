import 'package:flutter_test/flutter_test.dart';
import 'package:stream_markdown/stream_markdown.dart';

void main() {
  group('parseInlineSpans', () {
    test('returns empty list for empty input', () {
      expect(parseInlineSpans(''), isEmpty);
    });

    test('parses plain text', () {
      expect(
        parseInlineSpans('Hello world'),
        const <InlineSpanToken>[PlainTextToken('Hello world')],
      );
    });

    test('parses bold, italic, strikethrough, inline code, and links', () {
      final tokens = parseInlineSpans(
        'A **bold** and *italic* ~~gone~~ `code` [link](https://example.com)',
      );
      expect(
        tokens,
        const <InlineSpanToken>[
          PlainTextToken('A '),
          BoldToken(<InlineSpanToken>[PlainTextToken('bold')]),
          PlainTextToken(' and '),
          ItalicToken(<InlineSpanToken>[PlainTextToken('italic')]),
          PlainTextToken(' '),
          StrikethroughToken(<InlineSpanToken>[PlainTextToken('gone')]),
          PlainTextToken(' '),
          InlineCodeToken('code'),
          PlainTextToken(' '),
          LinkToken(
            children: <InlineSpanToken>[PlainTextToken('link')],
            url: 'https://example.com',
          ),
        ],
      );
    });

    test('parses underscore emphasis without breaking snake_case', () {
      final tokens = parseInlineSpans('use my_var_name and __strong__ _em_');
      expect(
        tokens,
        const <InlineSpanToken>[
          PlainTextToken('use my_var_name and '),
          BoldToken(<InlineSpanToken>[PlainTextToken('strong')]),
          PlainTextToken(' '),
          ItalicToken(<InlineSpanToken>[PlainTextToken('em')]),
        ],
      );
    });

    test('preserves spaced multiplication asterisk as plain text', () {
      expect(
        parseInlineSpans('2 * 3 * 4'),
        const <InlineSpanToken>[PlainTextToken('2 * 3 * 4')],
      );
    });

    test('supports nested bold and italic tokens', () {
      final tokens = parseInlineSpans('**bold *and italic***');
      expect(tokens.length, 1);
      final bold = tokens.first as BoldToken;
      expect(bold.children, hasLength(2));
      expect(bold.children.first, const PlainTextToken('bold '));
      expect(
        bold.children.last,
        const ItalicToken(<InlineSpanToken>[PlainTextToken('and italic')]),
      );
    });

    test('supports multi-backtick inline code and backslash escapes', () {
      final tokens = parseInlineSpans(r'``a `b` c`` and \*not italic\*');
      expect(
        tokens,
        const <InlineSpanToken>[
          InlineCodeToken('a `b` c'),
          PlainTextToken(' and *not italic*'),
        ],
      );
    });

    test('handles links with balanced parentheses in URL', () {
      final tokens = parseInlineSpans(
        '[Dart](https://en.wikipedia.org/wiki/Dart_(programming_language))',
      );
      expect(
        tokens,
        const <InlineSpanToken>[
          LinkToken(
            children: <InlineSpanToken>[PlainTextToken('Dart')],
            url: 'https://en.wikipedia.org/wiki/Dart_(programming_language)',
          ),
        ],
      );
    });

    test('handles unclosed delimiters gracefully during streaming', () {
      expect(
        parseInlineSpans('Hello **bold'),
        const <InlineSpanToken>[
          PlainTextToken('Hello '),
          BoldToken(<InlineSpanToken>[PlainTextToken('bold')]),
        ],
      );
      expect(
        parseInlineSpans('Hello *ital'),
        const <InlineSpanToken>[
          PlainTextToken('Hello '),
          ItalicToken(<InlineSpanToken>[PlainTextToken('ital')]),
        ],
      );
      expect(
        parseInlineSpans('Hello ~~del'),
        const <InlineSpanToken>[
          PlainTextToken('Hello '),
          StrikethroughToken(<InlineSpanToken>[PlainTextToken('del')]),
        ],
      );
      expect(
        parseInlineSpans('Run `dart te'),
        const <InlineSpanToken>[
          PlainTextToken('Run '),
          InlineCodeToken('dart te'),
        ],
      );
      expect(
        parseInlineSpans('Visit [Docs](https://pub.d'),
        const <InlineSpanToken>[
          PlainTextToken('Visit Docs'),
        ],
      );
      // A lone marker at the end is hidden while streaming, and literal when the text is final.
      expect(
        parseInlineSpans('trailing `'),
        const <InlineSpanToken>[PlainTextToken('trailing ')],
      );
      expect(
        parseInlineSpans('trailing **'),
        const <InlineSpanToken>[PlainTextToken('trailing ')],
      );
    });

    test('keeps unclosed markers as text when not streaming', () {
      for (final text in ['trailing `', 'trailing **', 'use **kwargs', 'a [note', 'x <https://a']) {
        expect(parseInlineSpans(text, streaming: false), <InlineSpanToken>[PlainTextToken(text)]);
      }
    });

    test('no prefix of a streamed sentence shows a raw marker', () {
      const sample = 'A **bold *and italic*** then ~~gone~~, `code`, ``a ` b``, '
          '[docs](https://pub.dev/(x)), ![logo](a.png) &amp; <https://dart.dev> __end__';
      for (var i = 0; i <= sample.length; i++) {
        final shown = parseInlineSpans(sample.substring(0, i)).map(_visible).join();
        expect(shown, isNot(matches(RegExp(r'[*~\[\]<]|\]\(|__|&a'))),
            reason: sample.substring(0, i));
      }
    });

    test('handles the marks an LLM writes', () {
      List<InlineSpanToken> parse(String text) => parseInlineSpans(text, streaming: false);
      expect(parse('a_b_c'), const [PlainTextToken('a_b_c')]);
      expect(parse('one  \ntwo\\\nthree'), const [PlainTextToken('one\ntwo\nthree')]);
      expect(parse('&lt;&#x1F680;&gt; &nope;'), const [PlainTextToken('<🚀> &nope;')]);
      expect(parse('![alt](a.png "t")'), const [ImageToken(alt: 'alt', url: 'a.png')]);
      expect((parse('[a [b] c](<u v>)').single as LinkToken).url, 'u v');
      expect((parse('<a@b.co>').single as LinkToken).url, 'mailto:a@b.co');
      final bare = parse('see https://a.com/x_(y).')[1] as LinkToken;
      expect(bare.url, 'https://a.com/x_(y)');
      expect((parse('www.dart.dev')[0] as LinkToken).url, 'http://www.dart.dev');
    });

    test('never throws across arbitrary char-by-char prefixes', () {
      const sample = r'**bold _italic `code` ~~strike~~ [link](https://a.b/c_(d)) \**`~~[';
      for (var i = 0; i <= sample.length; i++) {
        expect(() => parseInlineSpans(sample.substring(0, i)), returnsNormally);
      }
    });
  });
}

/// The text a reader sees outside code spans.
String _visible(InlineSpanToken token) => switch (token) {
      InlineCodeToken() => '',
      BoldToken(:final children) ||
      ItalicToken(:final children) ||
      StrikethroughToken(:final children) ||
      LinkToken(:final children) =>
        children.map(_visible).join(),
      _ => token.plainText,
    };
