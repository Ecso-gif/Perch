# Set up Perch

This takes about 15 minutes the first time, and most of that is waiting. You don't need to know how to code.

**Want help?** Send an AI chat such as ChatGPT or Claude this message:

> Help me set up Perch on my Mac, one step at a time. I'm a beginner. The guide is here: https://github.com/Ecso-gif/Perch

If it says it can't open the link, copy this whole page into the chat.

## Before you start

Click the Apple logo in the top left corner of the screen, then **About This Mac**. Look at the line that says **macOS**.

- **14 or higher:** you're ready.
- **Lower than 14:** open **System Settings > General > Software Update** to see if your Mac can update. Some older Macs can't. The [compatibility list](COMPATIBILITY.md) shows which ones can.

You also need an internet connection and a few GB of free space for Apple's tools.

## Step 1: Open Terminal

Press **Command + Space**, type `Terminal` and press **Return**. A window with text opens. You paste commands here.

## Step 2: Get Apple's tools

Paste this and press **Return**:

```sh
xcode-select --install
```

- **A window opens:** click **Install**, accept Apple's terms and wait until it says the software was installed. This is the slow part.
- **It says the tools are already installed:** go to the next step.

## Step 3: Install Perch

Paste this and press **Return**:

```sh
git clone https://github.com/Ecso-gif/Perch.git ~/Perch && zsh ~/Perch/install.sh
```

Lots of text scrolls past. Lines that say `warning: search path` are normal. When you see **Done**, Perch is in your Applications folder and open.

It never asks for your password. If something asks for it during this step, stop, because that isn't Perch.

## Step 4: Find it

Perch has no window and no Dock icon. Look for a small temperature in the menu bar at the top of the screen, and click it.

To start Perch with your Mac, click **Customize** in Perch and turn on **Open at login**.

## If something goes wrong

| What you see | What to do |
| --- | --- |
| `destination path ... already exists` | You already downloaded Perch. Run `zsh ~/Perch/install.sh` |
| `No developer tools were found` or `invalid active developer path` | Do Step 2, wait for it to finish, then do Step 3 again |
| The tools are **too old** | Open **System Settings > General > Software Update** and install the Command Line Tools update. If there is none, get **Command Line Tools for Xcode 16** or later from [Apple's download page](https://developer.apple.com/download/all/) (a free Apple account is enough) |
| A message about the **Xcode license** | Open the Xcode app once and accept the terms, then do Step 3 again |
| `There is already a different app` | Another app is also called Perch. Move or rename it, then do Step 3 again |
| **Done**, but nothing in the menu bar | The menu bar may be full, and on Macs with a notch, items can end up behind it. Quit another menu bar app, then open Perch from Applications again |
| A temperature shows **–** | Perch doesn't know the sensors in your Mac model. The rest still works. Please [open an issue](https://github.com/Ecso-gif/Perch/issues) with your Mac model |
| Hide Menu Bar, Empty Trash or Clean Keyboard does nothing | Open **System Settings > Privacy & Security**. For the first two, check **Automation**. For Clean Keyboard, check **Accessibility**. If Perch is already on there, turn it off and on again |

Still stuck? Copy the last 20 lines from Terminal into your AI chat, or [open an issue](https://github.com/Ecso-gif/Perch/issues). Check the text for anything private first.

## Update Perch

```sh
git -C ~/Perch pull && zsh ~/Perch/install.sh
```

Your settings stay. macOS may ask for permissions again, because each build has a new signature.

## Remove Perch

1. In Perch, turn off any switches you don't want to keep, and turn off **Open at login**.
2. Click **Quit** in Perch.
3. Move **Perch** from your Applications folder to the Trash. Do the same with the **Perch** folder in your home folder.
4. To clear its saved preferences too, run `defaults delete app.perch.menubar`
