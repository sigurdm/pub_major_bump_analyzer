import 'dart:convert';
import 'dart:io';
import 'package:args/args.dart';
import 'package:pool/pool.dart';
import 'package:pub_major_bump_analyzer/pub_major_bump_analyzer.dart';

Future<void> main(List<String> args) async {
  final parser = ArgParser()
    ..addOption(
      'count',
      abbr: 'n',
      defaultsTo: '250',
      help: 'Number of top packages from pub.dev to analyze.',
    )
    ..addOption(
      'concurrency',
      abbr: 'c',
      defaultsTo: '10',
      help: 'Concurrent package download and analysis workers.',
    )
    ..addOption(
      'output',
      abbr: 'o',
      defaultsTo: 'scan_results.json',
      help: 'Output path for the resulting JSON analysis report.',
    );

  final results = parser.parse(args);
  final count = int.parse(results['count'] as String);
  final concurrency = int.parse(results['concurrency'] as String);
  final outputPath = results['output'] as String;

  print('Fetching top $count packages from pub.dev...');
  final topPackages = await getTopPackages(count);
  print(
      'Fetched ${topPackages.length} packages. Starting concurrent scan (concurrency=$concurrency)...\n');

  final pool = Pool(concurrency);
  final allBumps = <BumpAnalysis>[];

  int index = 0;
  final futures = topPackages.map((pkg) {
    final curIndex = ++index;
    return pool.withResource(() async {
      final res = await analyzePackage(pkg);
      allBumps.addAll(res);
      final safe = res
          .where((b) =>
              b.classification == BumpClassification.pureDeprecationCleanup ||
              b.classification == BumpClassification.zeroApiRemovals)
          .length;
      print(
          '[$curIndex/${topPackages.length}] $pkg: ${res.length} major bumps ($safe safe)');
    });
  });

  await Future.wait(futures);

  print('\n${'=' * 70}');
  print(
      'EMPIRICAL SCAN SUMMARY (${allBumps.length} major bumps across ${topPackages.length} packages)');
  print('=' * 70);

  final summary = <String, int>{};
  for (final b in allBumps) {
    summary[b.classification.label] =
        (summary[b.classification.label] ?? 0) + 1;
  }

  for (final entry in summary.entries) {
    final pct = (entry.value / allBumps.length * 100).toStringAsFixed(1);
    print(
        '${entry.key.padRight(48)}: ${entry.value.toString().padLeft(4)} ($pct%)');
  }

  final pureOrZero =
      (summary[BumpClassification.pureDeprecationCleanup.label] ?? 0) +
          (summary[BumpClassification.zeroApiRemovals.label] ?? 0);
  final pureOrZeroPct = (pureOrZero / allBumps.length * 100).toStringAsFixed(1);

  print('-' * 70);
  print(
      'Total Deprecation-Safe / Zero-Removal Bumps : $pureOrZero / ${allBumps.length} ($pureOrZeroPct%)');
  print('=' * 70);

  final outputFile = File(outputPath);
  outputFile.writeAsStringSync(jsonEncode({
    'totalPackages': topPackages.length,
    'totalBumps': allBumps.length,
    'summary': summary,
    'pureOrZeroSafePercentage': pureOrZeroPct,
    'bumps': allBumps.map((b) => b.toJson()).toList(),
  }));
  print('\nResults saved to ${outputFile.path}');
}
