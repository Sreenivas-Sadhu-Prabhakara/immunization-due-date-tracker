import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Child health data stays on the device. These tests fail the build if that
/// ever stops being true by accident:
///
/// * nothing anywhere in `lib/` reaches for a socket, an HTTP client or a URL;
/// * `lib/domain/` — the whole of the clinical logic — imports no Flutter, no
///   storage and no package, so it runs and is tested without a device.
void main() {
  List<File> dartFilesIn(String directory) => Directory(directory)
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();

  test('the domain holds the rules and nothing else', () {
    final files = dartFilesIn('lib/domain');
    expect(files.length, greaterThanOrEqualTo(5));
  });

  test('no file in lib/domain imports Flutter or anything platform-bound', () {
    const banned = <String>[
      'package:flutter/',
      'package:flutter_test/',
      'package:shared_preferences/',
      'package:qr/',
      'dart:ui',
      'dart:io',
      'dart:isolate',
      'dart:ffi',
    ];
    final offences = <String>[];
    for (final file in dartFilesIn('lib/domain')) {
      for (final line in file.readAsStringSync().split('\n')) {
        final trimmed = line.trim();
        if (!trimmed.startsWith('import ') && !trimmed.startsWith('export ')) {
          continue;
        }
        for (final needle in banned) {
          if (trimmed.contains(needle)) offences.add('${file.path}: $trimmed');
        }
      }
    }
    expect(offences, isEmpty);
  });

  test('nothing in lib makes a network call', () {
    const banned = <String>[
      'package:http',
      'dart:html',
      'HttpClient',
      'Socket.connect',
      'WebSocket',
      'RawDatagramSocket',
      'InternetAddress',
      'launchUrl',
      'url_launcher',
    ];
    final offences = <String>[];
    for (final file in dartFilesIn('lib')) {
      final source = file.readAsStringSync();
      for (final needle in banned) {
        if (source.contains(needle)) offences.add('${file.path}: $needle');
      }
    }
    expect(offences, isEmpty);
  });

  test('no http(s) URL is ever fetched from code', () {
    // URLs appear in the schedule data files, which is the point — they say
    // where a row was read. None belongs in the code.
    final offences = <String>[];
    for (final file in dartFilesIn('lib')) {
      for (final line in file.readAsStringSync().split('\n')) {
        if (line.trimLeft().startsWith('///')) continue;
        if (line.trimLeft().startsWith('//')) continue;
        if (RegExp(r"'https?://").hasMatch(line)) {
          offences.add('${file.path}: ${line.trim()}');
        }
      }
    }
    expect(offences, isEmpty);
  });

  test('lib imports no package beyond the ones the README accounts for', () {
    // Checking the imports rather than the pubspec catches a dependency that
    // is actually reached for, whatever the manifest happens to say.
    const allowed = <String>{'flutter', 'shared_preferences', 'qr'};
    final used = <String>{};
    for (final file in dartFilesIn('lib')) {
      for (final match in RegExp(
        r"import 'package:([a-z_0-9]+)/",
      ).allMatches(file.readAsStringSync())) {
        used.add(match.group(1)!);
      }
    }
    expect(used.difference(allowed), isEmpty);

    final readme = File('README.md').readAsStringSync();
    for (final name in <String>['shared_preferences', 'qr', 'flutter_lints']) {
      expect(
        readme,
        contains(name),
        reason: '$name is not explained in the README',
      );
    }
  });

  test('no font is loaded from anywhere', () {
    // A tool that fetches a font at run time is not offline and leaks that a
    // device opened it.
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec.contains('google_fonts'), isFalse);
    expect(pubspec.contains('fonts:'), isFalse);
    for (final file in dartFilesIn('lib')) {
      final source = file.readAsStringSync();
      expect(source.contains('GoogleFonts'), isFalse, reason: file.path);
      expect(source.contains('fontFamily:'), isFalse, reason: file.path);
    }
    // And the published explainer page must not pull one either.
    final page = File('docs/index.html').readAsStringSync();
    expect(page.contains('fonts.googleapis.com'), isFalse);
    expect(page.contains('fonts.gstatic.com'), isFalse);
  });
}
