// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// The terms the asteroid data pack's texts come under, from the pack's
/// README. The pack requires the source of each text to be shown with it; the
/// naming and meaning texts also carry a licence that is not the Swiss
/// Ephemeris one.
library;

const ccBy4Url = 'https://creativecommons.org/licenses/by/4.0/';
const ccBySa4Url = 'https://creativecommons.org/licenses/by-sa/4.0/';

/// How a text's licence is shown: [name] (linked to [url] when there is one,
/// i.e. for the Creative Commons licences), then [note], if any.
typedef NoteLicence = ({String name, String? url, String note});

/// For a `naming.tsv` `licence` code. An unknown code is shown as it is.
NoteLicence namingLicence(String code) => switch (code) {
  'MPC' => (
    name: 'Minor Planet Center',
    url: null,
    note: 'data freely available to the public',
  ),
  'CC-BY-4.0' => (name: 'CC BY 4.0', url: ccBy4Url, note: 'IAU WGSBN Bulletin'),
  'CC-BY-SA-4.0' => (
    name: 'CC BY-SA 4.0',
    url: ccBySa4Url,
    note: 'from Wikipedia, shortened and edited by Astrodienst',
  ),
  'JPL' => (name: 'JPL Small-Body Database', url: null, note: ''),
  'SE' => (
    name: 'Swiss Ephemeris licence',
    url: null,
    note: 'Astrodienst AG, AGPL-3.0',
  ),
  _ => (name: code, url: null, note: ''),
};

/// The `meaning` column is always English Wikipedia, CC BY-SA 4.0.
const NoteLicence meaningLicence = (
  name: 'CC BY-SA 4.0',
  url: ccBySa4Url,
  note: 'from Wikipedia',
);

/// The pack's copyright and licences, for the app's data notices.
const asteroidPackNotice =
    'Asteroid names, theme lists and discovery notes \u00a9 2026 Astrodienst '
    'AG, part of Swiss Ephemeris, licensed under AGPL-3.0. The naming texts '
    'keep the copyright of their sources: Minor Planet Center data (freely '
    'available to the public), IAU WGSBN Bulletin texts under CC BY 4.0, '
    'Wikipedia texts (shortened and edited by Astrodienst) and the meanings '
    'of names under CC BY-SA 4.0, and JPL Small-Body Database texts. Each '
    'text is shown with its source.';
