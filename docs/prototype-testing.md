# Prototype Testing

This document tells you how to test the prototype on a real iPhone and a Mac. The prototype has these functions:

- Move the Mac pointer with iPhone motion.
- Click.
- Go to the next or previous slide.

The simulator has no motion data. Thus, you must use a real iPhone for the motion tests.

## Prepare

1. In Xcode > Settings > Accounts, sign in with your Apple Account. A free Apple Account is sufficient. Xcode makes a Personal Team for it.
2. Copy `Local.xcconfig.example` to `Local.xcconfig`.
3. In `Local.xcconfig`, set `DEVELOPMENT_TEAM` to your Team ID. To find the ID of a Personal Team, run `defaults read com.apple.dt.Xcode IDEProvisioningTeams` and find `teamID`.
4. On the iPhone, turn on Settings > Privacy & Security > Developer Mode.
5. Run `just open`.

With a Personal Team, the iPhone app stops after 7 days. Run it from Xcode again to install it again.

## Run the Mac app

1. In Xcode, select the `MacRemote-macOS` scheme and the `My Mac` destination.
2. Run the app. The MacRemote icon appears in the menu bar.
3. Click the icon. The panel shows "Waiting for iPhone" and a 6-digit passcode.
4. Click **Grant…** and allow MacRemote in System Settings > Privacy & Security > Accessibility.

Note: macOS links Accessibility access to the code signature. If you build without signing (for example, with `just build-mac`), you must grant access again after each build.

If MacRemote is on in the Accessibility list but the panel still shows **Grant…**, the entry is for a different signature. Run `tccutil reset Accessibility me.shengtuo.macremote.mac`. Then click **Grant…** again.

## Run the iPhone app

1. Connect the iPhone to the Mac, or use wireless debugging.
2. In Xcode, select the `MacRemote-iOS` scheme and your iPhone.
3. Run the app.
4. If iOS shows "Untrusted Developer", go to Settings > General > VPN & Device Management. Trust your Apple Account. Then run the app again.
5. Allow Local Network access when iOS asks.
6. Select your Mac in **Nearby Macs**.
7. Type the passcode from the Mac panel. Tap **Connect**.

## Hold the iPhone

Hold the iPhone with the screen up and the top of the iPhone toward the Mac. Turn your wrist left or right to move the pointer horizontally. Tilt the top up or down to move the pointer vertically. The pointer moves only while you hold the pad.

## Checklist

Do each test. Write the result in the results table.

1. Hold the pad and keep the iPhone still. The pointer stays still.
2. Select a small target, for example a menu item or a window close button. Then tap **Click**.
3. Move the pointer quickly. The pointer follows with low latency.
4. Release the pad. The pointer stops immediately. No click stays pressed.
5. Open a slide deck in Keynote. Tap **Next** and **Previous**. Do this test again in PowerPoint and in a browser slide deck. Do it again with the slides on an external display.
6. Type a wrong passcode. The iPhone does not connect. The Mac panel continues to show "Waiting for iPhone".
7. Hold the pad and turn off Wi-Fi on the iPhone. All input stops. The Mac panel shows "Waiting for iPhone".
8. Connect the iPhone and the Mac to different Wi-Fi networks, or disconnect the Mac from Wi-Fi with Wi-Fi still on. The iPhone finds the Mac and connects (peer-to-peer).
9. In System Settings, remove Accessibility access from MacRemote. Tap **Click** and **Next**. Nothing happens on the Mac. The Mac app does not stop.
10. Change the sensitivity. The pointer speed changes.
11. Share the screen in Zoom, Teams, or Meet. Click the meeting window, so the slides app is not in front. Tap **Next**. Write down what happens. The prototype sends the key to the app in front, so the slides possibly do not change. The result tells us how the MVP must send slide keys.

## Known limitations

- The prototype makes the encryption key from the 6-digit passcode. A person on the same network can record one connection and then find the passcode. Use the prototype only on networks that you trust. The MVP replaces this with a key exchange and code comparison.
- After 5 failed connection attempts, the Mac makes a new passcode. Look at the Mac panel again before you try again.
- If the iPhone and the Mac do not receive data from each other for 3 seconds, the connection closes. Connect again from the iPhone.

## Results

| Date | iPhone | Mac | Test | Result | Notes |
|---|---|---|---|---|---|
| | | | 1 | | |
| | | | 2 | | |
| 2026-12-03 | iPhone 15 Pro | MacBook Air (M4), macOS 26.6.2 | 3 | Pass | The pointer feels OK. |
| | | | 4 | | |
| 2026-12-03 | iPhone 15 Pro | MacBook Air (M4), macOS 26.6.2 | 5 | Pass | Google Slides: pass. Keynote, PowerPoint, and an external display: not tested. While the MacRemote panel is open, the keys go to the panel. |
| | | | 6 | | |
| | | | 7 | | |
| | | | 8 | | |
| | | | 9 | | |
| 2026-12-03 | iPhone 15 Pro | MacBook Air (M4), macOS 26.6.2 | 10 | Pass | 50 % is too slow. 60 % is good. The default is now 60 %. |
| 2026-12-03 | iPhone 15 Pro | MacBook Air (M4), macOS 26.6.2 | 11 | Fail | After a click on the Zoom toolbar, **Next** and **Previous** go to Zoom. The slides do not change. The MVP must send slide keys to the slides app. |

### Other observations

2026-12-03, iPhone 15 Pro and MacBook Air (M4):

- The macOS "shake to locate" feature does not enlarge the pointer when the iPhone moves it fast. macOS applies it only to a real mouse or trackpad.
- After pairing, the Mac panel continues to show the passcode.
- The Accessibility row stays in the Mac panel after access is granted.
- Typing the passcode on the iPhone is not comfortable.
- The UI looks like a default iOS and macOS app. It has no identity of its own.

The MVP design covers these items: code comparison instead of a typed passcode, a Mac panel without a passcode, an Accessibility row only when access is missing, the **Recenter** button, and a new visual design.
