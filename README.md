<p align="center">
  <img src="MultiDash/MultiDash.png" alt="MultiDash logo" width="280">
</p>

# MultiDash V2.2

MultiDash is a configurable telemetry dashboard for FrSky ETHOS radios.

## What's new in V2.2

V2.2 adds **Automatic telemetry detection**, centers the flashing battery warning text, and clears the status badge when you remove its source.

### Use **Automatic telemetry detection**

Run detection with live telemetry and the model disarmed.

1. Tap MultiDash on the dashboard and choose **Configure widget**. Assign **Arm** if it’s blank.
2. Tap **Detect sensors**, then **Review results** when the scan finishes.
3. Check the suggested sources and any estimated cell count. If you use **ADC2**, select it yourself under **Power source**.
4. Tap **Apply**.

<p>
  <img src="assets/screenshots/detect-sensors.png" alt="Detect sensors and Review results buttons in MultiDash widget settings" width="390">
  <img src="assets/screenshots/review-detected-sensors.png" alt="MultiDash review screen showing ADC2, an estimated 2S cell count, and Rx VFR" width="390">
</p>

## Screenshots

### Rotorwing profile

![MultiDash V2 Rotorwing profile](assets/screenshots/rotorwing-profile.png)

### Dual Battery

<p>
  <a href="assets/screenshots/dual-battery-profile.png"><img src="assets/screenshots/dual-battery-profile.png" alt="MultiDash Dual Battery dashboard" width="49%"></a>
  <a href="assets/screenshots/dual-battery-post-flight.png"><img src="assets/screenshots/dual-battery-post-flight.png" alt="MultiDash Dual Battery post-flight summary" width="49%"></a>
</p>

## Requirements

- ETHOS 26.2.0 is the V2.2 target. Automatic telemetry detection requires ETHOS 26.1.0 or later. Manual source selection was tested on ETHOS 1.6.6 and 1.6.8.
- One Single Large Widget zone
- Telemetry sensors supported by ETHOS

## Features

- Pre-flight, in-flight, and post-flight views
- Horizontal dual-battery display with separate FLVSS readings and combined series voltage
- Per-pack voltage, per-cell voltage, percentage, sensor state, and cell-normalized pack mismatch warning
- Battery tower and battery-only dial gauge styles
- LiPo, LiHV, Li-ion, LiFe, and NiCd voltage curves and chemistry-specific thresholds
- Link, current, RPM, status, timer, and four general telemetry fields
- Explicit RPM warning and maximum thresholds
- Minimum/maximum flight statistics and persistent flight count
- Dark/light themes, three text sizes, model images, and per-model settings
- English, German, Spanish, French, Italian, Polish, Portuguese, Simplified Chinese, and Traditional Chinese
- Flashing no-telemetry warning, one-time telemetry-acquired beep, and armed/disarmed voice cues

## Operating profiles

Select one profile under **Model Settings → Operating profile**:

| Profile | Intended setup |
|---|---|
| Electric | One flight battery |
| Electric Dual Battery | Two monitored batteries, including two 6S packs used as a 12S system |
| Rotorwing | Battery plus the paired rotor RPM gauge |
| Fuel | Fuel or tank percentage using the original E / 1/2 / F dial |
| General | Flexible telemetry with the standard dashboard |

## Dual-battery setup

1. Select **Electric Dual Battery**.
2. Set Battery 1 Power Source to the first FLVSS.
3. Set Battery 2 Power Source to the second FLVSS.
4. Optionally set Total Pack Voltage Source to a separate full-pack sensor. Without one, MultiDash adds Battery 1 and Battery 2.
5. Select the chemistry and cells per battery. For two 6S packs, set **6**.
6. Verify both pack voltages, per-cell values, and total series voltage before flight.
7. Adjust the per-cell pack mismatch warning and alert thresholds if needed.

## Telemetry protocols

MultiDash uses the sensors ETHOS exposes from ACCESS, ACCST, TD, TW, CRSF/ELRS, mLRS, and MULTI-Module setups. You can also assign sources by hand. Set your link warning thresholds for the unit shown by your sensor.

## Installation

Download the ZIP for your setup from [MultiDash V2.2](https://github.com/stevemccormack/MultiDash-ETHOS-26/releases/tag/v.0.2.2).

- In **ETHOS Suite**, choose **Install from local .zip** and open `MultiDash_ETHOS_installer.zip`.
- For a manual install, use `MultiDash_manual_install.zip` and place the included folder at `SCRIPTS:/MultiDash`.

Custom model images stay outside the widget package. Put an ETHOS-supported image (normally PNG or BMP) in `BITMAPS:/models`, no larger than 350 KiB, then select it in MultiDash settings.

## Upgrading

Back up your MultiDash folder and keep your model settings when you install. Existing source assignments, thresholds, and flight counts carry over. Restart the radio after installing.

## Safety

Check sensor assignments, pack voltage, cell count, warnings, arming, and failsafe on the ground before flying. When reporting a problem, include the radio, ETHOS version, receiver or protocol, telemetry sources, screenshots, and steps to reproduce it.

## Credits

MultiDash was created and developed by Steven McCormack. It was made for FrSky ETHOS 26 and takes inspiration from Rob Thomson's Rotorflight and DashX Lua suites.

## License

This project is released under the GNU General Public License. See
[LICENSE](LICENSE) for details.
