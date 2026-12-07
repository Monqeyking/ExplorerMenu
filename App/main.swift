import Cocoa

/// Invisible helper app: carries out what the Finder extension asks for through explorermenu:// links.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Puts ExplorerMenu in the Accessibility list so the user can switch it on once.
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        quitWhenIdle()
    }

    /// The helper only runs while it has work. macOS starts it again for the next explorermenu:// link.
    private var quitTimer: Timer?
    private func quitWhenIdle(after seconds: TimeInterval = 2) {
        quitTimer?.invalidate()
        quitTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { _ in
            NSApp.terminate(nil)
        }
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
        // Wait until the follow-up steps (rename, Finder shortcut) are done before quitting.
        defer { quitWhenIdle() }
        let paths = (components.queryItems ?? [])
            .filter { $0.name == "path" }
            .compactMap(\.value)
            .map { URL(fileURLWithPath: $0) }

        if action == "toggle-hidden" {
            toggleHiddenItems()
            return
        }
        guard let folder = paths.first else { return }

        switch action {
        case "paste":
            move(Array(paths.dropFirst()), into: folder)
        case "new-text":
            create(in: folder, baseName: L("New Text Document"), ext: "txt")
        case "new-word":
            create(in: folder, baseName: L("New Microsoft Word Document"), ext: "docx", template: "Leeg.docx")
        case "new-excel":
            create(in: folder, baseName: L("New Microsoft Excel Worksheet"), ext: "xlsx", template: "Leeg.xlsx")
        case "terminal":
            openTerminal(at: folder)
        default:
            break
        }
    }

    /// "Name.ext", or "Name (2).ext", "Name (3).ext", ... when that is taken, like Windows.
    private func uniqueURL(in folder: URL, baseName: String, ext: String) -> URL {
        func candidate(_ n: Int) -> URL {
            let name = n == 1 ? baseName : "\(baseName) (\(n))"
            let url = folder.appendingPathComponent(name)
            return ext.isEmpty ? url : url.appendingPathExtension(ext)
        }
        var n = 1
        while FileManager.default.fileExists(atPath: candidate(n).path) { n += 1 }
        return candidate(n)
    }

    /// Makes a new item with a free name, then selects it in Finder.
    private func create(in folder: URL, baseName: String, ext: String, template: String? = nil) {
        let fm = FileManager.default
        let url = uniqueURL(in: folder, baseName: baseName, ext: ext)
        do {
            if let template {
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

    /// Paste after Cut: moves the items into the folder and selects them there.
    private func move(_ sources: [URL], into folder: URL) {
        let fm = FileManager.default
        let target = folder.standardizedFileURL.path
        var moved: [URL] = []
        for source in sources.map(\.standardizedFileURL) {
            guard fm.fileExists(atPath: source.path) else { continue }
            // Already there, or a folder into itself: leave it alone.
            if source.deletingLastPathComponent().path == target { continue }
            if target == source.path || target.hasPrefix(source.path + "/") { continue }
            let destination = uniqueURL(in: folder, baseName: source.deletingPathExtension().lastPathComponent,
                                        ext: source.pathExtension)
            do {
                try fm.moveItem(at: source, to: destination)
                moved.append(destination)
            } catch {
                NSLog("ExplorerMenu: could not move \(source.path): \(error)")
            }
        }
        if !moved.isEmpty { NSWorkspace.shared.activateFileViewerSelecting(moved) }
    }

    /// Shows or hides hidden files in Finder. The setting is saved first, so the menu's check mark and a
    /// Finder restart agree. With Accessibility, Finder's own Shift-Command-Period then switches at once;
    /// without it, Finder is restarted to pick up the setting.
    private func toggleHiddenItems() {
        let key = "AppleShowAllFiles" as CFString, domain = "com.apple.finder" as CFString
        let shown = (CFPreferencesCopyAppValue(key, domain) as? Bool) ?? false
        CFPreferencesSetAppValue(key, !shown as CFBoolean, domain)
        CFPreferencesAppSynchronize(domain)

        guard AXIsProcessTrusted(),
              let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first else {
            // killall lets launchd start Finder again by itself; a normal quit would leave it closed.
            let killall = Process()
            killall.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
            killall.arguments = ["Finder"]
            try? killall.run()
            return
        }
        finder.activate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            // Finder only takes the shortcut when Command and Shift are pressed as keys of their own.
            let source = CGEventSource(stateID: .hidSystemState)
            func post(_ key: CGKeyCode, down: Bool, flags: CGEventFlags) {
                let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down)
                event?.flags = flags
                event?.post(tap: .cghidEventTap)
            }
            let both: CGEventFlags = [.maskCommand, .maskShift]
            post(55, down: true, flags: .maskCommand)   // Command
            post(56, down: true, flags: both)           // Shift
            post(47, down: true, flags: both)           // Period
            post(47, down: false, flags: both)
            post(56, down: false, flags: .maskCommand)
            post(55, down: false, flags: [])
        }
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
