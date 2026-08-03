import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:pub_semver/pub_semver.dart';
import 'package:tar/tar.dart';
import 'models.dart';
import 'symbol_extractor.dart';

/// Downloads and extracts all `.dart` files under `lib/` from a package archive tarball.
///
/// Returns a map of relative file path to file content string, or `null` if download fails.
///
/// Throws [FormatException] if the archive data cannot be decoded.
Future<Map<String, String>?> downloadAndExtractLib(
  String archiveUrl, {
  http.Client? client,
}) async {
  final httpClient = client ?? http.Client();
  try {
    return await Future(() async {
      final res = await httpClient
          .get(Uri.parse(archiveUrl))
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) return null;
      final bytes = res.bodyBytes;
      List<int> tarBytes;
      try {
        tarBytes = zlib.decode(bytes);
      } catch (_) {
        try {
          tarBytes = gzip.decode(bytes);
        } catch (_) {
          tarBytes = bytes;
        }
      }

      final reader = TarReader(Stream.fromIterable([tarBytes]));
      final files = <String, String>{};
      while (await reader.moveNext()) {
        final entry = reader.current;
        if (entry.name.startsWith('lib/') && entry.name.endsWith('.dart')) {
          try {
            final content = await utf8.decodeStream(entry.contents);
            files[entry.name] = content;
          } catch (_) {}
        }
      }
      return files;
    }).timeout(const Duration(seconds: 30));
  } catch (_) {
    return null;
  } finally {
    if (client == null) {
      httpClient.close();
    }
  }
}

/// Analyzes all major version bumps for a given [pkg] on pub.dev.
///
/// Returns a list of [BumpAnalysis] records for each major version transition.
Future<List<BumpAnalysis>> analyzePackage(
  String pkg, {
  http.Client? client,
}) async {
  final bumps = <BumpAnalysis>[];
  final httpClient = client ?? http.Client();

  try {
    final pkgUrl = 'https://pub.dev/api/packages/$pkg';
    final res = await httpClient
        .get(Uri.parse(pkgUrl))
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) return bumps;

    final data = jsonDecode(res.body);
    final versionsRaw = (data['versions'] as List).cast<Map<String, dynamic>>();

    final versionMap = <Version, String>{};
    for (final v in versionsRaw) {
      final vStr = v['version'] as String;
      final archiveUrl = v['archive_url'] as String?;
      if (archiveUrl == null) continue;
      try {
        final parsed = Version.parse(vStr);
        if (!parsed.isPreRelease) {
          versionMap[parsed] = archiveUrl;
        }
      } catch (_) {}
    }

    final sortedVersions = versionMap.keys.toList()..sort();
    if (sortedVersions.isEmpty) return bumps;

    final byMajor = <int, List<Version>>{};
    for (final v in sortedVersions) {
      byMajor.putIfAbsent(v.major, () => []).add(v);
    }

    final majorKeys = byMajor.keys.toList()..sort();
    for (int m = 0; m < majorKeys.length - 1; m++) {
      final currentMajor = majorKeys[m];
      final nextMajor = majorKeys[m + 1];

      if (nextMajor <= currentMajor) continue;

      final lastInCurrent = byMajor[currentMajor]!.last;
      final firstInNext = byMajor[nextMajor]!.first;

      final url1 = versionMap[lastInCurrent]!;
      final url2 = versionMap[firstInNext]!;

      final lib1 = await downloadAndExtractLib(url1, client: httpClient);
      final lib2 = await downloadAndExtractLib(url2, client: httpClient);

      if (lib1 == null || lib2 == null) continue;

      final syms1 = extractPublicSymbols(lib1);
      final syms2 = extractPublicSymbols(lib2);

      final depRemovals = <String>[];
      final undepRemovals = <String>[];

      for (final entry in syms1.entries) {
        if (!syms2.containsKey(entry.key)) {
          if (entry.value.isDeprecated) {
            depRemovals.add(entry.key);
          } else {
            undepRemovals.add(entry.key);
          }
        }
      }

      BumpClassification classification;
      if (depRemovals.isEmpty && undepRemovals.isEmpty) {
        classification = BumpClassification.zeroApiRemovals;
      } else if (undepRemovals.isEmpty && depRemovals.isNotEmpty) {
        classification = BumpClassification.pureDeprecationCleanup;
      } else if (depRemovals.isNotEmpty && undepRemovals.isNotEmpty) {
        classification = BumpClassification.mixed;
      } else {
        classification = BumpClassification.unannouncedBreakage;
      }

      bumps.add(BumpAnalysis(
        package: pkg,
        fromVersion: lastInCurrent.toString(),
        toVersion: firstInNext.toString(),
        totalPreviousSymbols: syms1.length,
        totalNewSymbols: syms2.length,
        deprecatedRemovals: depRemovals,
        undeprecatedRemovals: undepRemovals,
        classification: classification,
      ));
    }
  } catch (_) {
  } finally {
    if (client == null) {
      httpClient.close();
    }
  }

  return bumps;
}

/// Fetches the top [count] popular packages from pub.dev.
Future<List<String>> getTopPackages(int count, {http.Client? client}) async {
  final httpClient = client ?? http.Client();
  try {
    final res = await httpClient
        .get(Uri.parse('https://pub.dev/api/package-name-completion-data'));
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body);
      final list = (data['packages'] as List).cast<String>();
      return list.take(count).toList();
    }
    return [];
  } finally {
    if (client == null) {
      httpClient.close();
    }
  }
}
