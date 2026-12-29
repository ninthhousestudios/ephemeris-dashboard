// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

@visibleForTesting
const folderAccessChannel = MethodChannel('swe_dashboard/folder_access');

/// Keep access to a folder the user just picked for the next launches.
///
/// Only the sandboxed macOS app needs this: a pick grants access until the app
/// quits. The runner saves a security-scoped bookmark, and claims it at launch
/// before Flutter starts (`FolderAccess` in `MainFlutterWindow.swift`), so no
/// Dart code has to wait for it. A no-op elsewhere.
///
/// Throws [PlatformException] when the access could not be saved; the folder
/// then still works until the app quits.
Future<void> rememberFolderAccess(String path) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.macOS) return;
  await folderAccessChannel.invokeMethod<void>('remember', path);
}
