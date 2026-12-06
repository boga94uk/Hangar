# Hangar

A local room for up to four, then one of three games: Biplanes, Ships, or Submarines. Windows and Android run the same Godot 4 game. The room connects over Wi-Fi on a shared network, or over a hotspot you turn on in the device's own settings. The app does not switch that radio on.

## Files

- `build\Hangar.exe` — Windows
- `build\Hangar.apk` — Android, package `com.fieldhangar.hangar`, version 1.0
- `build\biplanes-phone.mp4` — device-size look at the duel

## Launch

Windows: run `build\Hangar.exe`. It opens full screen.

Android: copy `build\Hangar.apk` onto the device and install it. The package is debug-signed, so the device may ask you to allow that source. Put the device and the computer on the same Wi-Fi, or start a hotspot on one of them and join it from the other.

Either side can host.

## A match

1. Type a display name and pick a vehicle color and a vehicle style. Vermilion with two stripes is the default. The other styles are one stripe, a roundel, a chevron, and a star. A change is saved at once, including the name. Choose **Day** or **Night**.
2. Set the match: first to 3, 5, or 10, or best of 1, 3, or 5 minutes. Rounds are unlimited, or 50, 20, or 10. Obstacles are off, or 1, 3, or 5. Friendly fire is off unless you turn it on.
3. Choose **Versus bot** to fly that color and style against a rival. No second device is required.
4. To meet someone, choose **Wi-Fi network** or **Wi-Fi hotspot**, then **Create room** or **Join nearby room**. For a hotspot, turn it on in the device's settings and have the other devices join it before you open the room. Rooms on that link show up in the list. If the list stays empty, type the host address. The game port is **49001**.
5. The room has four seats and two teams. The host can set an empty seat to Open, Computer, or Closed, and can move a seat between Team A and Team B. Biplanes is selected already. The host can switch to Ships or Submarines. Every pilot presses **Ready**. The host presses **Start**. A team needs at least one vehicle, and the match needs two.
6. Kills add up for the team. A tied clock is a draw. **Play again** starts the next round immediately. **Leave** drops out.
7. If another pilot leaves, the notice says they left. If the link drops, it says they lost the connection. The host can go **Back to the room**. If the host leaves, the room closes.

Biplanes: both planes start on the ground. Add power, roll, then pull the nose up. The takeoff roll is safe. After the plane has climbed clear, the ground or the hangar is a crash. Climbing bleeds speed. Diving builds it. One hit smokes, the second catches fire, the third is the bang. A bird in the sky, or perched on the hangar, is destroyed if a plane flies into it. That is one hit, and the plane slows. Another bird flies in shortly after. When every plane still in the fight is out of rounds, they all respawn with a full magazine and the score stays.

Ships sail left and right, and a ship that leaves one edge of the screen comes back on the other. The gun faces the way the hull is sailing. The waves heel the hull, and the shell leaves along that tilt in a long arc. Ships fire about a third as often as planes. The island in the middle runs from the beach down to the bottom of the screen. A ship that hits it is destroyed. A shell that hits the rock stops, and a shell that clears the peak still passes over. There are no icebergs. Decorative rocks under the water do not stop a ship. A fish can jump clear of the water, and hitting one slows the ship. Two ships that touch are both destroyed. One hit smokes from one side, two from both, three adds fire and an oil spill and the ship is slower, four sets both sides on fire and the ship cannot sail, five is the bang. When every ship still afloat is out of rounds, they all respawn with a full magazine and the score stays.

Submarines drift with a lot of momentum. A boat that leaves one edge of the screen comes back on the other. They fire only forward, the shot travels slowly, and a boat can fire about once every five seconds. A torpedo that meets an iceberg stops. A shot that passes under the ice keeps going. The surface has a wave, one iceberg in the centre, and two icebergs at each end, so the boats cannot meet on the surface at the start. Deeper water is darker, with kelp on the sea floor and a soft light around the boat in the lower half. A fish slows the boat. A rock or the sea floor destroys it. Two boats that touch are both destroyed. A sinking boat releases bubbles. A bubble that touches another boat pushes it down. One hit sinks the boat. When every boat still afloat is out of rounds, they all respawn with a full magazine and the score stays.

## Controls

Biplanes keyboard: **A** or **Left** turns one way, **D** or **Right** turns the other way, **W** or **Up** adds power, **S** or **Down** cuts power, **Space** or **F** fires.

Ships and submarines use the same keys. Ships: **A** and **D** sail, **W** and **S** aim. Submarines: those keys drift, and fire sends a shot forward.

On a touchscreen, tap anywhere to fire. Drag to put a stick under that finger. The first direction locks the stick. Let go to switch. A second finger can tap to fire while the stick is held. A plane on the ground cannot fire or be hit. Below flying speed it sinks.

## Tests on this computer

Two headless desktop copies, Ada hosting and Ben joining. Ben found the room by local discovery and joined. The pilots were bots.

- Biplanes was selected, both pilots readied, and the host started.
- The first duel finished Ada 3, Ben 2.
- **Play again** started the second round at 0–0 without returning to the room first.
- Ground crashes scored.
- Ben left during that round. Ada was told “Ben left the duel.” and went back to the same room with one pilot.

`build\Hangar.exe` was started after that export, stayed open, and was then closed.

`build\Hangar.apk` was exported and debug-signed. Signature check passed (APK Signature Scheme v2 and v3). The package is `com.fieldhangar.hangar`, min SDK 24, and it contains `arm64-v8a` and `x86_64`. The manifest includes `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`, and `CHANGE_WIFI_MULTICAST_STATE`. The APK has not been installed.

`build\biplanes-phone.mp4` is about 9 seconds at 800×360 of the real duel scene, with two local pilots and the touch buttons in view. It is a local preview of how the fight reads at device size.

The menu, a biplane duel, Ships, and Submarines each loaded headless on this computer after the four-seat room was added. That run did not repeat the two-computer join above.

`adb devices` listed no device. Still to do on hardware: install the APK, play across a device hotspot, host from Windows and from Android, and try the touch stick on a physical screen.

The Nokia JAR that suggested the duel was unpacked and read. No Java ME emulator was available, so it was not played. This game uses its own code, artwork, and sound.

## Tuning

Flight speed lives in `scripts\games\biplanes\tuning.gd`. The match length, the round limit, friendly fire, and the obstacle count are chosen in the room. The default match is first to 3, with one obstacle.
