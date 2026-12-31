import 'models.dart';

const int _maxInlineDepth = 8;

/// Parses inline Markdown syntax from [input] into a list of [InlineSpanToken]s.
///
/// This parser is tolerant of incomplete streaming input and never throws on
/// unclosed delimiters such as `` ` ``, `**`, `*`, `~~`, or `[label](url`.
List<InlineSpanToken> parseInlineSpans(String input) {
  if (input.isEmpty) {
    return const <InlineSpanToken>[];
  }
  return _parseInline(input, 0);
}

List<InlineSpanToken> _parseInline(String input, int depth) {
  if (input.isEmpty) {
    return const <InlineSpanToken>[];
  }
  if (depth > _maxInlineDepth) {
    return <InlineSpanToken>[PlainTextToken(input)];
  }

  final tokens = <InlineSpanToken>[];
  final plainBuffer = StringBuffer();
  final length = input.length;
  var i = 0;

  void flushPlain() {
    if (plainBuffer.isNotEmpty) {
      tokens.add(PlainTextToken(plainBuffer.toString()));
      plainBuffer.clear();
    }
  }

  while (i < length) {
    final char = input[i];

    // Backslash escape for punctuation characters.
    if (char == r'\' && i + 1 < length) {
      final next = input[i + 1];
      if (_isEscapable(next)) {
        plainBuffer.write(next);
        i += 2;
        continue;
      }
      plainBuffer.write(char);
      i++;
      continue;
    }

    // Inline code span: `...` or ``...``.
    if (char == '`') {
      var tickCount = 0;
      while (i + tickCount < length && input[i + tickCount] == '`') {
        tickCount++;
      }
      final contentStart = i + tickCount;
      final delimiter = input.substring(i, contentStart);
      final closeIndex = _findClosingBackticks(input, contentStart, tickCount);
      if (closeIndex != -1) {
        flushPlain();
        var code = input.substring(contentStart, closeIndex);
        if (code.length >= 2 &&
            code.startsWith(' ') &&
            code.endsWith(' ') &&
            code.trim().isNotEmpty) {
          code = code.substring(1, code.length - 1);
        }
        tokens.add(InlineCodeToken(code));
        i = closeIndex + tickCount;
        continue;
      }

      // Unclosed inline code mid-stream: style remaining non-empty text
      // without flickering raw backticks.
      if (contentStart < length) {
        final partial = input.substring(contentStart);
        if (partial.trim().isNotEmpty) {
          flushPlain();
          tokens.add(InlineCodeToken(partial));
          i = length;
          continue;
        }
      }
      plainBuffer.write(delimiter);
      i = contentStart;
      continue;
    }

    // Link: [label](url) (and graceful handling of [label](partial-url).
    if (char == '[') {
      final linkMatch = _tryParseLink(input, i, depth);
      if (linkMatch != null) {
        flushPlain();
        tokens.add(linkMatch.token);
        i = linkMatch.nextIndex;
        continue;
      }
      plainBuffer.write(char);
      i++;
      continue;
    }

    // Strikethrough: ~~...~~.
    if (char == '~' && i + 1 < length && input[i + 1] == '~') {
      final contentStart = i + 2;
      final closeIndex = _findClosingDelimiter(input, contentStart, '~~');
      if (closeIndex != -1 && closeIndex > contentStart) {
        flushPlain();
        tokens.add(
          StrikethroughToken(
            _parseInline(input.substring(contentStart, closeIndex), depth + 1),
          ),
        );
        i = closeIndex + 2;
        continue;
      }
      if (contentStart < length &&
          !_isWhitespace(input[contentStart]) &&
          input.substring(contentStart).trim().isNotEmpty) {
        flushPlain();
        tokens.add(
          StrikethroughToken(
            _parseInline(input.substring(contentStart), depth + 1),
          ),
        );
        i = length;
        continue;
      }
      plainBuffer.write('~~');
      i = contentStart;
      continue;
    }

    // Bold: **...** or __...__.
    if ((char == '*' || char == '_') &&
        i + 1 < length &&
        input[i + 1] == char) {
      final canOpenUnderscore =
          char != '_' || i == 0 || !_isWordChar(input[i - 1]);
      final delimiter = char + char;
      final contentStart = i + 2;
      if (canOpenUnderscore) {
        final closeIndex =
            _findClosingDelimiter(input, contentStart, delimiter);
        if (closeIndex != -1 && closeIndex > contentStart) {
          flushPlain();
          tokens.add(
            BoldToken(
              _parseInline(
                input.substring(contentStart, closeIndex),
                depth + 1,
              ),
            ),
          );
          i = closeIndex + 2;
          continue;
        }
        if (contentStart < length &&
            !_isWhitespace(input[contentStart]) &&
            input.substring(contentStart).trim().isNotEmpty) {
          flushPlain();
          tokens.add(
            BoldToken(
              _parseInline(input.substring(contentStart), depth + 1),
            ),
          );
          i = length;
          continue;
        }
      }
      plainBuffer.write(delimiter);
      i = contentStart;
      continue;
    }

    // Italic: *...* or _..._.
    if (char == '*' || char == '_') {
      final contentStart = i + 1;
      final canOpenBoundary =
          char != '_' || i == 0 || !_isWordChar(input[i - 1]);
      final nextIsContent =
          contentStart < length && !_isWhitespace(input[contentStart]);
      if (canOpenBoundary && nextIsContent) {
        final closeIndex = _findClosingSingleMarker(input, contentStart, char);
        if (closeIndex != -1 && closeIndex > contentStart) {
          flushPlain();
          tokens.add(
            ItalicToken(
              _parseInline(
                input.substring(contentStart, closeIndex),
                depth + 1,
              ),
            ),
          );
          i = closeIndex + 1;
          continue;
        }
        // Unclosed italic delimiter mid-stream.
        final remaining = input.substring(contentStart);
        if (remaining.trim().isNotEmpty) {
          flushPlain();
          tokens.add(
            ItalicToken(_parseInline(remaining, depth + 1)),
          );
          i = length;
          continue;
        }
      }
      plainBuffer.write(char);
      i++;
      continue;
    }

    plainBuffer.write(char);
    i++;
  }

  flushPlain();
  return _mergePlainTokens(tokens);
}

final class _LinkMatch {
  const _LinkMatch({required this.token, required this.nextIndex});

  final InlineSpanToken token;
  final int nextIndex;
}

_LinkMatch? _tryParseLink(String input, int start, int depth) {
  final length = input.length;
  var bracketDepth = 0;
  var labelEnd = -1;
  var i = start;

  while (i < length) {
    final c = input[i];
    if (c == r'\' && i + 1 < length) {
      i += 2;
      continue;
    }
    if (c == '[') {
      bracketDepth++;
    } else if (c == ']') {
      bracketDepth--;
      if (bracketDepth == 0) {
        labelEnd = i;
        break;
      }
    }
    i++;
  }

  if (labelEnd == -1 || labelEnd + 1 >= length || input[labelEnd + 1] != '(') {
    return null;
  }

  final label = input.substring(start + 1, labelEnd);
  final urlStart = labelEnd + 2;
  var parenDepth = 1;
  var j = urlStart;
  while (j < length && parenDepth > 0) {
    final c = input[j];
    if (c == r'\' && j + 1 < length) {
      j += 2;
      continue;
    }
    if (c == '(') {
      parenDepth++;
    } else if (c == ')') {
      parenDepth--;
      if (parenDepth == 0) {
        break;
      }
    }
    j++;
  }

  final children = _parseInline(label, depth + 1);
  if (parenDepth == 0) {
    final url = input.substring(urlStart, j).trim();
    if (url.isEmpty) {
      return _LinkMatch(
        token: PlainTextToken(label),
        nextIndex: j + 1,
      );
    }
    return _LinkMatch(
      token: LinkToken(children: children, url: url),
      nextIndex: j + 1,
    );
  }

  // Unclosed `[label](partial-url` mid-stream: show the label cleanly
  // instead of flashing raw link syntax.
  return _LinkMatch(
    token: PlainTextToken(
      children.map((token) => token.plainText).join(),
    ),
    nextIndex: length,
  );
}

int _findClosingBackticks(String input, int start, int tickCount) {
  final length = input.length;
  var i = start;
  while (i < length) {
    if (input[i] == '`') {
      var run = 0;
      while (i + run < length && input[i + run] == '`') {
        run++;
      }
      if (run == tickCount) {
        return i;
      }
      i += run;
      continue;
    }
    i++;
  }
  return -1;
}

int _findClosingDelimiter(String input, int start, String delimiter) {
  final length = input.length;
  final dLen = delimiter.length;
  var i = start;
  while (i <= length - dLen) {
    final c = input[i];
    if (c == r'\' && i + 1 < length) {
      i += 2;
      continue;
    }
    if (c == '`') {
      var ticks = 0;
      while (i + ticks < length && input[i + ticks] == '`') {
        ticks++;
      }
      final closeTick = _findClosingBackticks(input, i + ticks, ticks);
      if (closeTick == -1) {
        return -1;
      }
      i = closeTick + ticks;
      continue;
    }
    if (input.startsWith(delimiter, i) && !_isWhitespace(input[i - 1])) {
      // For runs like `***` when closing `**`, align the closing delimiter
      // to the end of the run so nested `*italic*` closes properly.
      if (dLen == 2 && delimiter[0] == delimiter[1]) {
        final marker = delimiter[0];
        var runEnd = i;
        while (runEnd < length && input[runEnd] == marker) {
          runEnd++;
        }
        return runEnd - dLen;
      }
      return i;
    }
    i++;
  }
  return -1;
}

int _findClosingSingleMarker(String input, int start, String marker) {
  final length = input.length;
  var i = start;
  while (i < length) {
    final c = input[i];
    if (c == r'\' && i + 1 < length) {
      i += 2;
      continue;
    }
    if (c == '`') {
      var ticks = 0;
      while (i + ticks < length && input[i + ticks] == '`') {
        ticks++;
      }
      final closeTick = _findClosingBackticks(input, i + ticks, ticks);
      if (closeTick == -1) {
        return -1;
      }
      i = closeTick + ticks;
      continue;
    }
    if (c == marker) {
      // Skip doubled markers so `**` doesn't terminate `*`.
      final nextIsSame = i + 1 < length && input[i + 1] == marker;
      final prevIsSame = i > start && input[i - 1] == marker;
      if (!nextIsSame &&
          !prevIsSame &&
          !_isWhitespace(input[i - 1]) &&
          (marker != '_' || i + 1 >= length || !_isWordChar(input[i + 1]))) {
        return i;
      }
    }
    i++;
  }
  return -1;
}

List<InlineSpanToken> _mergePlainTokens(List<InlineSpanToken> tokens) {
  if (tokens.length < 2) {
    return tokens;
  }
  final merged = <InlineSpanToken>[];
  for (final token in tokens) {
    if (token is PlainTextToken &&
        merged.isNotEmpty &&
        merged.last is PlainTextToken) {
      final previous = merged.removeLast() as PlainTextToken;
      merged.add(PlainTextToken(previous.text + token.text));
    } else {
      merged.add(token);
    }
  }
  return merged;
}

bool _isEscapable(String char) {
  return switch (char) {
    r'\' ||
    '`' ||
    '*' ||
    '_' ||
    '{' ||
    '}' ||
    '[' ||
    ']' ||
    '(' ||
    ')' ||
    '#' ||
    '+' ||
    '-' ||
    '.' ||
    '!' ||
    '|' ||
    '~' =>
      true,
    _ => false,
  };
}

bool _isWhitespace(String char) =>
    char == ' ' || char == '\t' || char == '\n' || char == '\r';

bool _isWordChar(String char) {
  final code = char.codeUnitAt(0);
  return (code >= 48 && code <= 57) || // 0-9
      (code >= 65 && code <= 90) || // A-Z
      (code >= 97 && code <= 122); // a-z
}
