# IconInverter

A small macOS app that gives other apps custom icons, and puts them back when an update reverts them.

![IconInverter with four apps, all showing custom icons](docs/applied.png)

## Use

1. Click **Add App**, or drag an app into the list.
2. Drop in an image: PNG, WebP, ICNS, SVG or PDF.
3. Click **Apply Icon**. If the Dock still shows the old icon, quit and reopen the app.

When an update brings back an original icon, open IconInverter and click **Reapply Reverted**.

![Two apps marked "Reverted to original" after an update](docs/reverted.png)

If macOS blocks a change, allow IconInverter under System Settings > Privacy & Security > App Management.

## Build

Needs macOS 13 or later and the Xcode Command Line Tools.

```sh
./build.sh                     # makes build/IconInverter.app
swift run IconInverterChecks   # end-to-end checks on a throwaway app
```

Builds are signed ad hoc, so macOS may ask for the App Management permission again after a rebuild.
Set `SIGN_IDENTITY` to a signing certificate to avoid that.

## How it works

Icons are set with `NSWorkspace.setIcon`, like Finder's Get Info window. This adds a hidden `Icon\r` file beside the app's
`Contents` folder and changes nothing inside it. A stored hash of each applied icon shows when one has been reverted.

Your list and copies of your images are in `~/Library/Application Support/IconInverter`.
