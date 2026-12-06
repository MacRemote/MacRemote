<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/readme/banner-dark.png" />
  <source media="(prefers-color-scheme: light)" srcset="assets/readme/banner-light.png" />
  <img alt="MacRemote: your iPhone as a presenter remote for your Mac" src="assets/readme/banner-light.png" />
</picture>

MacRemote makes your iPhone a presenter remote for your Mac. Change slides with your thumb, and
point with a laser that follows your hand. The connection is local: MacRemote uses no cloud service
and needs no extra hardware.

**[macremote.github.io](https://macremote.github.io/)**: see the features and try the live demo.

## Features

- **Presenter gestures.** Tap anywhere on the screen for the next slide. Swipe right to go on, and
  swipe left to go back. Each action plays a haptic, so you do not have to look at the phone. A
  palm or a second finger does nothing.
- **Laser and spotlight.** Hold your thumb down, and a laser follows the motion of the phone. Slide
  up for a spotlight that dims the rest of the screen. Slide into the top edge to lock it. Slide
  sideways to make the tool bigger or smaller.
- **Air Mouse.** Move the real cursor. Hold and move the phone to aim, tap to click, slide to
  scroll, and double-tap and hold to drag.
- **Safe pairing.** The Mac accepts pairing requests only while you choose **Pair New iPhone**.
  Both screens show the same 6-digit code. Nothing pairs until you click **Allow** on the Mac.
- **Any network.** When the venue Wi-Fi blocks devices from each other, MacRemote connects over
  peer-to-peer Wi-Fi. Pointer motion also has a second path over Bluetooth LE.
- **Private and local.** No account, no cloud and no tracking. The session is encrypted and is
  bound to the pair that you allowed.

> [!NOTE]
> In Zoom, Meet or Teams, share the entire screen. When you share only one window, the laser and
> the spotlight do not show.

## Requirements

- An iPhone with iOS 26 or later
- A Mac with macOS 26 or later
- Xcode 27 or later
- [Homebrew](https://brew.sh)

## Build from source

MacRemote is not on the App Store yet. Build it from source:

1. Install `just`:

   ```sh
   brew install just
   ```

2. Install the tools and generate the Xcode project:

   ```sh
   just bootstrap
   ```

3. Copy `Local.xcconfig.example` to `Local.xcconfig`. Then set `DEVELOPMENT_TEAM` to your Apple
   Developer Team ID. Git ignores `Local.xcconfig`.
4. Open the project in Xcode:

   ```sh
   just open
   ```

5. Run the `MacRemote-macOS` scheme on your Mac and the `MacRemote-iOS` scheme on your iPhone.
6. On the Mac, give MacRemote Accessibility access when it asks. MacRemote needs this access to send
   slide keys and to move the cursor.

Run `just` to see all commands. For example, `just test` runs the unit tests and `just lint` checks
the Swift format.

## Status

MacRemote is in development. The presenter gestures, the laser, the spotlight, Air Mouse and
pairing work. Draw (draw on the slide with your finger) is next.

## License

MIT. See [LICENSE](LICENSE).
