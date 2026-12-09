[🇧🇷 Leia em português](README.pt-BR.md)

# Bilhetes

**Sticky notes that float on your Mac.** Every note is a colored bubble in a corner of the screen; click it and the note opens right beside it, ready to type. Notes sync across your Macs through iCloud.

<p align="center"><img src="docs/imagens/bilhetes.png" width="372" alt="Bilhetes: colored bubbles in a column with open notes beside them"></p>

A native app written in Swift, SwiftUI and AppKit, with no third-party dependencies, no account to create and no privacy permissions to grant.

> *Bilhete* is Portuguese for a short handwritten note, the kind you leave on the fridge.
>
> **The app is currently in Portuguese (pt-BR) only.** English localization is planned.

## Download

1. Download **Bilhetes.zip** from the [latest release](../../releases/latest).
2. Unzip it and drag **Bilhetes** into your **Applications** folder.
3. Open it. The app is signed and notarized by Apple, so it opens without a security warning.

Requires **macOS 14 (Sonoma) or later**. To sync between Macs, just keep iCloud on with the same Apple ID on each one.

## Highlights

- Bubbles or mini cards in a screen corner; drag the whole group anywhere, on any display.
- Notes-style formatting: title, bold, italic, underline, bullet lists, checklists, colors, fonts and sizes.
- Note groups (Home, Work…), ⌘F search, and notes show up in Spotlight.
- Shortcuts that work from any app: **⌃⌥N** creates a note, **⌃⌥B** shows or hides Bilhetes.
- Stays out of the way: unpinned, it folds into one floating bubble when the pointer leaves and opens again as soon as the pointer touches it. Pinned, it stays open on top of every window, on every Space and over full-screen apps.
- Trash with restore and ⌘Z.
- Tells you when a new version is out.
- Notes pour out of their bubble and back in, like windows going into the Dock.
- macOS 26 Liquid Glass look.

## Quick start

| To… | Do this |
| --- | --- |
| Create a note | **+** after the last bubble, ⌘N, or ⌃⌥N from any app |
| Open / close a note | Click its bubble (or ⌘M to close) |
| Reorder notes | Hold a bubble for half a second, then drag it |
| Move everything | Drag any bubble, the bar or the top of a card |
| Search | ⌘F or the magnifier in the bar |
| Change corner, size or style | **Bilhetes › Ajustes…** (⌘,) or right-click a bubble |
| Delete | Trash button on the card or ⇧⌘⌫ (undo with ⌘Z) |

The full user guide is in the [Portuguese README](README.pt-BR.md#como-usar).

## Privacy

Bilhetes collects nothing. Your notes live on your Mac (`~/Library/Application Support/Bilhetes`) and in **your own** private iCloud database; nobody else can read them, not even the author. No analytics, no ads, no servers of its own.

Once a day Bilhetes asks GitHub whether a new version is out; the request carries only the app's version. Turn it off in Ajustes (⌘,); **Bilhetes › Procurar Atualizações…** still works.

## Building from source

Requires **Xcode 26 or later**.

Sync uses the iCloud container `iCloud.com.samuelrodrigues.Bilhetes`, which belongs to the author's developer team. To build your own copy, pick your team under **Signing & Capabilities** in Xcode and replace the bundle ID and container (in `Config/Bilhetes.entitlements` and `CloudProbe.containerIdentifier`) with your own, or run without sync: passing `-debugStoreDirectory` turns it off.

```bash
xcodebuild -project Bilhetes.xcodeproj -scheme Bilhetes -configuration Debug -destination 'platform=macOS' -derivedDataPath build build
```

```bash
open build/Build/Products/Debug/Bilhetes.app --args -debugStoreDirectory /tmp/bilhetes-test
```

```bash
xcodebuild -project Bilhetes.xcodeproj -scheme Bilhetes -destination 'platform=macOS' -derivedDataPath build test
```

In Debug builds, `-debugStoreDirectory` keeps notes in a separate folder so your real ones are never touched. Code and comments are in English; project docs ([docs/PLANO.md](docs/PLANO.md), [CLAUDE.md](CLAUDE.md)) are in Portuguese.

## Uninstall

Quit the app and delete `/Applications/Bilhetes.app`. To remove your notes too, delete `~/Library/Application Support/Bilhetes`. If you turned on "Abrir ao Iniciar Sessão" (open at login), turn it off first, or remove it in System Settings › General › Login Items.

## License

[MIT](LICENSE). The "Bilhetes" name and icon are not covered by the license.
