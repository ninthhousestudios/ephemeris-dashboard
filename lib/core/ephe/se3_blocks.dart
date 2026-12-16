// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'filename_parser.dart';
import 'types.dart';

/// The families of the older `.se1` chunks, all three of which one `.se3`
/// replaces.
const se1ChunkFamilies = {
  BodyFamily.planets,
  BodyFamily.moon,
  BodyFamily.mainAsteroids,
};

/// The first year of the 600-year block chunk file [f] is named for. Not always
/// [EpheFile.startYear], which for a file listed from the manifest is where its
/// data begin: `seplm132.se3` is block -13200 and starts in -12999.
int? blockOf(EpheFile f) => parseEpheFilename(f.filename, 0)?.startYear;

/// The installed `.se3` files, by the first year of their 600-year block.
///
/// Where a block has one, the engine ignores every `.se1` chunk of that block,
/// whichever body is asked for (swisseph-rs `open_ephemeris_files`).
Map<int, EpheFile> se3ByBlock(Iterable<EpheFile> files) => {
  for (final f in files)
    if (f.family == BodyFamily.se3 && f.status == EpheFileStatus.installed)
      f.startYear: f,
};

/// The first years of the blocks that have an installed `.se1` chunk.
Set<int> se1Blocks(Iterable<EpheFile> files) => {
  for (final f in files)
    if (se1ChunkFamilies.contains(f.family) &&
        f.status == EpheFileStatus.installed)
      f.startYear,
};
