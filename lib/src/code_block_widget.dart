// package:flutter/material.dart is deprecated in Flutter >=3.47, but
// Flutter >=3.24 compatibility requires keeping it.
// ignore_for_file: deprecated_member_use

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'models.dart';
import 'theme.dart';

/// The built-in code block, with a language badge, optional streaming
/// indicator, horizontal scrolling, and a copy-to-clipboard button.
class MarkdownCodeBlockWidget extends StatefulWidget {
  /// Creates a copyable code block widget for [block].
  const MarkdownCodeBlockWidget({
    super.key,
    required this.block,
    required this.theme,
    this.onCopy,
    this.selectable = true,
  });

  /// The parsed code block to display.
  final CodeBlock block;

  /// Visual theme styling for the header, border, and code text.
  final StreamingMarkdownTheme theme;

  /// Optional callback invoked after the code text is copied to the clipboard.
  final ValueChanged<String>? onCopy;

  /// Whether the rendered code text can be selected manually.
  final bool selectable;

  @override
  State<MarkdownCodeBlockWidget> createState() => _MarkdownCodeBlockWidgetState();
}

class _MarkdownCodeBlockWidgetState extends State<MarkdownCodeBlockWidget> {
  bool _copied = false;
  Timer? _resetTimer;

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }

  Future<void> _handleCopy() async {
    final code = widget.block.code;
    try {
      await Clipboard.setData(ClipboardData(text: code));
    } on PlatformException {
      return; // A browser can refuse the clipboard. The button then stays as it is.
    }
    widget.onCopy?.call(code);
    if (!mounted) {
      return;
    }
    _resetTimer?.cancel();
    setState(() {
      _copied = true;
    });
    _resetTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) {
        setState(() {
          _copied = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final label = widget.block.language.isEmpty ? 'code' : widget.block.language;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.codeBlockBackgroundColor,
        borderRadius: theme.codeBlockBorderRadius,
        border: Border.all(color: theme.codeBlockBorderColor),
      ),
      child: ClipRRect(
        borderRadius: theme.codeBlockBorderRadius,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            // The header is not part of a selection.
            SelectionContainer.disabled(
              child: Container(
                color: theme.codeBlockHeaderColor,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Row(
                        children: <Widget>[
                          Flexible(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.codeBlockHeaderTextStyle,
                            ),
                          ),
                          if (!widget.block.isComplete) ...<Widget>[
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 10,
                              height: 10,
                              child: CircularProgressIndicator(
                                strokeWidth: 1.6,
                                color: theme.codeBlockHeaderTextStyle.color,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    MergeSemantics(
                      child: Semantics(
                        button: true,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(6),
                          onTap: _handleCopy,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Icon(
                                  _copied ? Icons.check_rounded : Icons.copy_rounded,
                                  size: 15,
                                  color: theme.copyButtonColor,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  _copied ? theme.copiedLabel : theme.copyLabel,
                                  style: theme.codeBlockHeaderTextStyle.copyWith(
                                    color: theme.copyButtonColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Divider(
              height: 1,
              thickness: 1,
              color: theme.codeBlockBorderColor,
            ),
            // Code reads left to right in every language.
            Directionality(
              textDirection: TextDirection.ltr,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: theme.codeBlockPadding,
                child: widget.selectable
                    ? SelectableText(widget.block.code, style: theme.codeBlockStyle)
                    : Text(widget.block.code, style: theme.codeBlockStyle),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
