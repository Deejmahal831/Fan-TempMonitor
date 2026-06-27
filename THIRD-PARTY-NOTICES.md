# Third-Party Notices

This application is built on third-party open-source components. The compiled libraries below are
redistributed unmodified in the `lib/` folder. Each remains the property of its authors and is
governed by its own licence; follow the source links for full licence text and source code.

## Bundled libraries (`lib/`)

| Component | Purpose | Licence | Source |
|---|---|---|---|
| **LibreHardwareMonitorLib** | Core sensor reading (fans, temps, PWM) | MPL-2.0 | https://github.com/LibreHardwareMonitor/LibreHardwareMonitor |
| **HidSharp** | USB HID device access | Apache-2.0 | https://www.zer7.com/software/hidsharp · https://github.com/IntergatedCircuits/HidSharp |
| **RAMSPDToolkit-NDD** | Memory SPD / SMBus access | See project | https://github.com/hexagon-oss/RAMSPDToolkit |
| **DiskInfoToolkit** | Storage (SMART) temperatures | See project | https://www.nuget.org/packages/DiskInfoToolkit |
| **BlackSharp.Core** | Low-level support for the toolkits above | See project | https://www.nuget.org/packages/BlackSharp.Core |
| **System.Memory, System.Buffers, System.Numerics.Vectors, System.Runtime.CompilerServices.Unsafe, System.Management, System.Security.* , System.Threading.AccessControl** | .NET runtime support assemblies | MIT | https://github.com/dotnet/runtime |

The exact versions are the ones bundled in `lib/`. LibreHardwareMonitorLib here is version 0.9.6.

## External driver (not bundled)

| Component | Purpose | Source |
|---|---|---|
| **PawnIO** | Signed kernel driver that provides low-level hardware access on systems with Memory Integrity / the vulnerable-driver blocklist enabled. Installed separately by the user. | https://pawnio.eu |

PawnIO is **not** distributed with this project — users install it themselves from the official
site. This project only detects whether it is present and links to it.

## Notes on MPL-2.0 (LibreHardwareMonitorLib)

The Mozilla Public License 2.0 permits redistribution of the unmodified compiled library. The
corresponding source code is available at the LibreHardwareMonitor repository linked above. No
changes were made to the library.
