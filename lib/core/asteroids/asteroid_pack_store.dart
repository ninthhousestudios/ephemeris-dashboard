// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// Platform seam for the installed asteroid data pack. Native reads it from
/// `<ephe root>/asteroids/`; web has no managed directory, so there is never a
/// pack there. Same split as the atlas store.
library;

export 'asteroid_pack_store_io.dart'
    if (dart.library.js_interop) 'asteroid_pack_store_web.dart';
