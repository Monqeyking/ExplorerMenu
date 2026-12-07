import Cocoa
import FinderSync

/// Adds Windows-style entries to Finder's right-click menu.
/// The extension is sandboxed, so file work is handed to the ExplorerMenu app through its URL scheme.
@objc(FinderSync)
final class FinderSync: FIFinderSync {
    override init() {
        super.init()
        // Show the menu everywhere, not only in a few watched folders.
        FIFinderSyncController.default().directoryURLs = [URL(fileURLWithPath: "/")]
    }

    override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        let menu = NSMenu(title: "")
        switch menuKind {
        case .contextualMenuForContainer:
            let newMenu = NSMenu(title: L("New"))
            newMenu.addItem(item(L("Text Document"), #selector(newTextFile(_:)), symbol: "doc.text"))
            // Office entries only appear when that app is installed, checked each time the menu opens.
            for (index, document) in OfficeDocument.all.enumerated() where document.isInstalled {
                let officeItem = item(document.menuTitle, #selector(newOfficeDocument(_:)), symbol: document.symbol)
                officeItem.tag = index
                newMenu.addItem(officeItem)
            }
            let newItem = NSMenuItem(title: L("New"), action: nil, keyEquivalent: "")
            newItem.image = NSImage(systemSymbolName: "plus.square", accessibilityDescription: nil)
            newItem.submenu = newMenu
            menu.addItem(newItem)
            if !CutList.paths.isEmpty {
                menu.addItem(item(L("Paste"), #selector(paste(_:)), symbol: "doc.on.clipboard.fill"))
            }
            let hiddenItem = item(L("Hidden items"), #selector(toggleHiddenItems(_:)), symbol: "eye")
            hiddenItem.state = HiddenItems.shown ? .on : .off
            menu.addItem(hiddenItem)
            menu.addItem(item(L("Open in Terminal"), #selector(openInTerminal(_:)), symbol: "terminal"))
            menu.addItem(item(L("Copy as Path"), #selector(copyPath(_:)), symbol: "doc.on.clipboard"))
        case .contextualMenuForItems:
            menu.addItem(item(L("Cut"), #selector(cut(_:)), symbol: "scissors"))
            menu.addItem(item(L("Open in Terminal"), #selector(openInTerminal(_:)), symbol: "terminal"))
            menu.addItem(item(L("Copy as Path"), #selector(copyPath(_:)), symbol: "doc.on.clipboard"))
        default:
            return nil
        }
        return menu
    }

    private func item(_ title: String, _ action: Selector, symbol: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        return item
    }

    // MARK: - Actions

    @objc private func newTextFile(_ sender: AnyObject?) {
        guard let folder = targetFolder() else { return }
        send("new-text", paths: [folder])
    }

    @objc private func newOfficeDocument(_ sender: AnyObject?) {
        guard let tag = (sender as? NSMenuItem)?.tag, OfficeDocument.all.indices.contains(tag),
              let folder = targetFolder() else { return }
        send(OfficeDocument.all[tag].action, paths: [folder])
    }

    /// Remembers the selected items. Nothing moves until Paste, like Windows.
    @objc private func cut(_ sender: AnyObject?) {
        let selected = FIFinderSyncController.default().selectedItemURLs() ?? []
        guard !selected.isEmpty else { return }
        CutList.paths = selected.map(\.path)
    }

    /// Moves the cut items into the folder that was right-clicked.
    @objc private func paste(_ sender: AnyObject?) {
        guard let folder = targetFolder() else { return }
        let sources = CutList.paths.map { URL(fileURLWithPath: $0) }
        guard !sources.isEmpty else { return }
        CutList.paths = []
        send("paste", paths: [folder] + sources)
    }

    @objc private func toggleHiddenItems(_ sender: AnyObject?) {
        send("toggle-hidden", paths: [])
    }

    @objc private func openInTerminal(_ sender: AnyObject?) {
        let selected = FIFinderSyncController.default().selectedItemURLs() ?? []
        let folder = selected.first.map { $0.hasDirectoryPath ? $0 : $0.deletingLastPathComponent() } ?? targetFolder()
        guard let folder else { return }
        send("terminal", paths: [folder])
    }

    @objc private func copyPath(_ sender: AnyObject?) {
        let selected = FIFinderSyncController.default().selectedItemURLs() ?? []
        let urls = selected.isEmpty ? [targetFolder()].compactMap { $0 } : selected
        guard !urls.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(urls.map(\.path).joined(separator: "\n"), forType: .string)
    }

    private func targetFolder() -> URL? {
        FIFinderSyncController.default().targetedURL()
    }

    /// Hands the action to the non-sandboxed app, e.g. explorermenu://new-text?path=/Users/x/Documents
    private func send(_ action: String, paths: [URL]) {
        var components = URLComponents()
        components.scheme = "explorermenu"
        components.host = action
        components.queryItems = paths.map { URLQueryItem(name: "path", value: $0.path) }
        guard let url = components.url else { return }
        NSWorkspace.shared.open(url)
    }
}

/// Items waiting to be pasted, kept in the extension's own settings so they survive a Finder restart.
enum CutList {
    private static let key = "cutPaths"
    static var paths: [String] {
        get { UserDefaults.standard.stringArray(forKey: key) ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}

/// Whether Finder shows hidden files, read from Finder's own setting (read-only entitlement).
enum HiddenItems {
    static var shown: Bool {
        UserDefaults(suiteName: "com.apple.finder")?.bool(forKey: "AppleShowAllFiles") ?? false
    }
}

/// Office file types for the "New" menu. The ExplorerMenu app holds an empty template for each.
struct OfficeDocument {
    let menuTitle: String
    let bundleIdentifier: String
    let action: String
    let symbol: String

    static var all: [OfficeDocument] { [
        OfficeDocument(menuTitle: L("Microsoft Word Document"), bundleIdentifier: "com.microsoft.Word",
                       action: "new-word", symbol: "doc.richtext"),
        OfficeDocument(menuTitle: L("Microsoft Excel Worksheet"), bundleIdentifier: "com.microsoft.Excel",
                       action: "new-excel", symbol: "tablecells"),
    ] }

    var isInstalled: Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) != nil
    }
}

/// Looks up a menu text in the extension's Localizable.strings, in the user's language.
func L(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}
