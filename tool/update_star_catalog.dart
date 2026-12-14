// Replaces the bundled assets/ephe/sefstars.txt and records every line the new
// file drops in assets/star_catalog/retired-lines.txt. Installed copies are
// updated by treating any line we never shipped as the user's own, so a dropped
// line that is not recorded would come back as a "user star" on every install.
//
// Usage, from the repo root (dart:io only; see gen_atlas.dart on which `dart`):
//   dart tool/update_star_catalog.dart <new-sefstars.txt>
// then update the pinned hash in test/star_catalog_update_test.dart.

import 'dart:io';

void main(List<String> args) {
  if (args.length != 1) {
    stderr.writeln('usage: update_star_catalog.dart <new-sefstars.txt>');
    exit(64);
  }
  final bundled = File('assets/ephe/sefstars.txt');
  final retired = File('assets/star_catalog/retired-lines.txt');
  final next = File(args.single).readAsStringSync();

  final known = {
    for (final line in next.split('\n')) line.trimRight(),
    ...retired.readAsLinesSync(),
  };
  final dropped = [
    for (final line in bundled.readAsLinesSync())
      if (line.trimRight().isNotEmpty && known.add(line.trimRight()))
        line.trimRight(),
  ];
  retired.writeAsStringSync(
    dropped.map((line) => '$line\n').join(),
    mode: FileMode.append,
    flush: true,
  );
  bundled.writeAsStringSync(next, flush: true);
  stdout.writeln('Retired ${dropped.length} line(s).');
}
