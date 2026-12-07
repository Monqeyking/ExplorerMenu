import Cocoa

/// Invisible helper app: carries out what the Finder extension asks for through explorermenu:// links.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Puts ExplorerMenu in the Accessibility list so the user can switch it on once.
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSAppleEventManager.shared().setEventHandler(
            self, andSelector: #selector(handleURL(_:reply:)),
            forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
    }

    @objc private func handleURL(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let text = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              let components = URLComponents(string: text),
              let action = components.host else { return }
        let folders = (components.queryItems ?? [])
            .filter { $0.name == "path" }
            .compactMap(\.value)
            .map { URL(fileURLWithPath: $0, isDirectory: true) }
        guard let folder = folders.first else { return }

        switch action {
        case "new-folder":
            create(in: folder, baseName: L("New folder"), ext: nil, isFolder: true)
        case "new-text":
            create(in: folder, baseName: L("New Text Document"), ext: "txt", isFolder: false)
        case "new-word":
            create(in: folder, baseName: L("New Microsoft Word Document"), ext: "docx", isFolder: false, template: "Leeg.docx")
        case "new-excel":
            create(in: folder, baseName: L("New Microsoft Excel Worksheet"), ext: "xlsx", isFolder: false, template: "Leeg.xlsx")
        case "terminal":
            openTerminal(at: folder)
        default:
            break
        }
    }

    /// Makes "Name", "Name (2)", ... like Windows, then selects it in Finder.
    private func create(in folder: URL, baseName: String, ext: String?, isFolder: Bool, template: String? = nil) {
        let fm = FileManager.default
        func candidate(_ n: Int) -> URL {
            let name = n == 1 ? baseName : "\(baseName) (\(n))"
            let url = folder.appendingPathComponent(name, isDirectory: isFolder)
            return ext.map { url.appendingPathExtension($0) } ?? url
        }
        var n = 1
        while fm.fileExists(atPath: candidate(n).path) { n += 1 }
        let url = candidate(n)
        do {
            if isFolder {
                try fm.createDirectory(at: url, withIntermediateDirectories: false)
            } else if let template {
                // Office files must be valid zip packages, so copy an empty one from the app bundle.
                guard let source = Bundle.main.url(forResource: template, withExtension: nil) else {
                    NSLog("ExplorerMenu: template \(template) missing")
                    return
                }
                try fm.copyItem(at: source, to: url)
            } else {
                try Data().write(to: url, options: .withoutOverwriting)
            }
        } catch {
            NSLog("ExplorerMenu: could not create \(url.path): \(error)")
            return
        }
        NSWorkspace.shared.activateFileViewerSelecting([url])
        // Start renaming right away, like Windows. Finder needs a moment to select the new item.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { Self.pressReturn() }
    }

    /// Return on a selected Finder item starts renaming. Needs the Accessibility permission.
    private static func pressReturn() {
        guard AXIsProcessTrusted() else { return }
        let source = CGEventSource(stateID: .hidSystemState)
        for keyDown in [true, false] {
            CGEvent(keyboardEventSource: source, virtualKey: 36, keyDown: keyDown)?.post(tap: .cghidEventTap)
        }
    }

    /// Opens the folder in Ghostty when installed, otherwise in Terminal.
    private func openTerminal(at folder: URL) {
        let ws = NSWorkspace.shared
        let app = ws.urlForApplication(withBundleIdentifier: "com.mitchellh.ghostty")
            ?? ws.urlForApplication(withBundleIdentifier: "com.apple.Terminal")
        guard let app else { return }
        ws.open([folder], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }
}

/// Looks up a file name in the app's Localizable.strings, in the user's language.
func L(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.prohibited)
app.run()
