import Cocoa
import FlutterMacOS

/// Access to the custom ephemeris folder across launches.
///
/// The app is sandboxed: picking a folder grants access only until it quits. A
/// security-scoped bookmark carries that access to the next launch.
enum FolderAccess {
  private static let bookmarkKey = "ephe.customFolderBookmark"

  /// Claimed for as long as the app runs: the engine keeps its files open.
  private static var claimed: URL?

  static func remember(_ url: URL) throws {
    let bookmark = try url.bookmarkData(
      options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
    UserDefaults.standard.set(bookmark, forKey: bookmarkKey)
  }

  /// Call before Flutter starts, since the Dart side opens the folder at once.
  /// On failure the Ephemeris Manager reports the folder as unreadable.
  static func restore() {
    guard let bookmark = UserDefaults.standard.data(forKey: bookmarkKey) else { return }
    do {
      var isStale = false
      let url = try URL(
        resolvingBookmarkData: bookmark, options: [.withSecurityScope, .withoutUI],
        relativeTo: nil, bookmarkDataIsStale: &isStale)
      guard url.startAccessingSecurityScopedResource() else {
        NSLog("[ephe] access to the custom folder was refused")
        return
      }
      claimed = url
      if isStale { try remember(url) }
    } catch {
      NSLog("[ephe] could not restore access to the custom folder: \(error)")
    }
  }

  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "swe_dashboard/folder_access", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "remember", let path = call.arguments as? String else {
        result(FlutterMethodNotImplemented)
        return
      }
      do {
        try remember(URL(fileURLWithPath: path, isDirectory: true))
        result(nil)
      } catch {
        result(
          FlutterError(
            code: "bookmark_failed", message: error.localizedDescription, details: nil))
      }
    }
  }
}

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    FolderAccess.restore()

    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    FolderAccess.register(with: flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }
}
