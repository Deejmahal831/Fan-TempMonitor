# Fan & Temperature Monitor

A lightweight local Windows app that shows every fan in your PC with its **live speed (RPM)**
as an animated spinning fan, alongside **temperature ring-gauges** that change colour with heat,
and **fan-control (PWM %) bars** — grouped by the hardware component each fan cools.

No install, no telemetry, no background service. Just a PowerShell script + the open-source
[LibreHardwareMonitor](https://github.com/LibreHardwareMonitor/LibreHardwareMonitor) library.

![Screenshot](docs/screenshot.png)

---

## Requirements

- **Windows 10 or 11** (64-bit)
- **Administrator rights** — reading fan/temperature sensors requires low-level hardware access
- For **CPU & motherboard** sensors: the free **PawnIO** driver (see setup below). GPU and disk
  temps work without it.

.NET Framework 4.8 is already built into Windows 10/11, so there's nothing else to install.

---

## Setup

### 1. Download

Click the green **Code → Download ZIP** button above, then unzip it somewhere
(e.g. `C:\Tools\FanMonitor`). Or `git clone` the repo.

### 2. Install PawnIO (for CPU & motherboard sensors)

Modern Windows ships with **Memory Integrity / Core Isolation** turned on, which **blocks the old
`WinRing0` driver** that most monitoring tools use. This app instead uses **PawnIO** — a small,
**Microsoft-signed**, allow-listed driver that works with those security features on.

1. Go to **<https://pawnio.eu>** and download the installer.
2. Run it and follow the prompts (reboot if asked).

> Without PawnIO you'll still see **GPU** temps/fans, but **CPU and motherboard** sensors will be
> blank — the app shows a banner with this link when that happens. (If your PC already has another
> tool that installed PawnIO, you're good to go.)

### 3. Run it

Double-click **`Fan Monitor (no console).vbs`** — it opens just the app window, no console.
(Or use **`Start Fan Monitor.cmd`** if you want to see a console/logs.)

Click **Yes** on the Administrator (UAC) prompt.

> **SmartScreen / antivirus note:** because this reads hardware through a kernel driver and the
> script isn't code-signed, Windows SmartScreen may warn you ("Windows protected your PC") and some
> antivirus may flag it. That's expected for this kind of tool. The whole thing is open source —
> read every line here — and you can click **More info → Run anyway**.

---

## What you're looking at

- **Spinning fan icons** turn at a speed that scales with the real RPM. A **grey, still** fan means
  that header is empty or the fan is stopped (idle 0-RPM mode).
- **Temperature gauges** fill and shift **green → amber → red** with heat, and gently **pulse/glow**
  when hot (≥ 75 °C).
- Fans **tint toward red** when the component they cool runs hot.
- **PWM bars** show the duty-cycle % the motherboard is driving each fan header at.
- The status bar shows the max CPU temp and how many fans are spinning, refreshing every second.

### About "which temps a fan controls"

Motherboards don't expose the actual fan-curve mapping (which sensor drives which header) to
software. This app does the closest honest thing: it **groups each component's fans with that
component's own temperatures** (CPU fan ↔ CPU temps, GPU fan ↔ GPU temp, chassis fans ↔ board temps).

---

## Troubleshooting

| Problem | Fix |
|---|---|
| Only GPU shows; no CPU/motherboard sensors | Install **PawnIO** (see setup) and reopen the app. |
| "Running scripts is disabled on this system" | Use the provided `.vbs` / `.cmd` launchers — they bypass the execution policy safely. |
| SmartScreen blocks it | **More info → Run anyway**. |
| Nothing happens after the UAC prompt | Make sure the `lib` folder sits next to `FanMonitor.ps1`. |
| A fan shows 0 RPM | That header has no fan connected, or the fan is in zero-RPM idle mode. |

---

## How it works

`FanMonitor.ps1` self-elevates, loads `LibreHardwareMonitorLib` (bundled in `lib/`), opens the
sensors, and draws a WinForms dashboard with GDI+ — animated by a timer, polled once per second.
Everything runs locally; nothing is sent anywhere.

## Credits & licence

This project's own code is released under the **MIT License** (see [LICENSE](LICENSE)).
It bundles third-party open-source libraries (LibreHardwareMonitor, HidSharp, and others) and
relies on the PawnIO driver — see [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md) for their
licences and source links.
