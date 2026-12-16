// ignore_for_file: avoid_print

import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

/// Automated Cross-Platform Release Orchestration & Trimming Tool.
///
/// Features:
/// - Enforces optimized release build flags (`--split-debug-info`, `--tree-shake-icons`).
/// - Verifies that output installer / portable archive stays under 30.0 MB ("Potato PC Guarantee").
/// - Calculates SHA-256 hashes and writes `SHA256SUMS.txt`.
Future<void> main(List<String> args) async {
  final stopwatch = Stopwatch()..start();
  print('===============================================================');
  print('  Zestage Release Build & Size Verification Automation Tool');
  print('===============================================================');

  final currentPlatform = Platform.operatingSystem;
  final projectRoot = Directory.current.path;
  final symbolsDir = p.join(projectRoot, 'build', currentPlatform, 'symbols');
  final packagingDir = p.join(projectRoot, 'build', 'packaging', currentPlatform);

  Directory(symbolsDir).createSync(recursive: true);
  Directory(packagingDir).createSync(recursive: true);

  print('Current Platform: $currentPlatform');
  print('Project Root:     $projectRoot');
  print('Symbols Output:   $symbolsDir');
  print('Packaging Output: $packagingDir');
  print('---------------------------------------------------------------');

  // 1. Build Flutter release with AOT size trimming flags
  print('\n[1/3] Building Flutter release ($currentPlatform)...');
  final buildArgs = [
    'build',
    currentPlatform,
    '--release',
    '--split-debug-info=$symbolsDir',
    '--tree-shake-icons',
  ];

  if (args.contains('--obfuscate')) {
    buildArgs.add('--obfuscate');
  }

  print('Executing: flutter ${buildArgs.join(' ')}');
  final buildProcess = await Process.start(
    'flutter',
    buildArgs,
    runInShell: true,
    mode: ProcessStartMode.inheritStdio,
  );

  final exitCode = await buildProcess.exitCode;
  if (exitCode != 0) {
    stderr.writeln('Build failed with exit code $exitCode');
    exit(exitCode);
  }

  // 2. Locate or create release packages
  print('\n[2/3] Analyzing release artifacts and sizes...');
  final targetArtifacts = <File>[];

  if (Platform.isWindows) {
    final releaseDir = Directory(p.join(projectRoot, 'build', 'windows', 'x64', 'runner', 'Release'));
    if (releaseDir.existsSync()) {
      // Create portable archive
      final zipFile = File(p.join(packagingDir, 'Zestage-windows-x64-portable.zip'));
      print('Creating portable zip archive: ${zipFile.path}...');
      
      // Use powershell Compress-Archive on Windows
      final zipResult = await Process.run('powershell', [
        '-NoProfile',
        '-Command',
        'Compress-Archive -Path "${releaseDir.path}\\*" -DestinationPath "${zipFile.path}" -Force'
      ]);

      if (zipResult.exitCode == 0 && zipFile.existsSync()) {
        targetArtifacts.add(zipFile);
      }
    }
  } else if (Platform.isLinux) {
    final debFiles = Directory(packagingDir)
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.deb') || f.path.endsWith('.AppImage'));
    targetArtifacts.addAll(debFiles);
  } else if (Platform.isMacOS) {
    final dmgFiles = Directory(packagingDir)
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.dmg'));
    targetArtifacts.addAll(dmgFiles);
  }

  // 3. Size Verification and Checksum Generation
  print('\n[3/3] Generating SHA-256 checksums and checking thresholds...');
  final checksumsFile = File(p.join(packagingDir, 'SHA256SUMS.txt'));
  final checksumBuffer = StringBuffer();
  const maxAllowedSizeMB = 30.0;
  var allWithinThreshold = true;

  if (targetArtifacts.isEmpty) {
    print('Notice: No final installer/archive found in $packagingDir yet.');
    print('Run platform-specific packaging scripts in packaging/$currentPlatform/ to produce them.');
  }

  for (final file in targetArtifacts) {
    final bytes = await file.readAsBytes();
    final hash = sha256.convert(bytes).toString();
    final sizeMB = bytes.length / (1024 * 1024);
    final fileName = p.basename(file.path);

    checksumBuffer.writeln('$hash  $fileName');
    print('  - $fileName');
    print('    Size:   ${sizeMB.toStringAsFixed(2)} MB');
    print('    SHA256: $hash');

    if (sizeMB > maxAllowedSizeMB) {
      stderr.writeln('    WARNING: Exceeds 30.0 MB threshold (${sizeMB.toStringAsFixed(2)} MB > $maxAllowedSizeMB MB)');
      allWithinThreshold = false;
    } else {
      print('    Status: PASS (<= 30.0 MB threshold)');
    }
  }

  if (checksumBuffer.isNotEmpty) {
    await checksumsFile.writeAsString(checksumBuffer.toString());
    print('\nWrote checksums to: ${checksumsFile.path}');
  }

  stopwatch.stop();
  print('\n---------------------------------------------------------------');
  print('Release Pipeline Completed in ${stopwatch.elapsed.inSeconds}s');
  if (allWithinThreshold) {
    print('All artifacts adhere to the <30MB Potato PC Guarantee.');
  } else {
    print('Some artifacts exceeded the size threshold.');
  }
  print('===============================================================');
}
