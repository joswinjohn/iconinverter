# IconInverter

A small AppKit app that gives other Mac apps custom icons, and puts them back when an update reverts them.

## Use

1. Click **Add App**, or drag an app into the list.
2. Drop an image on the custom icon box, or click **Choose Image…**. PNG, WebP, ICNS, SVG and PDF all work.
3. Click **Apply Icon**.

After an update, open IconInverter. Apps that lost their icon say "Reverted to original". Click **Reapply Reverted** to fix them all.
Quit and reopen the changed app if the Dock still shows the old icon.

- **Trim edges and add standard margins** removes shadows and padding, then sizes the artwork like other macOS icons.
- **Round the corners** is for plain square images.
- **Restore Original** removes the custom icon. **Remove from List** leaves the app's icon as it is.

If macOS blocks a change, allow IconInverter under System Settings > Privacy & Security > App Management.
Ad hoc signed builds may need that again after each rebuild. Set `SIGN_IDENTITY` when building to avoid it.

## Build

Needs only the Xcode Command Line Tools, on macOS 13 or later.

    ./build.sh                       # makes build/IconInverter.app
    swift run IconInverterChecks     # end-to-end checks on a throwaway app

## How it works

Icons are set with `NSWorkspace.setIcon`, the same mechanism as Finder's Get Info window. It adds a hidden `Icon\r` file
beside the app's `Contents` folder and changes nothing inside it. IconInverter stores a hash of the icon it applied, and
compares it to tell whether the icon is still there.

The list and copies of your images are in `~/Library/Application Support/IconInverter`.
