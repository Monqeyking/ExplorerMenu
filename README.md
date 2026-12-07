# ExplorerMenu

Windows Explorer's right-click menu for the macOS Finder.

Right-click an empty spot in any Finder window (or on the desktop) and you get (Finder already has New Folder, so that one is left out):

- **New ▸ Text Document**
- **New ▸ Microsoft Word Document** and **Microsoft Excel Worksheet**, only shown when Word or Excel is installed
- **Paste**: moves items you chose **Cut** on into this folder (only shown after a Cut)
- **Hidden items**: shows or hides hidden files, with a check mark when they are shown
- **Open in Terminal**: opens the folder in Ghostty if installed, otherwise in Terminal
- **Copy as Path**: copies the full path of the folder or the selected items

Right-click files or folders and you get **Cut**, **Open in Terminal** and **Copy as Path**. Cut items stay where they are until you Paste them, like in Windows. If the folder already has an item with that name, the pasted item becomes "Name (2)".

New items get the names Windows uses ("New Text Document.txt", "New Text Document (2).txt", ...), are selected, and are ready to be renamed right away.

## Languages

The menu and the new item names follow your Mac's language:

| Language | New item |
| --- | --- |
| English | New Text Document.txt |
| Nederlands | Nieuw tekstdocument.txt |
| Deutsch | Neues Textdokument.txt |
| Français | Nouveau document texte.txt |
| Español | Nuevo documento de texto.txt |

To add a language, copy `Localization/en.lproj` to `Localization/<code>.lproj` and translate the right-hand side of each line. Pull requests are welcome.

## Requirements

- macOS 14 or later
- The Xcode Command Line Tools (`xcode-select --install`). Full Xcode is not needed.

## Build and install

```bash
zsh build.sh
cp -R build/ExplorerMenu.app ~/Applications/
open ~/Applications/ExplorerMenu.app
```

Then switch the extension on once in **System Settings ▸ General ▸ Login Items & Extensions**, under Extensions, or from the command line:

```bash
pluginkit -e use -i io.github.monqeyking.explorermenu.finder
```

To start renaming new items right away, ExplorerMenu asks for the **Accessibility** permission on first launch. Without it everything else still works: the new item is just selected, and **Hidden items** restarts Finder instead of switching at once.

By default the build is signed ad hoc. To sign with your own certificate:

```bash
SIGN_IDENTITY="Your Certificate Name" zsh build.sh
```

## How it works

- `FinderExtension/` is a sandboxed Finder Sync extension that builds the menu.
- Because a sandboxed extension cannot write to any folder, it hands the work to the small helper app in `App/` through an `explorermenu://` link. The helper app has no window or Dock icon, and quits itself two seconds after each job; macOS starts it again for the next one.
- `make_templates.py` writes the empty `.docx` and `.xlsx` templates during the build.

## License

[MIT](LICENSE)
