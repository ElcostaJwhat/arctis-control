<p align="center"><img src="Resources/icon-1024.png" width="128" alt="Arctis Control icon"></p>

<h1 align="center">Arctis Control</h1>

<p align="center">
  A free, open source macOS menu bar app for the <b>SteelSeries Arctis Nova Pro Wireless</b>.<br>
  A modified version of <a href="https://github.com/alessandroros/NovaEQ">NovaEQ</a> by alessandroros.
</p>

<p align="center">
  <img src="docs/images/overview.png" width="360" alt="Batteries, volume, noise control and equalizer">
  <img src="docs/images/settings.png" width="360" alt="Settings">
</p>

## What this version adds to NovaEQ

- **Keyboard volume keys**: the Mac's volume keys change the volume of the base, by 1 to 10 levels per press.
- **Volume slider and mute** in the panel.
- **Discord calls**: the sidetone goes to High when a call starts and turns off when it ends.
- **Battery notification** at 25%, so you can swap the battery before it is empty.
- **Automatic crackling repair**: on some units the sound starts crackling after many volume or equalizer changes. The app reopens the USB audio stream once you stop adjusting, which cuts the sound for about half a second. This works around the problem; it does not fix the base itself.
- **A new interface**, closer to Control Center and System Settings.

Everything else comes from NovaEQ: 10-band equalizer and profiles, ANC and transparency, ChatMix, sidetone, microphone, wireless, Bluetooth and base display settings, in English, French, Italian, German and Spanish.

## Requirements

- macOS 14 Sonoma or later (14.2 for ChatMix)
- Arctis Nova Pro Wireless (`1038:12E0`), or Wireless X (`1038:12E5`, `1038:225D`)

The features added here have only been used with one `1038:12E0`. The wired Nova Pro is experimental, as in NovaEQ.

## Install

1. Download `Arctis-Control-x.y.z.zip` from the [latest release](https://github.com/ElcostaJwhat/arctis-control/releases/latest) and unzip it.
2. Move `Arctis Control.app` to `Applications`. Quit NovaEQ first if you use it: both apps control the same base and share the same profiles file.
3. Open it. The app is **not notarized by Apple**, so macOS blocks it the first time: go to **System Settings → Privacy & Security** and click **Open Anyway**.

macOS then asks for these permissions:

- **Accessibility**, for the volume keys. The app only receives media keys, never what you type.
- **Notifications**, for the battery.
- **Audio capture**, only if you turn on ChatMix. Nothing is recorded.

### Build from source

Requires Xcode 16 or later.

```bash
git clone https://github.com/ElcostaJwhat/arctis-control.git
cd arctis-control
./build-app.sh
```

The app is in `build/Arctis Control.app`. Without a signing certificate, macOS forgets the Accessibility permission after each build. To keep it, create a code signing certificate in Keychain Access and pass its name: `NOVAEQ_SIGN_IDENTITY="My certificate" ./build-app.sh`.

## Good to know

- The app must be running for the volume keys, the Discord sidetone, the battery notification and the crackling repair. The equalizer stays in the base.
- A Discord call is detected when Discord uses the microphone, so its microphone test counts as a call.
- Automatic repair waits for the end of calls, and is off while ChatMix is on.
- Profiles are stored in `~/Library/Application Support/NovaEQ/profiles.json`.
- The app makes no network requests.

## Development

```bash
swift test                        # logic tests, no headset needed
./scripts/check-translations.sh   # every text exists in the 5 languages
```

`build/novaeq-cli status` reads the settings of the base. The USB protocol is described in [NovaEQ's README](https://github.com/alessandroros/NovaEQ#how-it-works); this version adds command `25 n`, the volume as an attenuation (0 = loudest, 56 = silent).

## Credits and license

Based on [NovaEQ](https://github.com/alessandroros/NovaEQ) 1.3.1, modified in December 2026. The protocol comes from [HeadsetControl](https://github.com/Sapd/HeadsetControl) and [Linux-Arctis-Manager](https://github.com/elegos/Linux-Arctis-Manager).

[GPL-3.0](LICENSE), like NovaEQ.

Not affiliated with or endorsed by SteelSeries. "SteelSeries" and "Arctis" are trademarks of their respective owner. The app uses reverse-engineered commands: use it at your own risk.
