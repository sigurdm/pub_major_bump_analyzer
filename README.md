# pub_major_bump_analyzer

An empirical tool to analyze and classify breaking changes and deprecation safety across major version bumps in the [pub.dev](https://pub.dev) ecosystem.

## Motivation

Upgrading leaf dependencies across major version bumps in Dart is historically difficult due to strict upper bounds (`^1.0.0` requiring `<2.0.0`) and single-version resolution.

This tool performs AST-level analysis on consecutive major versions (`v(N-1).latest` $\rightarrow$ `vN.0.0`) to determine whether breaking changes were preceded by deprecation annotations (`@deprecated` / `@Deprecated`), allowing us to quantify how much of the ecosystem could benefit from deprecation-aware SemVer solving (e.g. [dart-lang/pub#4521](https://github.com/dart-lang/pub/issues/4521) or `^^` constraints).

## Classification Categories

1. **Zero API Removals (SDK/Deps/Additive)**: No public API symbols were deleted or modified. The major bump was purely for SDK/dependency constraint bumps or additive features.
2. **100% Deprecation Cleanup**: Public symbols were deleted/modified, but **all** of them were annotated with `@deprecated` or `@Deprecated` in the previous major release.
3. **Mixed (Some Deprecated, Some Not)**: Some removed symbols were deprecated, but additional unannounced breaking changes were also included.
4. **Unannounced Breaking Changes (0% Deprecated)**: Breaking API removals were introduced without prior deprecation.

## Usage

```bash
# Run analysis on the top 250 packages
dart run bin/analyze.dart --count 250 --concurrency 10 --output scan_results.json
```

### Options

* `-n, --count`: Number of top packages from pub.dev to analyze (default: `250`).
* `-c, --concurrency`: Number of concurrent download and analysis workers (default: `10`).
* `-o, --output`: Path to output the JSON summary report (default: `scan_results.json`).
