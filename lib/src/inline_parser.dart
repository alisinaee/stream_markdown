import 'models.dart';

const int _maxInlineDepth = 8;

/// Parses inline Markdown in [input] into tokens. It never throws.
///
/// Handles backslash escapes, emphasis, `~~strikethrough~~`, code spans, links, images, autolinks,
/// bare `http`, `https` and `www.` addresses, and common HTML entities.
///
/// With [streaming] the text is treated as unfinished: an open marker styles the text after it, and
/// a half written marker, link or entity at the end is hidden. Without it, markers that never close
/// stay as text.
List<InlineSpanToken> parseInlineSpans(String input, {bool streaming = true}) {
  if (input.isEmpty) {
    return const <InlineSpanToken>[];
  }
  return _Inline(input, streaming: streaming, depth: 0).parse();
}

/// A piece of the text before emphasis is matched: a finished token or a run of `*`, `_` or `~`.
sealed class _Node {}

final class _Done extends _Node {
  _Done(this.token);

  final InlineSpanToken token;
}

final class _Run extends _Node {
  _Run(this.char, this.count, {required this.canOpen, required this.canClose}) : original = count;

  final String char;
  final int original;
  int count;
  final bool canOpen;
  final bool canClose;
}

final RegExp _whitespace = RegExp(r'\s');
final RegExp _punctuation = RegExp(r'[\p{P}\p{S}]', unicode: true);
final RegExp _asciiPunctuation = RegExp(r'[!-/:-@\[-`{-~]');
final RegExp _entity = RegExp(r'&(#[xX][0-9a-fA-F]{1,6}|#[0-9]{1,7}|[a-zA-Z][a-zA-Z0-9]{1,31});');
final RegExp _partialNumericEntity = RegExp(r'^&#([xX][0-9a-fA-F]{0,6}|[0-9]{0,7})$');
final RegExp _autolink = RegExp(r'<([a-zA-Z][a-zA-Z0-9+.\-]{1,31}:[^<>\s]*)>');
final RegExp _email =
    RegExp(r'<([a-zA-Z0-9.!#$%&*+/=?^_{|}~\-]+@[a-zA-Z0-9\-]+(\.[a-zA-Z0-9\-]+)+)>');
final RegExp _partialAutolink = RegExp(r'<(https?://|mailto:)[^<>\s]*$');
final RegExp _bareLink = RegExp(r'(https?://|www\.)[^\s<]+');

const Map<String, String> _entities = <String, String>{
  'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'", 'nbsp': '\u00A0', //
  'copy': '©', 'reg': '®', 'trade': '™', 'deg': '°', 'plusmn': '±', 'times': '×',
  'divide': '÷', 'micro': 'µ', 'middot': '·', 'para': '¶', 'sect': '§', 'laquo': '«',
  'raquo': '»', 'lsquo': '‘', 'rsquo': '’', 'ldquo': '“', 'rdquo': '”', 'ndash': '–',
  'mdash': '—', 'hellip': '…', 'bull': '•', 'larr': '←', 'rarr': '→', 'uarr': '↑',
  'darr': '↓', 'harr': '↔', 'le': '≤', 'ge': '≥', 'ne': '≠', 'asymp': '≈', 'infin': '∞',
  'euro': '€', 'pound': '£', 'yen': '¥', 'cent': '¢', 'frac12': '½', 'frac14': '¼',
  'check': '✓', 'zwnj': '\u200C', 'zwj': '\u200D', 'lrm': '\u200E', 'rlm': '\u200F',
};

String? _decodeEntity(String body) {
  if (!body.startsWith('#')) {
    return _entities[body];
  }
  final hex = body[1] == 'x' || body[1] == 'X';
  final code = int.parse(body.substring(hex ? 2 : 1), radix: hex ? 16 : 10);
  final valid = code != 0 && code <= 0x10FFFF && (code < 0xD800 || code > 0xDFFF);
  return String.fromCharCode(valid ? code : 0xFFFD);
}

/// Removes backslash escapes and decodes entities, for link addresses.
String _unescape(String text) {
  final out = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    if (text[i] == r'\' && i + 1 < text.length && _asciiPunctuation.hasMatch(text[i + 1])) {
      i++;
    } else if (text[i] == '&') {
      final match = _entity.matchAsPrefix(text, i);
      final decoded = match == null ? null : _decodeEntity(match[1]!);
      if (decoded != null) {
        out.write(decoded);
        i = match!.end - 1;
        continue;
      }
    }
    out.write(text[i]);
  }
  return out.toString();
}

final class _Inline {
  _Inline(this.source, {required this.streaming, required this.depth, this.inLink = false});

  final String source;
  final bool streaming;
  final int depth;
  final bool inLink;

  final List<_Node> nodes = <_Node>[];
  final StringBuffer text = StringBuffer();
  late final Map<int, int> brackets = _matchBrackets();
  int i = 0;

  List<InlineSpanToken> parse() {
    if (depth > _maxInlineDepth) {
      return <InlineSpanToken>[PlainTextToken(source)];
    }
    while (i < source.length) {
      switch (source[i]) {
        case r'\':
          _backslash();
        case '\n':
          _newline();
        case '`':
          _code();
        case '&':
          _entityAt();
        case '<':
          _angle();
        case '!' when i + 1 < source.length && source[i + 1] == '[':
          _link(image: true);
        case '!' when streaming && i == source.length - 1:
          i++;
        case '[':
          _link(image: false);
        case '*' || '_' || '~':
          _run();
        case 'h' || 'w' when !inLink && _bare():
          break;
        default:
          text.write(source[i]);
          i++;
      }
    }
    _flush();
    _emphasis();
    return _tokens(nodes);
  }

  void _flush() {
    if (text.isNotEmpty) {
      nodes.add(_Done(PlainTextToken(text.toString())));
      text.clear();
    }
  }

  void _add(InlineSpanToken token) {
    _flush();
    nodes.add(_Done(token));
  }

  void _backslash() {
    final next = i + 1 < source.length ? source[i + 1] : null;
    if (next == null) {
      if (!streaming) {
        text.write(r'\');
      }
      i++;
    } else if (next == '\n') {
      i++; // A hard line break: the newline that follows is kept.
    } else if (_asciiPunctuation.hasMatch(next)) {
      text.write(next);
      i += 2;
    } else {
      text.write(r'\');
      i++;
    }
  }

  /// Line breaks are shown as they are. Spaces before them are dropped.
  void _newline() {
    final before = text.toString().trimRight();
    text
      ..clear()
      ..write(before)
      ..write('\n');
    i++;
  }

  int _runEnd(int start) {
    var end = start;
    while (end < source.length && source[end] == source[start]) {
      end++;
    }
    return end;
  }

  /// Start of the closing run of exactly [count] backticks, or -1.
  int _closingTicks(int from, int count) {
    var j = from;
    while (true) {
      j = source.indexOf('`', j);
      if (j == -1) {
        return -1;
      }
      final end = _runEnd(j);
      if (end - j == count) {
        return j;
      }
      j = end;
    }
  }

  void _code() {
    final start = _runEnd(i);
    final count = start - i;
    final close = _closingTicks(start, count);
    if (close != -1) {
      var code = source.substring(start, close).replaceAll('\n', ' ');
      if (code.startsWith(' ') && code.endsWith(' ') && code.trim().isNotEmpty) {
        code = code.substring(1, code.length - 1);
      }
      _add(InlineCodeToken(code));
      i = close + count;
    } else if (streaming) {
      var end = source.length;
      while (end > start && source[end - 1] == '`') {
        end--;
      }
      final code = source.substring(start, end);
      if (code.trim().isNotEmpty) {
        _add(InlineCodeToken(code.replaceAll('\n', ' ')));
      }
      i = source.length;
    } else {
      text.write(source.substring(i, start));
      i = start;
    }
  }

  void _entityAt() {
    final match = _entity.matchAsPrefix(source, i);
    final decoded = match == null ? null : _decodeEntity(match[1]!);
    if (decoded != null) {
      text.write(decoded);
      i = match!.end;
      return;
    }
    if (streaming && source.length - i <= 10) {
      final rest = source.substring(i);
      final name = rest.substring(1);
      if (_partialNumericEntity.hasMatch(rest) ||
          (name.isNotEmpty && _entities.keys.any((key) => key.startsWith(name)))) {
        i = source.length;
        return;
      }
    }
    text.write('&');
    i++;
  }

  void _angle() {
    final url = _autolink.matchAsPrefix(source, i);
    final email = url == null ? _email.matchAsPrefix(source, i) : null;
    final match = url ?? email;
    if (match != null) {
      final label = match[1]!;
      _add(
        LinkToken(
          children: <InlineSpanToken>[PlainTextToken(label)],
          url: email == null ? label : 'mailto:$label',
        ),
      );
      i = match.end;
    } else if (streaming && _partialAutolink.matchAsPrefix(source, i) != null) {
      text.write(source.substring(i + 1));
      i = source.length;
    } else if (streaming && _whitespace.hasMatch(_charBefore(i)) && _opensAutolink()) {
      i = source.length;
    } else {
      text.write('<');
      i++;
    }
  }

  /// Whether the text ends in the first letters of `<https://`.
  bool _opensAutolink() {
    final rest = source.substring(i + 1);
    return rest.length < 8 &&
        const <String>['https://', 'http://', 'mailto:'].any((scheme) => scheme.startsWith(rest));
  }

  /// A bare address such as `https://pub.dev` or `www.dart.dev`.
  bool _bare() {
    if (i > 0 && !_whitespace.hasMatch(source[i - 1]) && !'*_~('.contains(source[i - 1])) {
      return false;
    }
    final match = _bareLink.matchAsPrefix(source, i);
    if (match == null) {
      return false;
    }
    var url = match[0]!;
    var unopened = url.split(')').length - url.split('(').length;
    while (url.isNotEmpty) {
      final last = url[url.length - 1];
      if (last == ')' && unopened > 0) {
        unopened--;
      } else if (!'?!.,:;*_~\'"'.contains(last)) {
        break;
      }
      url = url.substring(0, url.length - 1);
    }
    if (url.length <= match[1]!.length) {
      return false;
    }
    // While the address may still grow it stays plain text, so half of it cannot be opened.
    if (streaming && match.end == source.length) {
      text.write(url);
    } else {
      _add(
        LinkToken(
          children: <InlineSpanToken>[PlainTextToken(url)],
          url: url.startsWith('www.') ? 'http://$url' : url,
        ),
      );
    }
    i += url.length;
    return true;
  }

  /// Positions of matching square brackets, ignoring escaped ones and those in code spans.
  Map<int, int> _matchBrackets() {
    final pairs = <int, int>{};
    final open = <int>[];
    for (var j = 0; j < source.length; j++) {
      switch (source[j]) {
        case r'\':
          j++;
        case '`':
          final start = _runEnd(j);
          final close = _closingTicks(start, start - j);
          j = (close == -1 ? start : close + (start - j)) - 1;
        case '[':
          open.add(j);
        case ']':
          if (open.isNotEmpty) {
            pairs[open.removeLast()] = j;
          }
      }
    }
    return pairs;
  }

  void _link({required bool image}) {
    final bracket = image ? i + 1 : i;
    final close = brackets[bracket];
    final afterWord = i > 0 && RegExp(r'[a-zA-Z0-9]').hasMatch(source[i - 1]);
    if (close == null) {
      // `[` that may start a link is hidden while streaming; `array[0` is not.
      if (streaming && !afterWord && !source.contains(']', bracket)) {
        i = bracket + 1;
      } else {
        text.write(image ? '![' : '[');
        i = bracket + 1;
      }
      return;
    }
    final label = source.substring(bracket + 1, close);
    List<InlineSpanToken> children() =>
        _Inline(label, streaming: false, depth: depth + 1, inLink: true).parse();

    if (close + 1 < source.length && source[close + 1] == '(') {
      final target = _destination(close + 2);
      if (target.url != null) {
        final url = target.url!;
        if (image) {
          _add(ImageToken(alt: children().map((t) => t.plainText).join(), url: url));
        } else if (url.isEmpty) {
          children().forEach(_add);
        } else {
          _add(LinkToken(children: children(), url: url));
        }
        i = target.end;
        return;
      }
      if (streaming && target.unfinished) {
        children().forEach(_add);
        i = source.length;
        return;
      }
    } else if (streaming && !afterWord && close == source.length - 1) {
      // `(` may come next.
      children().forEach(_add);
      i = source.length;
      return;
    }
    text.write(image ? '![' : '[');
    i = bracket + 1;
  }

  /// Reads `url "title")` from [start].
  ({String? url, int end, bool unfinished}) _destination(int start) {
    var j = start;
    void skipSpace() {
      while (j < source.length && _whitespace.hasMatch(source[j])) {
        j++;
      }
    }

    const ({String? url, int end, bool unfinished}) unfinished = (
      url: null,
      end: 0,
      unfinished: true,
    );
    const ({String? url, int end, bool unfinished}) invalid = (
      url: null,
      end: 0,
      unfinished: false,
    );

    skipSpace();
    final String url;
    if (j < source.length && source[j] == '<') {
      final end = source.indexOf('>', j);
      if (end == -1) {
        return unfinished;
      }
      url = source.substring(j + 1, end);
      j = end + 1;
    } else {
      final from = j;
      var parens = 0;
      while (j < source.length && !_whitespace.hasMatch(source[j])) {
        if (source[j] == r'\') {
          j++;
        } else if (source[j] == '(') {
          parens++;
        } else if (source[j] == ')') {
          if (parens == 0) {
            break;
          }
          parens--;
        }
        j++;
      }
      if (j >= source.length) {
        return unfinished;
      }
      url = source.substring(from, j);
    }
    skipSpace();
    if (j < source.length && '"\'('.contains(source[j])) {
      final quote = source[j] == '(' ? ')' : source[j];
      j++;
      while (j < source.length && source[j] != quote) {
        if (source[j] == r'\') {
          j++;
        }
        j++;
      }
      j++;
      skipSpace();
    }
    if (j >= source.length) {
      return unfinished;
    }
    if (source[j] != ')') {
      return invalid;
    }
    return (url: _unescape(url), end: j + 1, unfinished: false);
  }

  String _charBefore(int index) {
    if (index <= 0) {
      return ' ';
    }
    final unit = source.codeUnitAt(index - 1);
    final pair = index > 1 && unit >= 0xDC00 && unit <= 0xDFFF;
    return source.substring(index - (pair ? 2 : 1), index);
  }

  String _charAfter(int index) {
    if (index >= source.length) {
      return ' ';
    }
    final unit = source.codeUnitAt(index);
    final pair = index + 1 < source.length && unit >= 0xD800 && unit <= 0xDBFF;
    return source.substring(index, index + (pair ? 2 : 1));
  }

  void _run() {
    final char = source[i];
    final end = _runEnd(i);
    final count = end - i;
    if (char == '~' && count != 2) {
      // One `~` at the end may be the first half of `~~`.
      if (!(streaming && count == 1 && end == source.length)) {
        text.write(source.substring(i, end));
      }
      i = end;
      return;
    }
    final before = _charBefore(i);
    final after = _charAfter(end);
    final spaceBefore = _whitespace.hasMatch(before);
    final spaceAfter = _whitespace.hasMatch(after);
    final punctBefore = _punctuation.hasMatch(before);
    final punctAfter = _punctuation.hasMatch(after);
    final left = !spaceAfter && (!punctAfter || spaceBefore || punctBefore);
    final right = !spaceBefore && (!punctBefore || spaceAfter || punctAfter);
    _flush();
    nodes.add(
      _Run(
        char,
        count,
        canOpen: char == '_' ? left && (!right || punctBefore) : left,
        canClose: char == '_' ? right && (!left || punctAfter) : right,
      ),
    );
    i = end;
  }

  /// The nearest opener of [char] before [index] that still has markers left.
  _Run? _openerBefore(int index, String char) {
    for (var j = index - 1; j >= 0; j--) {
      final node = nodes[j];
      if (node is _Run && node.char == char && node.canOpen && node.count > 0) {
        return node;
      }
    }
    return null;
  }

  /// Matches emphasis runs, following the delimiter rules of CommonMark.
  void _emphasis() {
    // Per kind of closer, the index below which no opener exists. This keeps the search short.
    final bottoms = <String, int>{};
    for (var c = 0; c < nodes.length; c++) {
      final closer = nodes[c];
      if (closer is! _Run || !closer.canClose) {
        continue;
      }
      final key = '${closer.char}${closer.canOpen}${closer.original % 3}';
      while (closer.count > 0) {
        var o = c - 1;
        final bottom = bottoms[key] ?? 0;
        _Run? opener;
        for (; o >= bottom; o--) {
          final node = nodes[o];
          if (node is! _Run || node.char != closer.char || !node.canOpen || node.count == 0) {
            continue;
          }
          // The "multiple of 3" rule.
          if ((node.canClose || closer.canOpen) &&
              (node.original + closer.original) % 3 == 0 &&
              !(node.original % 3 == 0 && closer.original % 3 == 0)) {
            continue;
          }
          opener = node;
          break;
        }
        if (opener == null) {
          bottoms[key] = c;
          break;
        }
        // While streaming, `**bold*` at the end is a closing `**` that is half there.
        if (streaming && c == nodes.length - 1 && closer.count < opener.count) {
          closer.count = opener.count;
        }
        final use = opener.count >= 2 && closer.count >= 2 ? 2 : 1;
        final token = _wrap(closer.char, use, _tokens(nodes.sublist(o + 1, c)));
        opener.count -= use;
        closer.count -= use;
        nodes.replaceRange(o + 1, c, <_Node>[_Done(token)]);
        c = o + 2;
        for (final entry in bottoms.entries.toList()) {
          if (entry.value > o) {
            bottoms[entry.key] = o;
          }
        }
      }
    }

    if (streaming) {
      _closeOpenRuns();
    }
  }

  /// Styles the text after markers that have not closed yet, and hides markers at the very end.
  void _closeOpenRuns() {
    final last = nodes.isEmpty ? null : nodes.last;
    if (last is _Run && last.count > 0) {
      final before = _charBefore(source.length - last.original);
      if (_whitespace.hasMatch(before) ||
          _punctuation.hasMatch(before) ||
          _openerBefore(nodes.length - 1, last.char) != null) {
        nodes.removeLast();
      }
    }
    for (var k = nodes.length - 1; k >= 0; k--) {
      final run = nodes[k];
      if (run is! _Run || !run.canOpen || run.count == 0 || k == nodes.length - 1) {
        continue;
      }
      var inner = _tokens(nodes.sublist(k + 1));
      while (run.count > 0) {
        final use = run.count >= 2 ? 2 : 1;
        inner = <InlineSpanToken>[_wrap(run.char, use, inner)];
        run.count -= use;
      }
      nodes.replaceRange(k, nodes.length, <_Node>[_Done(inner.single)]);
    }
  }

  InlineSpanToken _wrap(String char, int count, List<InlineSpanToken> children) {
    if (char == '~') {
      return StrikethroughToken(children);
    }
    return count == 2 ? BoldToken(children) : ItalicToken(children);
  }

  /// Turns nodes into tokens. Unused markers become text, and neighbouring text is joined.
  List<InlineSpanToken> _tokens(List<_Node> list) {
    final tokens = <InlineSpanToken>[];
    final plain = StringBuffer();
    void flush() {
      if (plain.isNotEmpty) {
        tokens.add(PlainTextToken(plain.toString()));
        plain.clear();
      }
    }

    for (final node in list) {
      switch (node) {
        case _Done(token: PlainTextToken(text: final text)):
          plain.write(text);
        case _Done():
          flush();
          tokens.add(node.token);
        case _Run():
          plain.write(node.char * node.count);
      }
    }
    flush();
    return tokens;
  }
}
