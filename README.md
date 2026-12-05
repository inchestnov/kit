# Install and run

## Requirements

- macOS 13 Ventura or later.
- Xcode Command Line Tools with Swift 5.9 or later. If the tools aren't installed, run `xcode-select --install`.

## Installation

```sh
git clone https://github.com/inchestnov/kit.git
cd kit
make install
```

This builds Kit, installs it in `/Applications/Kit.app`, and launches it. No third-party libraries are required. Kit appears in the menu bar, not in the Dock.

## Permissions

1. To enable automatic pasting, turn on **Kit** in **System Settings → Privacy & Security → Accessibility**. If Kit isn't listed, add `/Applications/Kit.app`. macOS also prompts for permission the first time you try to paste.
2. If macOS asks you to approve launch at login, enable **Kit** in **System Settings → General → Login Items** (called **Login Items & Extensions** on newer macOS versions). You can manage this setting from Kit's menu with **Launch at Login**.
3. Press **⌥ Space** or choose **Clipboard History** from Kit's menu. If the shortcut is already in use, free it in your keyboard settings or in the other app.

## Updating

From the repository directory, run:

```sh
git pull --ff-only
make install
```

Kit restarts and keeps your history. If automatic pasting stops working after an update, remove the old Kit entry from **Accessibility** and add the app again. To sign successive local builds with your own certificate, run `KIT_SIGN_IDENTITY="certificate name" make install`.

## Uninstalling

1. Turn off **Launch at Login** and choose **Quit Kit** from the menu. If macOS is still waiting for approval, remove Kit from **Login Items**.
2. Move `/Applications/Kit.app` to the Trash and remove Kit from the list of apps with **Accessibility** access.
3. To delete your saved history as well, open `~/Library/Application Support/Kit` in Finder and move that folder to the Trash.
