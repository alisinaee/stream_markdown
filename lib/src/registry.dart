import 'package:flutter/widgets.dart';

import 'models.dart';
import 'theme.dart';

/// Builder callback for rendering custom fenced blocks (for example GenUI
/// cards or agent tool calls) keyed by language tag.
typedef MarkdownCustomBlockBuilder = Widget Function(
  BuildContext context,
  CodeBlock block,
  StreamingMarkdownTheme theme,
);

/// Registry mapping fenced code block tags/languages to custom widget builders.
///
/// Tag lookups are case-insensitive and trimmed so registering `'Tool'` matches
/// ```` ```tool ```` and ```` ```TOOL ````.
class MarkdownBlockRegistry {
  /// Creates a registry optionally seeded with [builders].
  MarkdownBlockRegistry({
    Map<String, MarkdownCustomBlockBuilder>? builders,
  }) : _builders = <String, MarkdownCustomBlockBuilder>{
          if (builders != null)
            for (final entry in builders.entries)
              _normalizeTag(entry.key): entry.value,
        };

  final Map<String, MarkdownCustomBlockBuilder> _builders;

  /// Unmodifiable set of registered normalized block tags.
  Set<String> get tags => Set<String>.unmodifiable(_builders.keys);

  /// Registers [builder] for fenced blocks tagged with [tag].
  void register(String tag, MarkdownCustomBlockBuilder builder) {
    _builders[_normalizeTag(tag)] = builder;
  }

  /// Removes the custom builder associated with [tag], if any.
  void unregister(String tag) {
    _builders.remove(_normalizeTag(tag));
  }

  /// Returns `true` if a custom builder is registered for [tag].
  bool hasBuilder(String tag) => _builders.containsKey(_normalizeTag(tag));

  /// Looks up the custom builder for [tag], or returns `null`.
  MarkdownCustomBlockBuilder? builderFor(String tag) =>
      _builders[_normalizeTag(tag)];

  /// Creates a new registry combining this registry with [other].
  ///
  /// Entries in [other] take precedence when both define the same tag.
  MarkdownBlockRegistry merge(MarkdownBlockRegistry other) {
    return MarkdownBlockRegistry(
      builders: <String, MarkdownCustomBlockBuilder>{
        ..._builders,
        ...other._builders,
      },
    );
  }

  static String _normalizeTag(String tag) => tag.trim().toLowerCase();
}
