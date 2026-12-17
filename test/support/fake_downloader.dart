// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:swe_dashboard/core/ephe/download_spec.dart';
import 'package:swe_dashboard/core/ephe/downloader.dart';

/// Records what is asked of it. Each transfer runs until the test ends it
/// through [transfers], or until it is cancelled.
class FakeDownloader extends EphemerisDownloader {
  FakeDownloader() : super(Dio());

  final requested = <DownloadSpec>[];
  final transfers = <String, StreamController<DownloadProgress>>{};

  List<String> get filenames => [for (final s in requested) s.filename];

  void fail(String filename, Object error) => transfers[filename]!
    ..addError(error)
    ..close();

  @override
  Stream<DownloadProgress> download({
    required DownloadSpec spec,
    required String destDir,
    CancelToken? cancel,
  }) {
    requested.add(spec);
    final transfer = transfers[spec.filename] =
        StreamController<DownloadProgress>();
    cancel?.whenCancel.then((_) {
      if (!transfer.isClosed) {
        fail(spec.filename, const DownloadFailed('Cancelled.'));
      }
    });
    return transfer.stream;
  }
}
