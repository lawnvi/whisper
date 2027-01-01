# Whisper User Guide

[中文](user-guide.md) · [Troubleshooting](troubleshooting_en.md) · [Back to README](../README_en.md)

- [Connect devices](#connect-devices)
- [Send text and files](#send-text-and-files)
- [Menu bar and tray icon](#menu-bar-and-tray-icon)
- [This device](#this-device)
- [Search, favorite, and delete](#search-favorite-and-delete)
- [Browse files](#browse-files)
- [Share links](#share-links)
- [Window flow](#window-flow)
- [Clipboard sync](#clipboard-sync)
- [Keyboard and mouse sharing](#keyboard-and-mouse-sharing)
- [Control a computer from Android](#control-a-computer-from-android)
- [System audio sharing](#system-audio-sharing)
- [Screenshots](#screenshots)
- [Android notifications](#android-notifications)
- [TV casting](#tv-casting)
- [Updates](#updates)
- [Diagnostics](#diagnostics)

## Connect devices

When two devices are on the same network with Whisper open, they usually appear in each other's device list. Select the other device and confirm the request on the receiving side; the first time, both sides check and confirm the same pairing code. Starting with this release, all devices must be updated together; older and newer versions cannot connect to each other, and connecting tells you which device needs to be updated. After you decline a pairing request, that device can't send another one for a minute.

If the other device is not listed, connect with a QR code or an address:

- **Phone**: select the plus button, then switch between the QR code, scanner, and IP/port tabs to show your code, scan the other device, or enter its address.
- **Computer**: select this device's name at the bottom left. The panel shows your QR code and address; "Enter an address…" takes the other device's IP and port.

The QR code carries both the LAN address and the device identity, so there is no extra password. The default service port is `10002` and can be changed under "Server Port" in Settings. The keyboard, mouse and sound also use the ports next to it; for firewalls that open ports one by one, see [Can't find or connect to a device](troubleshooting_en.md#cant-find-or-connect-to-a-device) in troubleshooting.

When a connection fails, Whisper says why, for example that the other device isn't running Whisper or a firewall is in the way; where trying again can help, select "Retry". Connecting from the device list and from a conversation works the same: both try each address the device was last seen at.

On Linux, discovery depends on Avahi. On networks that block mDNS / Bonjour, connecting by IP is more reliable.

When a firewall, a VPN or a hotspot stops other devices from connecting in to one device, connect from that device instead. Once connected, sound, keyboard and mouse, and window flow work too: when Whisper can't get in, that device connects out instead.

Once connected, the "Network" row on the device card shows the link's quality and latency; select it for jitter and loss. High latency, a lot of jitter or loss makes keyboard and mouse stutter and files slow; 5 GHz Wi-Fi, a spot nearer the router or a cable helps a lot. The row below it is the other device's address; select it to copy it. Rest the pointer on this device's name at the bottom left to see its address; the card also shows the other device's version.

When there are too many devices to tell apart, give one a name in "Custom name" on its device card, such as "Study desktop". The sidebar, chats, the tray and every device picker use that name. It is kept on this device only: the device itself and others still see its own name. Empty the field to go back to it.

In the device list, each device's round icon shows whether it is a laptop, desktop, phone or tablet, and the mark on its screen is its system. Computers tell others whether they are a laptop or a desktop, and their icons are drawn that way. When a connection error prompts to release the connection, choosing "Disconnect" only disconnects that failing device without affecting other connected devices.

### Wake a sleeping computer

This feature is experimental: it has not been verified end to end on a real computer on a cable yet. If a computer does not wake, please [report it](troubleshooting_en.md#report-a-problem).

Once a computer has connected, Whisper remembers its network cards. After it goes to sleep and drops off, select "Wake" on its device card. Starting keyboard and mouse sharing also wakes computers in the layout that are asleep, and they reconnect once awake.

The computer being woken needs:

- A cable. Computers on Wi-Fi generally don't hear the wake signal while asleep.
- To be asleep, not shut down or hibernated, and on the same subnet as the device waking it.
- Wake-on-LAN turned on:
  - **Windows**: in Device Manager, open the network adapter's properties and, under Power Management, tick "Allow this device to wake the computer" and "Only allow a magic packet to wake the computer". Some PCs also need Wake on LAN turned on in the BIOS.
  - **macOS**: in System Settings, turn on "Wake for network access" under Energy (Battery → Options on a laptop).
  - **Linux**: run `sudo ethtool -s <card> wol g`, or set the connection's `802-3-ethernet.wake-on-lan` to `magic` in NetworkManager so it lasts across restarts.

Windows wakes to its lock screen; with the system service from [Windows lock screen and UAC](#windows-lock-screen-and-uac), you can type the password from the other computer.

## Send text and files

Open the conversation with a connected device and type, or use `+` in the message box to pick files. Images open full screen, audio plays inline, and video and other files open in a system app. On desktop, received files can be revealed in the file manager or dragged out of a message. Several pictures and videos sent together are shown as one pile: select "Show" beside it to see each of them, and "Collapse" to gather them again.

To send without opening a conversation first:

- **Android**: choose Whisper from the system share sheet.
- **Desktop**: use the file context menu, or press `Cmd+Option+V` (macOS) or `Ctrl+Alt+V` (Windows / Linux) to send the current clipboard content.

While a file is on its way, its message shows the progress and the speed; one that is over in a moment is gone before there is a speed to show. An interrupted file transfer continues from the last confirmed position. While sound or keyboard and mouse are shared, a transfer makes way for them. With keyboard and mouse sharing on, it slows down as soon as their data starts to queue and speeds up while the network is free, and it does not start at full speed; with sound only, it leaves about a tenth of the bandwidth to sound after a few seconds at full speed to measure the network, and another transfer to the same device within a few minutes skips that.

On desktop you can also send a whole folder: drop it into the conversation, or choose "Folder" from `+` in the message box. A folder goes as one transfer, without being archived first, and arrives with the same structure. Links are not sent. If some files could not be transferred, the message shows how many; open it to see which.

## Menu bar and tray icon

On a computer, Whisper keeps running after you close its window by default, with an icon in the menu bar (macOS) or the tray (Windows, Linux). To change that, turn off "Hide to Tray When Closing" in settings.

On macOS and Windows:

- **Left-click** opens the main window.
- **Right-click** opens a card: send the clipboard to a connected device, take a screenshot, copy something from the recent clipboard, and see current transfers, sound, and keyboard and mouse sharing. "Exit" at the bottom left quits Whisper.

On Linux the icon opens a menu, which can also send the clipboard and files, take a screenshot, and quit.

## This device

A conversation with this device itself, which works with nobody else around. Text and files stay on this device; nothing is sent anywhere.

To open it, connect to this device's own address. It joins the device list once opened, and deleting it does not touch messages sent to anyone else.

## Search, favorite, and delete

Select the info button at the top right of a conversation, then "Search chat history"; on desktop the search at the top of the sidebar finds messages too. Search covers the text of the current conversation, and results let you select text, expand long messages, favorite, or copy everything. The "Favorites" filter at the top shows saved text.

Long-press a message on a phone or right-click it on desktop to delete it or enter multi-select. A confirmation appears first: received local files are deleted too by default, or select "Keep received files" to remove only the records. Files you sent are always kept.

On Android, long-press a file message and choose "Share" to send the file on through another app, such as a chat or mail app.

## Browse files

Switch to "Files" at the top of a conversation (on the device page on a phone) to browse the other device's files as you would in your own file manager. The other device must be connected.

Each time, the other device asks first, with "Don't allow" and "Allow"; allowing lets you view and copy out this once. To allow it for good, or to allow changes, turn on "Browse my shared folders" and "Change my shared folders" on the device card (the info button at the top right); turning them off takes that back.

- **Computer**: the other device sees the disks turned on in "Shared Folders", without the system's folders and the folders not shared. Deleted files go to the Trash.
- **Android**: the other device sees what a USB cable shows: internal storage, plus each SD card and USB drive that is in. Phones have no Trash, so deleting asks once more.

| To do this | Do this |
| --- | --- |
| Copy to this device | On desktop, drag files into Finder or File Explorer; they are written as they arrive. Or right-click and choose "Copy To…" |
| Copy to the other device | Drop files from this device into the window, or copy them and paste into a folder on the other device |
| Create, rename, or delete | Right-click an item or an empty area; long-press on a phone |
| Switch between list and icons | Use the switch in the toolbar, or press `Cmd+1` / `Cmd+2` (`Ctrl+1` / `Ctrl+2` on Windows / Linux) |

Copy progress shows at the top of the window. "Transfers" in the sidebar lists every copy, where you can resume, retry, or stop it; after a disconnect a copy waits for the device to come back and continues. Pasting the same files into the same place again within a few seconds counts as one copy.

### Which folders a computer shares

On the computer, open Settings, then "Sharing & Permissions › Shared Folders". It has two groups:

- **Disks and Partitions**: a switch for each disk. The system disk (C: on Windows, Macintosh HD on a Mac, the root partition on Linux) starts on and shares only your home folder on it: the rest of it holds the system and installed programs. Other disks, partitions and USB sticks start off; turning one on shares the ordinary folders on the whole disk. A partition mounted inside your home folder counts as a disk of its own and isn't shared while it's off.
- **Folders Not Shared**: select "Add a Folder Not to Share…" and pick a folder; it and everything in it are no longer shown. Select one to show it in Finder (File Explorer, the file manager) or to "Share Again". A folder already inside one not shared says it is already not shared; a folder holding some already in the list takes their place; picking a whole disk (or your home folder on the system disk) switches that disk off. A folder on a USB stick that is out says "Not found".

Whatever you set, these are never shared: the folders of the system and its programs (Windows, Program Files and ProgramData; the Mac's System, Applications and Library; /usr, /etc and the like on Linux), hidden items and recycle bins at the top of each disk, other users' folders, the hidden items starting with `.` in your home folder (such as `.ssh` and `.config`), Windows' `AppData`, and Whisper's own data. Symbolic links to them don't open either.

The settings are the same for every device allowed to browse. Changes apply from the other device's next action, without reconnecting; a disk you turn on shows up the next time it opens your files.

- A shared disk itself can't be renamed, moved or deleted. When the other device opens a folder that holds one not shared, it doesn't see that one and can't rename, move or delete the whole folder; copying the whole folder skips the unshared folders inside (and reports how many items were skipped), while everything else in it can be copied and changed as usual.
- In a Git repository, the other device can look at the hooks and config (`hooks` and `config` in `.git`) but not change them, and it can't create, delete or replace `.git` either.

### Mount another device's shared folders

On macOS, Windows, and Linux you can also mount the other device's shared folders in the system file manager and open them in any app without copying them first. A mount shows the same as browsing in "Files": a computer's "Shared Folders", or an Android phone's internal storage plus any SD card or USB drive in it.

- Select the info button at the top right, then turn on "Mount", and the folders are mounted whenever the device connects.
- Where the files appear:
  - **macOS**: under Locations in the Finder sidebar, one disk per device, named "device name (Whisper)".
  - **Windows**: under "Devices and drives" in This PC, named "device name (Whisper)", and in the File Explorer navigation pane with the Whisper icon.
  - **Linux**: in `Whisper/device name (Whisper)` in your home folder, with an item of its own in the GNOME Files sidebar and under Places in KDE's Dolphin. Install fuse3 first.
- Mounted files work like local ones: open, edit, create, rename, and delete them.
  - A save is written to a hidden copy next to the file and put in its place in one go, so a dropped connection never leaves a half-written file.
  - If the file changes on the other device while you write it, the original is left alone and what you wrote is saved next to it as "name (this device)".
  - Deleting a file that was already there sends it to the other device's Trash (Android has none, so it is deleted); files made in the mount are deleted right away.
  - If the other device turns off "Change my shared folders" on its device card, the mount only lets you open and copy files out.
  - On macOS, the `._` and `.DS_Store` files Finder writes stay on this Mac and never reach the other device.
  - On Windows, files you create or change in File Explorer are sent a few seconds after they are closed.
- Only the parts of a file that are opened are transferred, so speed depends on the network and the other device.
- Unless the other device chose "Always allow", it has to allow each mount.
- A mount goes away when the device disconnects, "Mount" stays on, and the files come back when it reconnects. Ejecting the mount in Finder or a Linux file manager turns the switch off.
- On Windows, files changed on the other device update within about 5 seconds, and new files appear the next time you open their folder.

## Share links

To give files on this device to a device without Whisper, create a link. Devices on the same local network can open it in a browser and download, with no pairing. Available on Android, macOS, Windows, and Linux.

1. Open "Files" for any device and choose "This device" in the sidebar.
2. Right-click a file or folder, or several selected ones, and choose "Create Share Link…". On a phone, long-press an item, or select several and choose "Share Link" at the bottom.
3. Set a route and password if you like:
   - Leave the route empty for a random one; "Short Route" makes it 4 characters, easy to say out loud.
   - The password is optional.
4. The link and its QR code appear once it is created. Copy the link, or let the other person scan the code with a phone camera. On a computer with several networks, you can switch the address in the link.

When someone opens the link:

- A single file shows a download page. A folder or several files can be browsed level by level and downloaded one by one, or all at once as a zip.
- Large downloads can resume after an interruption, and video and audio play right in the browser.
- With a password set, the password comes first.

All links are listed under "Share Links" in the sidebar (on the "Files" home screen on a phone):

- Each link shows its status, visits, downloads, and last visit, and can be copied, shown as a QR code, turned on or off, or deleted. Deleting a link leaves the files on this device alone.
- "File Server" at the top shows this device's address and port (`10003` by default, or another one when that is taken). The server only runs while at least one link is on (or while Web Transfer is in use); turning it off keeps the links, which just cannot be opened for now.
- Only devices on the local network are let in. Links use plain HTTP, so others on the same network may be able to see what is downloaded; the password only keeps people from opening the link casually.

## Web Transfer

When the other device has no Whisper (an iPhone, a borrowed computer), it can still exchange texts and files with this device in a browser. macOS, Windows, Linux, and Android can host it; the other side only needs a browser. This is new, and so far it has only been tried with a Mac hosting it and a desktop browser or Chrome on an Android phone on the other side.

1. On a computer, click this device's name at the bottom left; on a phone, open "Connect a device". Under the QR code, tap "No Whisper on the other device? Use Web Transfer".
2. The other person scans the QR code with the camera, or types the address below it into a browser (for example `http://192.168.1.5:10003/`). On a computer with several networks, the arrows next to the address switch it.
3. A 4-digit number appears on their page, and a request appears on this device's island. If both show the same number, choose "Allow". A request nobody answers expires after 60 seconds, and they can try again.
4. Once allowed, they appear in the device list, named after what their browser says it is (iPhone, Android, Windows…), and can be renamed. From then on it works like any other device: texts, files, screenshots and what is on the clipboard.

On their page:

- The "+" on the left picks files (on a phone, from the photo library too). On a computer, files can also be dragged in, or a screenshot pasted into the box. On an Android phone, "+" first asks for "Photos & Videos" or "Files". On Xiaomi phones, after "Files" the system still calls its option "Photos and videos"; open it and switch to "Browse" to pick any file.
- Pictures and videos sent to them show right away; other files have a download arrow. Chrome and Edge warn that the download is not secure (the page is plain http); choose "Keep" or it stops. On an iPhone, to save a picture to Photos, open it and touch and hold.
- The page is in Chinese or English, following the browser; the button at the top right (the globe at the top left in the conversation) switches.
- Links to the Whisper website and GitHub are at the bottom of the page.

Ending and coming back:

- Choosing "Disconnect" at the top of the conversation here or on the page, or the page being closed or offline for more than 10 minutes, ends the connection. Messages and received files stay, and the device's row shows it as offline.
- Reloading the page, or switching apps on a phone and coming back, reconnects within 10 minutes without asking again. After the connection has ended, the same browser has to be allowed again.
- Quitting Whisper on this device ends every web connection.
- New requests are only taken while the panel is open; connections already made carry on.

Limits:

- **Not encrypted.** The page and this device talk over plain HTTP, so others on the same network may be able to see what is sent. Don't send private files on a public network.
- Folders can't be sent either way; compress them into one file first.
- Files sent from the page are not checked as a whole; the network itself keeps them intact, and an interrupted upload continues from where it stopped.
- The page has no clipboard sync, notifications, or background connection, and has to stay open while files are sent.
- At most 4 web visitors at once.

## Window flow

Open a window or app from one device on another and use it there: carry on with a computer's app on a phone or tablet, use an Android phone's apps on a computer with a keyboard and mouse, or move a window from one computer to another's screen.

### Open the other device's windows

Switch to "Apps" at the top of a conversation (on the device page on a phone). It lists the other device's recent tasks, windows, and apps; select one to open it here.

- **Phones and tablets**: the window fills the screen and works with touch, or with a keyboard and mouse. When the on-screen keyboard comes up, the window on the other device gets shorter so nothing is hidden. You can rotate to landscape.
- **Computers**: each window opens as its own system window that you can resize or make full screen, and use with this computer's keyboard, mouse, and input methods.
- Open windows form a stack of cards you can switch between.
- The window's sound comes along.
- "Quality" has four levels, Smooth, Standard, High, and Best; higher looks sharper and uses more of the network.
- "Pause" stops only the picture, to save the network. Phones and tablets pause a window when you leave it, and close it after 10 minutes paused.
- Closing the window here puts it back where it was on the other device. "Close Window" really closes it there; an app with unsaved work may ask whether to save first.

### Send a window

In Flow, select "Send to <device>" and choose one of this computer's windows. The window moves to that device and leaves this screen; when it is closed there, it comes back. A phone or tablet shows "<device> sent you a window", where "View" opens it; a computer opens it straight away.

### The device being shown

A window opened elsewhere keeps running here in the background, off your screen: on macOS and Linux it moves to an invisible virtual display, and on Windows it moves off screen. It returns to where it was afterwards. A few Windows apps cannot run in the background and are shared in place.

"Share This Computer's Windows" under Settings → Permissions and sharing on desktop is on by default; turn it off and other devices no longer see this computer's windows. Nothing can be shown while the computer is locked, and windows running as administrator or that block screen capture cannot be shown.

| System | Requirement |
| --- | --- |
| macOS | 12.3 or later. Allow Whisper under "Screen & System Audio Recording" in System Settings › Privacy & Security, and under "Accessibility" so the other device can control windows. Settings → Permissions and sharing shows the status of each |
| Windows | Windows 10 (1903) or later |
| Linux | A GNOME 45 or later, or KDE Plasma 6, session on Wayland. On GNOME, install the "Window sharing helper" from Settings the first time, then log out and back in once; KDE Plasma needs nothing installed and asks for no permission. X11 can only view for now |
| Android | Android 10 or later; see below |

On Linux, showing windows from other devices needs FFmpeg 4 or later. Sharing this computer's windows also needs an H.264 encoder in FFmpeg (x264 or openh264; Fedora ships without one).

### Android apps

Apps on an Android phone can flow to a computer. Whisper on the phone must be paired with the computer and connected.

The phone first has to turn on the Window Flow Service. After that, devices you paired can flow this phone with no computer and no adb.

Android 12 and later can start it on the phone itself, while connected to Wi-Fi:

1. In Whisper on the phone, open Settings → Window Flow Service.
2. Tap Turn on Wireless debugging, turn on Wireless debugging in the system's Developer options, then tap Pair device with pairing code. If Developer options aren't on yet, the page asks for that first.
3. Stay on the page showing the code: leaving it cancels the code. Pull down the notifications and, on Enter the pairing code, tap Enter (expand it first if there is no button), then type the 6 digits. You can also use split screen and type it on Whisper's page.

You only pair once. The service stops when the phone restarts; tap Start on the same page. With Start when Whisper opens on, Whisper turns on Wireless debugging when it opens or when a device comes to look, starts the service and turns Wireless debugging off again. This needs a system permission for Whisper, and the system may ask for permission on a new Wi-Fi network.

Android 10 and 11 can't start it by themselves and need a computer with adb installed (Android SDK Platform-Tools; Whisper looks in the Android SDK's default location and on PATH, and the installers do not include it). Turn on USB debugging in the phone's Developer options, connect it to that computer with a cable and allow debugging on the phone. The phone's apps then appear in that computer's flow page. Start it again after the phone restarts.

The service's state is in Whisper on the phone under Settings → Window Flow Service, where you can stop it at any time. Uninstalling Whisper ends the service and removes its files; remove the pairing from the system's Wireless debugging page yourself.

Flowed apps run on a virtual display on the phone, so you can keep using the phone for other things. Also:

- Opening a flowed app on the phone brings it back to the phone's screen; select it on the computer to bring it back there.
- The app's sound comes to the computer too (Android 13 or later).
- Apps that block screen capture, such as some banking apps, cannot be shown.
- For the short-drama app Hongguo, "More" at the top right of the window flow page has "Swipe past finished ads (Hongguo)". Ads play as usual; once the app says you can swipe up, Whisper swipes on to the next episode for you. It is off by default and checks every 5 seconds when on; you can choose 3 or 10 seconds. It also works while other windows cover the flowed one. It only touches the flowed window, never the phone's own screen. The option appears only when the phone has Hongguo installed. While it is on, apps on the phone can tell that an accessibility service is running, and some banking apps may warn or refuse to work. It may stop working when Hongguo changes its wording; then put what the app shows after an ad into "Swipe when it says" (separate several with commas, leave it empty for the default). It only swipes while the "广告" (ad) mark is on the screen and the text has no countdown in it, so a wrong entry does not swipe during an episode.
- On some phones the picture stops while the phone is locked.
- On Xiaomi phones, also turn on "USB debugging (Security settings)" in Developer options, then restart the phone.

## Clipboard sync

"Sync clipboard" is off by default; turn it on in Settings.

- Copied text goes to every connected, trusted device that has clipboard sync on, whichever conversation is open. When several devices copy one after another, the most recent copy wins.
- Synced content never enters the chat history.
- Image and file clipboards sync only during keyboard and mouse sharing on desktop. Screenshots, and files up to 32 MB in all, start moving as soon as they are copied, so they are usually there by the time the pointer is; larger files start moving when you paste. Up to 64 GB per file and 20 files at a time, and transfers that take a while show their progress at the top of the screen on macOS and Windows, where you can cancel, while the keyboard and mouse keep working; files pasted into a folder or the desktop go straight into that folder once they arrive; pasted anywhere else, they paste themselves, or, if another window is in front by then, you are asked to press paste again; pasting other files while earlier ones are still coming does not stop them, and both arrive.

Android syncs text only. Under the [Android 10 privacy restriction](https://developer.android.com/about/versions/10/privacy/changes#clipboard-data), Whisper cannot read what you copy in another app while it is in the background; it checks the clipboard and sends the change when you return to it.

## Keyboard and mouse sharing

On desktop, select the keyboard at the top of the sidebar, drag the other device's screen next to this one, and turn on the switch at the top right. After that, moving the pointer past that screen edge takes it to the other device, and the keyboard follows the pointer. Select the keyboard again to leave the page; sharing goes on.

Turn on clipboard sync first if you want to paste across devices.

Pointer movement goes over a separate encrypted UDP channel, so a packet lost now and then on Wi-Fi no longer makes the pointer stop and jump. Keys and clicks still all arrive, in order. When UDP is blocked by a firewall, the original connection is used and everything still works.

### Leaving and stopping

- Either the controlling or the controlled device can stop sharing.
- While the pointer is on another device you cannot click the local stop button. Press `Ctrl+Alt+Esc` on the controlling device (`Control+Option+Esc` on macOS) and keyboard and mouse return to it immediately. The keyboard and mouse page shows the shortcut at the bottom when no screen is selected.
- When the other device disconnects, the pointer returns to the controlling device on its own.
- If the controlling computer suddenly sleeps or drops off the network, the controlled one stops by itself after about 3 seconds and lets go of the keys and mouse buttons held from the other side, so Ctrl or Command does not stay stuck. This needs UDP between the two; without it the connection timeout decides (within half a minute).
- A device has one role at a time: a device that is being controlled cannot start sharing. Stop the current session before switching.

### Locking to this device

To play a game or present full screen without the pointer being pushed onto another device, and without turning sharing off: click "Lock to this device" at the top right of the keyboard and mouse page, or press `Ctrl+Alt+L` (`Control+Option+L` on macOS). While locked, the pointer no longer crosses any edge, and the other devices are not affected. Click "Unlock" or press the shortcut again and it works at once.

- You can change the shortcut in "Settings → System → Keyboard and mouse lock shortcut": click it, press the new combination, `Esc` gives up; after a change, "Restore default shortcut" puts it back. It needs `Ctrl`, `Alt` or `Command`, and cannot be the same as the screenshot shortcut or the quick-send shortcut. When the system will not give the combination (another program holds it, for example), you are told it could not be saved and the old shortcut stays.
- The shortcut only works while sharing is on. The lock lasts until this sharing session ends; turning sharing on again always starts unlocked.
- Locking and unlocking show a message in the Whisper window: "Keyboard and mouse locked to this device" or "Keyboard and mouse unlocked". While locked, the keyboard and mouse entry in the tray says "Locked to this device".
- While the pointer is on another device you cannot click the button; press the lock shortcut then, and the pointer comes back to this device, locked, and the keys held down on the other side are released. `Ctrl+Alt+Esc` does nothing while locked, because there is no pointer on the other side.
- A Linux Wayland session has no such shortcut, and Settings does not show the entry; use the button. When another program holds the shortcut, the interface does not show it either, and the button is the way.
- On Windows and macOS, with sharing on and the pointer pressed against a shared edge (for example scrolling a game's map), Whisper recognises the shortcut itself and locks too. On Linux the shortcut may do nothing then; lock before you start the game.

### Permissions and platform limits

- **macOS**: grant the Accessibility permission when prompted.
- **Linux**: any X11 session works. On Wayland, GNOME works without asking for permission and shows its remote control icon in the top bar while in use. GNOME before 46 (Ubuntu 22.04, for example) can only be controlled; to control other computers from one, choose "Ubuntu on Xorg" on the login screen. Typing text the current keyboard layout cannot produce, such as Chinese from a phone, needs the "Window sharing helper" from Settings (GNOME 45 or later). KDE Plasma asks for permission the first time it is controlled, and not again once you tick "remember"; it takes any text, Chinese included. Controlling other computers from it asks every time it starts (a current KDE limit). Other Wayland desktops have not been tested, so they may not work.
- **Windows**: if the pointer moves in small jumps, or file transfers swing between fast and slow, check Settings → System → Projecting to this PC. While it is on, the wireless adapter may have to keep a Wi-Fi Direct network alive as well, which adds periodic delay to the Wi-Fi connection; set it to "Always Off" when you do not use wireless projection.

### Windows lock screen and UAC

Once Windows is locked, ordinary programs cannot type on the lock screen. The Whisper installer also installs a system service (one administrator prompt the first time) that lets trusted devices type the password there.

- Settings → System behavior → "Keyboard and mouse on the lock screen and UAC" shows the service state; select the row to uninstall or repair it. Once uninstalled there, later upgrades do not bring it back.
- Updating from inside Whisper shows no setup wizard: the new version goes where Whisper already is and reopens when it is done. Updates need no administrator approval: the service updates itself once Whisper reopens, and only takes files with a valid signature and a newer version. Updating from 0.0.61 or earlier still takes one administrator prompt, because the service there cannot update itself yet. If the service was never installed, the update does not ask.
- By default the service only acts while the screen is locked, so UAC prompts that appear after unlocking cannot be answered. Turn on the switch at the end of the same row if you need that (off by default; turning it on or off needs administrator approval).
- While the switch is on, any program running as you on this PC can use Whisper to get past UAC's confirmation. Only enable it if you understand that risk. Uninstalling the service turns it off as well.
- The sign-in screen after a restart cannot be controlled, because Whisper is not running before you log in.

## Control a computer from Android

The phone and computer must already be connected and trust each other, and the computer must be logged in with Whisper running. On Android, open that computer's device page (top right of the conversation), select "Control computer", then the start button at the top.

| Action | How |
| --- | --- |
| Air mouse | Tap the central area to start, turn your wrist to move the pointer, and tap again to pause |
| Touchpad | Move with one finger and tap to left-click; tap with two fingers to right-click, slide two fingers to scroll |
| Click and drag | Use the left and right buttons at the bottom; hold the left button and move to drag |
| Scroll | The area between the buttons scrolls: hold it and turn your wrist in air-mouse mode, or slide on it in touchpad mode |
| Virtual keyboard | The switch at the top opens the keyboard, with number, symbol, and function pages; select modifiers and then a key to send a shortcut |
| Typing text | The text field on the keyboard page uses the phone's input method, which suits Chinese, emoji, and multi-line text |

- The settings button at the top adjusts pointer speed, scroll speed, and motion sensitivity, and calibrates the sensor.
- With several computers connected, tap the computer name at the top to switch; only one is controlled at a time.
- Leaving the page, backgrounding the app, locking the phone, or disconnecting stops control; start it again manually after reconnecting.
- Air-mouse mode needs a gyroscope and a gravity sensor; without them the touchpad is used.
- This feature does not show the computer's screen, and cannot wake the computer or sign in from the lock screen.

## System audio sharing

On desktop, select the speaker at the top of the sidebar, check one or more connected devices, then press play on the device picture. Multi-device playback supports basic synchronization, and with two or more checked you can assign left and right channels. Select the speaker again to leave the page; the sound keeps playing.

When another device plays its sound here, this page shows that device instead, with gain, pause, and disconnect. After pausing or disconnecting there, the source unchecks that device and says it stopped playing; resuming there checks it again, and so does checking it on the source. A check means sound is going there: once sharing stops nothing stays checked, the devices just played to say Stopped, and the play button plays to them again.

Sound starts as soon as one of the checked devices is ready; the others join when they are. If a device drops off because it slept or lost the network, the source plays to it again once it reconnects; a device paused or disconnected there is left alone. Plugging or unplugging headphones, connecting Bluetooth headphones or changing the default output while playing moves the sound to the new output; on Linux it also comes back after the sound server restarts.

Between computers, sound goes over UDP like the keyboard and mouse (0.0.60 or later on both). A short piece lost now and then is filled in instead of cutting out. Sound played on an Android phone still uses the original connection.

## Phone as a computer's microphone

An Android phone can be the microphone of a macOS or Linux computer: meeting and recording apps on the computer get a microphone called "Whisper Microphone". Windows is not supported yet.

Turn it on on the computer first: Settings → Sharing & Permissions → Whisper Microphone. On macOS, press Install and enter an administrator password once; all sound stops for a moment. Press Uninstall when you no longer want it. On Linux, turn on the switch. While Whisper runs, the sound settings list one more output, "Whisper Microphone Feed": don't choose it as your output.

Then open that computer on the phone and tap Microphone. Opening the page connects, with the microphone closed and the orb in the middle grey. Hold the screen to talk (anywhere above the buttons at the bottom) and let go to mute; tap to keep it open, and tap again to mute. The Microphone button at the bottom turns it on and off too, and Disconnect disconnects and goes back. While the microphone is open the orb is in colour, and swells and glows with what the phone hears, so you can see the sound getting through. The top of the page says whether an app on the computer is using it. If it says no app is using it yet, choose Whisper Microphone in your meeting app's microphone settings.

Leave the page while the microphone is open and it keeps working, even with the screen locked; the island and the notification can mute and disconnect it. Leave it while muted and it disconnects. The phone does one sound thing at a time: while it plays the computer's sound, it can't be its microphone.

To let apps on the computer open the phone's microphone themselves, for example your input method's voice typing, tap Auto at the bottom. Then when an app on the computer starts recording from Whisper Microphone, the phone's microphone opens by itself, and when the app stops it closes again, even with the phone in a pocket or locked. While the microphone is open, a microphone and a running timer show at the top of the phone (on the system's island, such as Xiaomi's, also on the lock screen; on phones without one, Whisper draws it once allowed to display over other apps), and they go when it closes. Leaving the page doesn't disconnect: the phone stays connected, waiting for apps on the computer, and you can still hold to talk. Auto is remembered for each computer: from then on, whenever Whisper on the phone is open and connected to that computer, it connects and waits by itself, without opening the page each time. Android lets Whisper open the microphone only while it is in front, so after the phone restarts, Whisper is updated or Whisper is closed, open Whisper once. After you press Disconnect it doesn't connect by itself again until the next time it connects to that computer. The app on the computer has to use Whisper Microphone as its microphone, or you can make it the system's default input. Staying connected uses a little more battery, and meanwhile the phone can't play the computer's sound and the computer can't share its sound. On Xiaomi and some other phones, set Whisper's battery use to "No restrictions" in the system's app settings; otherwise the system freezes Whisper a few seconds after you go to the home screen or lock the phone, and the computer can't wake it.

The computer uses one phone at a time as its microphone, by default whichever connects first; it can't take one while it shares its sound. With several phones connected to the computer, choose one on the computer in Settings → Sharing & Permissions → Which phone: the others don't connect, and their Microphone button is dimmed and says why when tapped. The setting appears once the computer has paired with two or more Android devices.

## Screenshots

Use the screenshot button in the message box on desktop, or the shortcut set in Settings. Click to select a window or drag to select a region; when you let go, the toolbar is right beside the selection, with box, circle, arrow, pen, text, and mosaic. Hold Shift for a square, a circle, or an arrow in one of eight directions. Double-click the selection or press Enter to copy it, or save it as a file; `Esc` or a right click cancels. The capture is not sent automatically: paste it into the Whisper message box to preview and send it, and select the thumbnail to mark it up further.

A selection across two screens cannot be marked up, only copied or cancelled. On Wayland the system does the selecting and the capture goes to the clipboard; paste it into the message box and select the thumbnail to mark it up.

On Linux, what is available depends on the screenshot service your desktop environment provides.

## Android notifications

After granting the notification access permission on Android, choose which apps to forward. This suits short messages such as verification codes. Notifications go to every connected device; to stop them on one device, turn on "Ignore Android Notifications" in that device's settings.

## TV casting

With "TV casting" turned on in desktop Settings, video apps on the same network can cast to this computer without Whisper pairing. The first cast from a sender asks for confirmation on this computer and declines automatically if unanswered. The feature is experimental and off by default; see the [TV casting notes (Chinese)](internals/cast-receiver.md).

## Updates

In Settings, select "Version" to check for updates; when there is a new version, select "Update" in the window that opens. Whisper downloads it, checks its signature and installs it, then closes and reopens. There is no installer to click through:

- Windows: the new version goes where Whisper already is.
- macOS: the new version replaces Whisper.app. If Whisper's folder can't be written to (for example when your account is not an administrator, or Whisper runs from the disk image), the disk image opens instead; drag Whisper into Applications.
- Linux: deb and rpm packages are installed by the system package manager, which asks for your password once. An AppImage is replaced in place and keeps its file name.
- Android: the system asks you to confirm the installation.

If it can't be installed, Whisper tells you where the package was saved so you can install it yourself.

## Diagnostics

When Whisper is not running properly (the database will not open, startup failed, or the connection service or device discovery did not start), the island keeps saying so until it is fixed or you dismiss it with ×. Select "View" on it, or open "Diagnostics" in Settings, to see each part's state and copy or report it.

Diagnostics contain no messages, files, or device names, only the system version, this device's network addresses, and a record of what ran. They leave this device only if you send them.
