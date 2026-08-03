/// Represents a public symbol extracted from an analyzed package.
final class SymbolInfo {
  /// The unique identifier of the symbol (e.g. `class:ArgParser`, `method:Foo.bar`).
  final String id;

  /// Whether this symbol (or its enclosing declaration) was annotated with `@deprecated` or `@Deprecated`.
  final bool isDeprecated;

  /// Creates a new [SymbolInfo] instance.
  ///
  /// Preconditions: [id] must not be empty.
  /// It is an error if [id] is empty.
  SymbolInfo({
    required this.id,
    required this.isDeprecated,
  }) {
    if (id.isEmpty) {
      throw ArgumentError.value(id, 'id', 'Symbol id must not be empty.');
    }
  }

  @override
  String toString() => '$id (deprecated: $isDeprecated)';
}

/// Represents the classification category of a major version transition.
enum BumpClassification {
  /// No public API symbols were removed or modified (only SDK/dependencies/additive changes).
  zeroApiRemovals('Zero API Removals (SDK/Deps/Additive)'),

  /// All removed symbols were marked `@Deprecated` in the previous major release.
  pureDeprecationCleanup('100% Deprecation Cleanup'),

  /// Some removed symbols were deprecated, but other non-deprecated symbols were also removed.
  mixed('Mixed (Some Deprecated, Some Not)'),

  /// Breaking API removals were introduced without prior deprecation.
  unannouncedBreakage('Unannounced Breaking Changes (0% Deprecated)');

  /// Human-readable label for the classification.
  final String label;

  const BumpClassification(this.label);
}

/// Represents the analysis result of a major version bump transition.
final class BumpAnalysis {
  /// The package name.
  final String package;

  /// The version before the major bump (e.g. `1.6.0`).
  final String fromVersion;

  /// The first version of the new major release (e.g. `2.0.0`).
  final String toVersion;

  /// Total count of public symbols in the previous version.
  final int totalPreviousSymbols;

  /// Total count of public symbols in the new version.
  final int totalNewSymbols;

  /// List of symbols removed that were marked `@Deprecated` in [fromVersion].
  final List<String> deprecatedRemovals;

  /// List of symbols removed that were NOT marked `@Deprecated` in [fromVersion].
  final List<String> undeprecatedRemovals;

  /// The classification of this major version transition.
  final BumpClassification classification;

  /// Creates a new [BumpAnalysis] record.
  BumpAnalysis({
    required this.package,
    required this.fromVersion,
    required this.toVersion,
    required this.totalPreviousSymbols,
    required this.totalNewSymbols,
    required this.deprecatedRemovals,
    required this.undeprecatedRemovals,
    required this.classification,
  });

  /// Converts this analysis result into a JSON-serializable map.
  Map<String, dynamic> toJson() => {
        'package': package,
        'fromVersion': fromVersion,
        'toVersion': toVersion,
        'totalPreviousSymbols': totalPreviousSymbols,
        'totalNewSymbols': totalNewSymbols,
        'deprecatedRemovalsCount': deprecatedRemovals.length,
        'undeprecatedRemovalsCount': undeprecatedRemovals.length,
        'deprecatedRemovals': deprecatedRemovals,
        'undeprecatedRemovals': undeprecatedRemovals,
        'classification': classification.label,
      };
}
