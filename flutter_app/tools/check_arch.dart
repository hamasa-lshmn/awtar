// Architecture gate: run from flutter_app/ with `dart tools/check_arch.dart`.
//  * no lib/ file over [maxLines] (500)
//  * pure domain layers (theory/, analysis/stages/, tab/) must not import Flutter or UI
//  * application/ must not import screens/ or widgets/
import 'dart:io';

const maxLines = 500;

void main() {
  final problems = <String>[];
  for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
    if (!f.path.endsWith('.dart')) continue;
    final path = f.path.replaceAll('\\', '/');
    final lines = f.readAsLinesSync();
    if (lines.length > maxLines) {
      problems.add('$path: ${lines.length} lines (max $maxLines)');
    }
    final imports = lines
        .map((l) => l.trim())
        .where((l) => l.startsWith('import ') || l.startsWith('export '));

    final isPureDomain = path.startsWith('lib/theory/') ||
        path.startsWith('lib/analysis/stages/') ||
        path.startsWith('lib/tab/');

    if (isPureDomain) {
      for (final i in imports) {
        if (i.contains('package:flutter') ||
            i.contains('package:flutter_riverpod') ||
            i.contains('dart:ui') ||
            i.contains('/screens/') ||
            i.contains('/widgets/')) {
          problems.add('$path: pure domain violation -> $i');
        }
      }
    } else if (path.startsWith('lib/application/')) {
      for (final i in imports) {
        if (i.contains('/screens/') ||
            i.contains('/widgets/') ||
            i.contains('package:flutter/material.dart')) {
          problems.add('$path: application imports UI -> $i');
        }
      }
    }
  }
  if (problems.isEmpty) {
    stdout.writeln('architecture OK (max $maxLines lines, pure domain enforced)');
  } else {
    problems.forEach(stderr.writeln);
    exit(1);
  }
}
