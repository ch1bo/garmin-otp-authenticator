# garmin-otp-authenticator

[Garmin ConnectIQ Store Link](https://apps.garmin.com/en-US/apps/c601e351-9fa8-4303-aead-441251559064)

Most popular (by reviews) ConnectIQ Widget for One-Time Passwords as Second Factor Authentication (2FA) similar to Google Authenticator, Authy and the likes.

Keys can be entered directly and are stored encrypted using Garmin's application storage. This way, the secret keys will never leave your device and can provide a truly secure second factor!

Less secure, but more convenient: key data can be also added, exported and imported via widget settings.

Feedback via reviews appreciated and if you like this app, consider buying me a coffee: https://ko-fi.com/ch1bo

## Features

* Instant preview of all One-Time Passwords
* Standalone, offline and no companion Smartphone App required
* Encrypted storage of keys, can be backed up and restored
* Direct input of names and keys on device
* Import/export and add new entries via settings
* Edit provider name, key and type from action menu
* Supported types
  - Timed One-Time Passwords (TOTP) using SHA1 with 30 sec interval and 6 digit codes (not configurable)
  - Counter-based One-Time Passwords (HOTP) using SHA1 with 6 digit codes (not configurable)
  - Steam Guard compatible One-Time Passwords
* Supports 150+ Garmin devices (touch, button, round, square, etc.)
* Supports 50+ entries (bounded by device memory)

## Getting started

1. Add widget to your device and access it
2. Start via Configure, New provider
3. Pick a name for your first provider entry
4. Enter the secret key of your first provider key
  - This step highly depends on the service use like to authenticate
  - Usually you will be provided a QR Code
  - If available, use "manual entry" to get access to the actual key
  - Or you can use a QR Code Reader APP to decode the QR Code
  - The secret key looks like: "32QXEKZZXO2ZVJJDWU2KTTDUZ52Q4USN"
5. Pick the provider type, most likely its a time-based (TOTP) code

## Backup / Restore

Keys are stored encrypted using Garmin's application storage on the Device. In the past the application storage was not retained when updating a widget to a newer version, but this seems to be no issue anymore (since CIQ 3.0.0?). However, entered provider data along with secret keys are quite naturally wiped when removing or reinstalling the App.

To provide an easy way of data migration, e.g. when switching Garmin devices an export/import mechanism was added!

### Export keys

To export keys from the encrypted application storage, open the menu in the "OTP Authenticator" widget (touch or menu button). When selecting "Export", all provider entries are copied into application properties **until next start**. You can access the exported data in the Settings of the widget.

**IMPORTANT** Secrets are available unencrypted in settings after exporting until the next start. Make sure you backup the exported data in a secure way, e.g. in your password manager with encrypted storage. Also, there is a chance that this leaks the payload to the garmin servers!

### Import keys

Using the same approach as above, previously exported key data can be imported again via the Widget settings. On every widget start, all available data is loaded and cleared from the corresponding settings entry.

## Text input

* If available the native text picker is used as it allows for most convenient text entry, even via remote typing from smartphone.
  - While often more comfortable, the native picker is limited to enter 31 characters at once.
  - Whenever hitting the maximum input length on secret keys, an additional text input item is added to enter the key in chunks of 31 characters.
* To use the builtin text input, opt-in via app settings ("Use legacy text input")
* Controls of legacy text input
  - Use up/down or swipe to switch characters
  - Tap or the select button picks a character
  - Swipe back or back button deletes a character
  - Long press the screen or the select button first asks confirmation, and if long pressed again, continues

## Steam guard

This app does support the steam guard authentication code scheme. However,
access onto the secret key is usually not provided by the setup.

If you have a rooted Android phone, you can read the secret key out of the
installed and configured steam Android App.

The secret is located in a file at path
`/data/data/com.valvesoftware.android.steam.community/files/Steamguard*` and can
be read using `adb` or a local shell and `su` (thus the rooted phone
requirement).

## Future work / feature ideas

* Rotating code colors for counter-based OTP.
* Sort entries on demand
* Encrypt on export with AES
* Other device support - on demand
* Choosable interval and code length for Time-based
* Bigger font for Steam-Guard codes (requires custom font)
* Optional master password/PIN
* Other UI/UX improvements - feedback welcome!

## Development

The development environment is a [nix](https://nixos.org) dev shell, entered
with `nix develop` or automatically using [direnv](https://direnv.net). It
provides [just](https://just.systems) to run the most important commands, which
are listed when entering the dev shell or running `just`, and the Connect IQ
SDK tools (`monkeyc`, `monkeydo`, `simulator`, ...). The SDK version is set in
[nix/connectiq.nix](nix/connectiq.nix).

Device files are not part of the dev shell, as downloading them requires a
Garmin account. They are kept in `.Garmin/` of the project directory, along
with simulator settings, and are managed with `connect-iq-sdk-manager`. To
accept Garmin's license agreement, log in and download the devices in
`manifest.xml`, run:

```
just setup
```

Logging in uses a browser, or `GARMIN_USERNAME` and `GARMIN_PASSWORD` if set.
After changes to `manifest.xml`, `just devices` downloads new devices.

Then, `just start` runs the app on the simulator (started in the background if
not running already, logging to `build/`) and `just test` runs the unit tests.
Both use a default
device, which can be changed per command, e.g. `just test venu3`, or with
`DEVICE=<device name in manifest>`.

To run without a display, e.g. on CI, `ciq-headless` runs a command with a
virtual X display, e.g. `ciq-headless just test`. Use `xdotool` and `import
-window root screenshot.png` to interact with the simulator there.

The SDK is made for Ubuntu, so its native executables are patched to use
libraries from nixpkgs when building it, see
[nix/connectiq.nix](nix/connectiq.nix). As the tools expect to write into the
SDK, they run from a view of it in `.Garmin/ConnectIQ/Sdks/`, see
[nix/ciq.sh](nix/ciq.sh).

### Testing

The codebase contains tests about the logic which can be run with `just test`,
while the interface needs to be tested manually with the simulator using `just
start`.

Testing with all supported devices on every change is obviously infeasible, but
the following list of devices should be considered as they are in a way special
or representative:

- `fenix847mm`: flagship model, ciq 5.0, amoled, touch, buttons, round
- `fenix7xpro`: ciq 5.0, bigger, mip screen, solar bezel
- `fenix6spro`: ciq 3.4, smaller, mip, buttons only, fenix 6 most popular (> 40%)
- `vivoactive4`: ciq 3.3, touch, less buttons, popular (> 13%)
- `vivoactive3`: ciq 3.1, no glance, different navigation
- `venu3`: touch, less buttons, different action view
- `venusq2m`: rectangular shape
- `instinct2`: semi-octagon shape with subscreen, black-white screen

To run the unit tests on all of these, use `just test-all`, and `just start-all`
to test them manually in sequence. To advance from one device to the next in
the manual test, the widget must stop gracefully, e.g. using the back button.
As the simulator sometimes hangs while loading an app, `just test` retries
with a new simulator (`ciq stop` stops it) when tests do not finish.

On GitHub, unit tests run on these devices and the app is built for all
devices on pushes to master and pull requests. Downloading the SDK and devices
requires the `GARMIN_USERNAME` and `GARMIN_PASSWORD` secrets, unless they are
cached already.

[Full list](https://developer.garmin.com/connect-iq/compatible-devices/) of
devices and their capabilities

### Todo

- [x] Replace docker with a nix dev shell running a patched SDK, managed with
  `connect-iq-sdk-manager`
- [x] Start the simulator in the background (`connectiq`) or without a display
  (`ciq-headless`)
- [x] Let `make test` fail on failing tests
- [x] GitHub CI running unit tests on representative devices and building for
  all devices
- [x] Convert the `Makefile` and `test-all.sh` to a justfile, with a dev shell
  hook presenting the most important commands

## License

The source code for garmin-otp-authenticator is released under the [Mozilla Public License Version 2.0](http://www.mozilla.org/MPL/).

<a href="https://www.flaticon.com/free-icons/lock" title="lock icons">Lock icons created by Roundicons - Flaticon</a>

<a href="https://www.flaticon.com/free-icons/time" title="time icons">Time icons created by Freepik - Flaticon</a>

<a href="https://www.flaticon.com/free-icons/counter" title="counter icons">Counter icons created by Freepik - Flaticon</a>

<a href="https://www.flaticon.com/free-icons/brands-and-logotypes" title="brands and logotypes icons">Brands and logotypes icons created by pictogramer - Flaticon</a>
