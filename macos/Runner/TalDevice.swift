import AVFoundation
import Cocoa
import FlutterMacOS
import UniformTypeIdentifiers

/// Move sounds and system file panels for backups and exports. Shared by the
/// Xcode runner and tool/MacRunner.swift.
final class TalDevice: NSObject {
  private static var shared: TalDevice?
  private var players: [String: [AVAudioPlayer]] = [:]
  private let audio = DispatchQueue(label: "tal.sounds", qos: .userInitiated)

  static func register(with messenger: FlutterBinaryMessenger) {
    let device = TalDevice()
    shared = device
    FlutterMethodChannel(name: "tal/device", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in device.handle(call, result) }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch call.method {
    case "loadSounds":
      let names = call.arguments as? [String] ?? []
      audio.async { self.load(names) }
      result(nil)
    case "play":
      let name = call.arguments as? String ?? ""
      audio.async { self.play(name) }
      result(nil)
    case "saveFile":
      guard let arguments = call.arguments as? [String: Any],
            let bytes = arguments["bytes"] as? FlutterStandardTypedData else {
        return result(FlutterError(code: "file", message: "Missing file contents.", details: nil))
      }
      let panel = NSSavePanel()
      panel.nameFieldStringValue = arguments["name"] as? String ?? "Tal"
      if arguments["mime"] as? String == "image/png" {
        panel.allowedContentTypes = [.png]
      }
      show(panel) { url in
        guard let url else { return result(false) }
        do {
          try bytes.data.write(to: url, options: .atomic)
          result(true)
        } catch {
          result(FlutterError(code: "file", message: error.localizedDescription, details: nil))
        }
      }
    case "installUpdate":
      saveUpdate(call, result)
    case "openText":
      let panel = NSOpenPanel()
      panel.allowsMultipleSelection = false
      panel.canChooseDirectories = false
      show(panel) { url in
        guard let url else { return result(nil) }
        do {
          result(try String(contentsOf: url, encoding: .utf8))
        } catch {
          result(FlutterError(code: "file", message: error.localizedDescription, details: nil))
        }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // Keep the running app in place. The user chooses where to save the
  // verified DMG and Finder handles the normal drag-to-Applications step.
  private func saveUpdate(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    guard let args = call.arguments as? [String: String],
          let path = args["path"], let version = args["version"],
          let cache = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first,
          let identifier = Bundle.main.bundleIdentifier else {
      return result(FlutterError(code: "update", message: "Missing download.", details: nil))
    }
    let root = cache.appendingPathComponent(identifier).appendingPathComponent("tal-updates")
    let source = URL(fileURLWithPath: path).resolvingSymlinksInPath()
    let job = source.deletingLastPathComponent()
    guard source.lastPathComponent == "Tal-\(version)-arm64.dmg",
          job.lastPathComponent.hasPrefix("job-"),
          job.deletingLastPathComponent().path == root.resolvingSymlinksInPath().path else {
      return result(FlutterError(code: "update", message: "Invalid disk image path.", details: nil))
    }
    let panel = NSSavePanel()
    panel.nameFieldStringValue = source.lastPathComponent
    panel.allowedContentTypes = [UTType(filenameExtension: "dmg") ?? .diskImage]
    show(panel) { url in
      guard let url else { return result(false) }
      DispatchQueue.global(qos: .userInitiated).async {
        do {
          let data = try Data(contentsOf: source, options: .mappedIfSafe)
          try data.write(to: url, options: .atomic)
          let properties: [String: Any] = [
            kLSQuarantineTypeKey as String: kLSQuarantineTypeWebDownload,
            kLSQuarantineOriginURLKey as String: URL(string: "https://github.com/ganeshapp/Tal/releases")!
          ]
          try (url as NSURL).setResourceValue(properties, forKey: .quarantinePropertiesKey)
          DispatchQueue.main.async {
            NSWorkspace.shared.activateFileViewerSelecting([url])
            result(true)
          }
        } catch {
          DispatchQueue.main.async {
            result(FlutterError(code: "update", message: error.localizedDescription, details: nil))
          }
        }
      }
    }
  }

  private func show(_ panel: NSSavePanel, _ done: @escaping (URL?) -> Void) {
    let finish: (NSApplication.ModalResponse) -> Void = { done($0 == .OK ? panel.url : nil) }
    if let window = NSApp.mainWindow ?? NSApp.windows.first {
      panel.beginSheetModal(for: window, completionHandler: finish)
    } else {
      panel.begin(completionHandler: finish)
    }
  }

  private func load(_ names: [String]) {
    guard players.isEmpty else { return }
    for name in names {
      let key = FlutterDartProject.lookupKey(forAsset: name)
      guard let url = Self.asset(key) else { continue }
      // Two of each, so a quick reply does not cut off the move before it.
      players[name] = (0..<2).compactMap { _ in
        let player = try? AVAudioPlayer(contentsOf: url)
        player?.prepareToPlay()
        return player
      }
    }
  }

  private func play(_ name: String) {
    guard let voices = players[name], !voices.isEmpty else { return }
    let voice = voices.first { !$0.isPlaying } ?? voices[0]
    voice.currentTime = 0
    voice.play()
  }

  private static func asset(_ key: String) -> URL? {
    if let url = Bundle.main.url(forResource: key, withExtension: nil) { return url }
    // lookupKey is relative to the main bundle or to App.framework, depending
    // on how the app was packaged.
    let tail = key.components(separatedBy: "flutter_assets/").last ?? key
    let url = Bundle.main.bundleURL
      .appendingPathComponent("Contents/Frameworks/App.framework/Resources/flutter_assets/\(tail)")
    return FileManager.default.fileExists(atPath: url.path) ? url : nil
  }
}
