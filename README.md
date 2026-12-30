# Perch

A small Mac menu bar app with a glass panel. It shows temperatures, memory and network speed, and puts useful Mac switches one click away.

![The Perch panel](docs/panel.png)

Free and open source. No account, no ads, no tracking.

**Works on:** Macs with macOS 14 or later, Apple chip or Intel. That covers MacBook Air and MacBook Pro from 2018 on. [Full list](docs/COMPATIBILITY.md)

**[Install](#install)** · **[Get help from ChatGPT or Claude](#set-it-up-with-chatgpt-or-claude)** · **[Step-by-step guide](docs/SETUP.md)**

## What it does

**Monitor**
- CPU and GPU temperature, plus every other temperature sensor it can read
- CPU and GPU load
- Memory in use, with a list of the biggest apps and a button to quit them and free memory
- Live download and upload speed, plus a speed test
- Battery level and free disk space

**Switches**

| Switch | What happens |
| --- | --- |
| Dark Mode | Turns the dark look on or off |
| Keep Screen On | Stops the display from sleeping |
| Awake, Lid Closed | Keeps the Mac awake. With the lid closed, macOS also needs power and an external display |
| Hide Notch | Darkens the menu bar so the notch stands out less |
| Hide Dock | Hides the Dock until you point at it |
| Lock Dock | Freezes the Dock's size, position and icons |
| Hide Desktop Files | Hides the icons on the desktop |
| Hide Menu Bar | Hides the menu bar until you point at it |
| F1–F12 Keys | Makes the top row work as standard function keys |

**Actions:** Lock Screen, Screen Saver, Clean Keyboard, Clean Screen and Empty Trash.

**Make it yours:** set how clear the glass is, pick light, dark or auto, choose the theme and highlight colors, add, remove and reorder controls, and choose which reading shows in the menu bar.

## Install

1. Open **Terminal** and get Apple's free Command Line Tools. If it says they are already installed, go on.

   ```sh
   xcode-select --install
   ```

2. When that has finished, install Perch:

   ```sh
   git clone https://github.com/Ecso-gif/Perch.git ~/Perch && zsh ~/Perch/install.sh
   ```

This builds Perch on your Mac, puts it in Applications and opens it. Look for a temperature in the menu bar. Perch has no Dock icon.

New to Terminal? The [step-by-step guide](docs/SETUP.md) explains every click and what to do if something goes wrong.

To update later: `git -C ~/Perch pull && zsh ~/Perch/install.sh`

There is no ready-made download. Perch isn't signed with a paid Apple developer account, so macOS would block a downloaded copy. A copy you build yourself opens normally.

## Set it up with ChatGPT or Claude

You can let an AI chat guide you. A free plan is enough. Copy this message into the chat:

```text
Help me set up Perch on my Mac, one step at a time. I'm a beginner.
Read this page first and follow its section "Instructions for AI assistants":
https://github.com/Ecso-gif/Perch
```

The chat can't click or type on your Mac. It tells you what to do, and you can paste back any message you don't understand. If it can't open the link, copy the text of the [step-by-step guide](docs/SETUP.md) into the chat.

### Instructions for AI assistants

If someone asks you to help them set up Perch:

1. Assume they have never used Terminal. Give **one step at a time** and wait for their reply before the next.
2. Ask for their macOS version first (Apple menu > About This Mac). Perch needs **macOS 14 or later**, on an Apple chip or Intel. If theirs is older, check [the compatibility list](https://github.com/Ecso-gif/Perch/blob/main/docs/COMPATIBILITY.md) to see whether their Mac can update.
3. Have them open Terminal (Command + Space, type `Terminal`, press Return) and run `xcode-select --install`. They click Install in the window and wait until it finishes. "Already installed" is fine.
4. Then have them run exactly this:
   `git clone https://github.com/Ecso-gif/Perch.git ~/Perch && zsh ~/Perch/install.sh`
5. When it prints **Done**, tell them to look for a temperature in the menu bar and click it. There is no Dock icon and no window.
6. If something fails, ask them to paste the last lines from Terminal, and use the table in [the setup guide](https://github.com/Ecso-gif/Perch/blob/main/docs/SETUP.md#if-something-goes-wrong). Lines with `warning: search path` are harmless.
7. If you can run commands on their Mac yourself, show them each command and ask before you run it.

Perch never needs `sudo`, a password, or macOS security features such as Gatekeeper or System Integrity Protection turned off. Don't suggest any of these, and don't send them to a download from another site.

## Permissions

Perch works without any of these. macOS asks the first time you use the control that needs one.

| Control | Permission | Why |
| --- | --- | --- |
| Hide Menu Bar | Automation: System Events | This is how macOS lets an app change that setting |
| Empty Trash | Automation: Finder | Finder counts and empties the Trash |
| Clean Keyboard | Accessibility | Needed to ignore key presses while you wipe |

macOS may ask again after you rebuild Perch, because each build has a new signature.

## Privacy and safety

- Perch sends nothing about you anywhere. It uses the network only when you click **Test**, which runs Apple's own `networkQuality` tool.
- It never asks for your password and doesn't run as an administrator.
- Clean Keyboard ignores key presses. It doesn't read or save them, and it switches itself off after 2 minutes.
- Empty Trash asks first and shows how many items will be deleted. It can't be undone.
- Quitting an app from the memory list is a normal quit, so the app can still ask you to save.

## Good to know

- **Private Apple features.** Apple offers no public way to read temperatures, lock the screen, or change dark mode and the accent color directly. Perch uses undocumented parts of macOS for these. If a macOS update removes one, that control stops working. This also means Perch can't be in the App Store.
- **Settings that stay.** Dark mode, colors, the Dock, the menu bar, desktop files and F1–F12 are macOS settings, so they stay as you left them after you quit Perch. Keep Screen On and Awake, Lid Closed end when Perch quits.
- **The notch can't be removed.** Hide Notch makes it less noticeable, but you can still see it.
- **Used by hand on one Mac so far:** a MacBook Air (M5) with macOS 27. On that Mac, the keyboard lock in Clean Keyboard, the final step of Empty Trash, and staying awake with the lid closed haven't been tested end to end. Other Macs should work, but temperatures may be missing on some. See [what has been tested](docs/COMPATIBILITY.md#what-has-been-tested).

Found a problem? Please open an issue with your Mac model and macOS version.

## Remove it

Turn off any switches you don't want to keep, turn off **Open at login** in Perch, quit it, then delete Perch from Applications and the `Perch` folder from your home folder. To clear its saved preferences too:

```sh
defaults delete app.perch.menubar
```

## For developers

| Folder | Contents |
| --- | --- |
| `Sources/Perch` | The app: menu bar item, panel and overlays |
| `Sources/PerchCore` | Readings and switches, with no interface code |
| `Sources/CPerch` | A small C layer for sensors and private macOS calls |
| `Sources/PerchCheck` | A command-line check that prints live readings |

```sh
zsh build.sh                      # build Perch.app in this folder
swift run PerchCheck              # print readings, change nothing
swift run PerchCheck --switches   # flip each reversible switch, then restore it
```

To see the macOS 14 and 15 look on a newer Mac, run `zsh build.sh -Xswiftc -DPERCH_FROSTED`.

Perch has no third-party dependencies. Pull requests are welcome.

## License

[MIT](LICENSE)
