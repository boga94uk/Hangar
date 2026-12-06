# Hangar

A local room for two, then Biplanes, an original aerial duel. Windows and Android run the same Godot 4 game. Wi-Fi on the local network is the connection that works in this build. Bluetooth and Bluetooth + Wi-Fi Direct are listed in the room and stay inactive until each one has been tried on a phone.

## Files

- `build\Hangar.exe` — Windows
- `build\Hangar.apk` — Android, package `com.fieldhangar.hangar`, version 1.0
- `build\biplanes-phone.mp4` — phone-size look at the duel

## Launch

Windows: run `build\Hangar.exe`. It opens full screen.

Android: copy `build\Hangar.apk` onto the phone and install it. The package is debug-signed, so the phone may ask you to allow that source. Put the phone and the computer on the same Wi-Fi, or start a hotspot on one of them and join it from the other.

Either side can host.

## A match

1. Type a display name and pick a vehicle color. Vermilion is the default. The choice is remembered.
2. Choose **Versus bot** to fly that color against a rival in another color. No second device is required.
3. To meet someone, choose **Wi-Fi network**, then **Create room** or **Join nearby room**. Rooms on the local network show up in the list. If the list stays empty, type the host address. The game port is **49001**.
4. When both pilots are in the room, the host selects **Biplanes**. Both press **Ready**. The host presses **Start**.
5. Both planes start on the ground. Add power, roll, then pull the nose up to take off. The takeoff roll is safe. After the plane has climbed clear, touching the ground or the hangar destroys it at once and scores for the other pilot. Climbing still bleeds speed. Diving still builds it. **W** and **S** change engine power, and so does the up and down of the touch stick. Bullets fly straight to the edge of the screen and stop there. One hit smokes, the second catches fire, the third is the bang. First to three bangs wins.
6. After the result, **Fly again** starts the next round immediately. Names and the connection stay. Scores start over. **Leave** drops out.
7. If the other pilot leaves, the notice says they left. If the link drops, it says they lost the connection. The host can go **Back to the room**. If the host leaves, the room closes and the guest goes **Back to hangar**.

## Controls

Keyboard: **A** or **Left** turns one way, **D** or **Right** turns the other way, **W** or **Up** adds power, **S** or **Down** cuts power, **Space** or **F** fires.

On a touchscreen, tap anywhere to fire. Drag to put a stick under that finger. The first direction locks the stick: left and right only turn, up and down only set power. Let go to switch. A second finger can tap to fire while the stick is held. A plane on the ground cannot fire or be hit. Below flying speed it sinks.

## Tests on this computer

Two headless desktop copies, Ada hosting and Ben joining. Ben found the room by local discovery and joined. The pilots were bots.

- Biplanes was selected, both pilots readied, and the host started.
- The first duel finished Ada 3, Ben 2.
- **Fly again** started the second round at 0–0 without returning to the room first.
- Ground crashes scored.
- Ben left during that round. Ada was told “Ben left the duel.” and went back to the same room with one pilot.

`build\Hangar.exe` was started after that export, stayed open, and was then closed.

`build\Hangar.apk` was exported and debug-signed. Signature check passed (APK Signature Scheme v2 and v3). The package is `com.fieldhangar.hangar`, min SDK 24, and it contains `arm64-v8a` and `x86_64`. The manifest includes `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`, and `CHANGE_WIFI_MULTICAST_STATE`. The APK has not been installed.

`build\biplanes-phone.mp4` is about 9 seconds at 800×360 of the real duel scene, with two local pilots and the touch buttons in view. It is a local preview of how the fight reads at phone size.

`adb devices` listed no phone. Still to do on hardware: install the APK, play across a phone hotspot, host from Windows and from Android, turn and fire together on the physical screen, and try Bluetooth and Bluetooth + Wi-Fi Direct.

The Nokia JAR that suggested the duel was unpacked and read. No Java ME emulator was available, so it was not played. This game uses its own code, artwork, and sound.

## Tuning

Round length and flight speed live in `scripts\games\biplanes\tuning.gd`. The shipped round is first to 3, with a short respawn.
