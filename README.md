# TGLDmicJK

Internal **digital microphone** support for the **HP EliteBook 840 G6** (and possibly other Whiskey Lake / Comet Lake laptops with an Intel cAVS 1.8 audio DSP) on a Hackintosh running **macOS Tahoe**. Works with a root-patched AppleHDA and, since 0.6.6, with [SimpleHDA](https://github.com/laobamac/SimpleHDA).

This is a fork of [TGLDmicEx](https://github.com/qqaoshi888/TGLDmicEx) (itself a fork of [labrouss/TGLDmic](https://github.com/labrouss/TGLDmic)), with fixes made while getting the mic working on an 840 G6. Everything below was tested on that one machine. It is unofficial and use is at your own risk, because it is a kernel extension that boots firmware on your audio DSP.

## Why the mic does not work on a normal Hackintosh

The mic array on these laptops is a PDM digital microphone wired to the Intel audio DSP (cAVS), not to the Realtek codec. AppleALC and layout patches can fix speakers and headphones, but they never see the mic. This kext:

1. boots Intel's SOF firmware on the DSP,
2. captures the PDM microphone through the DSP,
3. feeds the samples into AppleHDA's own "Internal Microphone" input through a Lilu hook on `AppleHDAEngine::convertInputSamples`.

macOS then sees an ordinary built-in mic. No aggregate device or virtual driver is needed.

## What changed compared with upstream (TGLDmicEx 0.6.4)

| #   | Problem on the 840 G6                                                                                                                                                                                            | Fix                                                                                                                                                                                                                                                                        |
| --- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1   | With `alcid=18` the mic engine is not named `DevShortNameIMic`, so the kext never claimed the mic.                                                                                                               | The mic engine is now identified by its selector (`InternalMic`), with the old name check kept as a fallback. The search also keeps going for the late-loading AppleHDA of a root-patched system.                                                                          |
| 2   | The DSP would not power up: `ADSPCS` stayed frozen at `0x001c003c` and the log said `FAIL core0 power up (CPA)`. BAR4 was returning HDA registers, not DSP registers.                                            | `PPCTL.GPROCEN` (bit 30) is now set before the DSP is touched, the cores are put in reset first (Linux SOF order), and extra BAR4/`ADSPCS` diagnostics are logged.                                                                                                         |
| 3   | After hours of uptime the mic died with `FAIL DMA alloc (<4GB contiguous)`. The kext allocated 544 KB of contiguous low memory on every mic start, and macOS eventually could not find any.                      | The DMA buffers are reserved once soon after boot (retrying until it works) and kept between DSP boots.                                                                                                                                                                    |
| 4   | With SimpleHDA the mic was never found: SimpleHDA translates the engine name and the selector text ("Built-in Input", "Internal Microphone", ...), so the English-name checks failed and `ImicStreams` stayed 0. | The mic engine is now recognised without relying on any text: by the selector's `InternalMic` key or `imic` port value, or, when the text is translated, as the only input engine whose selector offers exactly one choice. The input engines seen are written to the log. |

Identity changes, so this build can be told apart from the original. The name is simply TGLDmic + JK (the author), and it targets the HP EliteBook 840 G6 / cAVS 1.8 DSP:

- bundle: `TGLDmicJK.kext`, executable `TGLDmicJK`, bundle id `com.jk.TGLDmicJK`, version `0.6.6`
- the log banner reads `TGLDmicJK (TGLDmic fork) v0.6.6`

Deliberately **not** renamed: the C++ class (`TGLDmic`), the Lilu plugin name and the boot arguments (`-tgldmiclilu`, `-tgldmicoff`, ...). Keeping them means an existing TGLDmic setup works with no changes beyond the kext entry. Because the class name is shared with the original kext, **never load TGLDmicJK and the original TGLDmic together.**

The full source diff against upstream 0.6.4 is in `patches/tgldmicjk-840g6-vs-upstream-0.6.4.patch`.

## Tested configuration

|                  |                                                                                                                     |
| ---------------- | ------------------------------------------------------------------------------------------------------------------- |
| Laptop           | HP EliteBook 840 G6, Intel Core i5-8365U                                                                            |
| Audio controller | Intel 8086:9DC8 (cAVS 1.8), PCI class `0x040100` (DSP enabled in BIOS)                                              |
| macOS            | Tahoe 26.7.3 (25G342)                                                                                               |
| OpenCore         | 1.0.8                                                                                                               |
| Lilu             | 1.7.2                                                                                                               |
| AppleALC         | 1.9.8 with `alcid=18`                                                                                               |
| Speakers         | legacy AppleHDA restored with a MyKextInstaller root patch (confirmed up to 0.6.5)                                  |
| SimpleHDA        | 1.0.3 + AppleALC 1.9.8, `alcid=18` (support added in 0.6.6, confirmed working)                                      |
| Result           | Internal Microphone works, clear audio, stable over many hours, survives sleep/wake and repeated record/stop cycles |

The kext matches these PCI IDs: `8086:02C8`, `9DC8`, `A348`, `06C8` (Comet Lake / Whiskey Lake / Coffee Lake, cAVS 1.8) and `A0C8`, `43C8`, `34C8` (Tiger Lake, cAVS 2.5). Only `9DC8` has been tested in this fork. Treat everything else as untested.

## Requirements

- macOS with a working **AppleHDA**: either a root patch (OCLP / MyKextInstaller) **or** [SimpleHDA](https://github.com/laobamac/SimpleHDA), which loads its own copy of AppleHDA at boot. Do not use both. A layout (AppleALC `alcid` / SimpleHDA `shdaid`) must give you an "Internal Microphone" input.
- **Lilu 1.7.2** (use the RELEASE build for daily use).
- In BIOS the audio DSP must be enabled. The HDA controller's PCI class should be `0x040100`. Check with:
  ```
  ioreg -rn HDAS -w0 | grep class-code
  ```
  `<00010400>` means class `0x040100`.
- A laptop whose mic is a PDM array on the DSP (most business laptops of this generation).

## Install

1. **Back up your EFI folder.**
2. Build the kext (see "Build" below) or use a prebuilt zip, and copy `TGLDmicJK.kext` to `EFI/OC/Kexts/`.
3. In `config.plist` → `Kernel` → `Add`, **remove any existing TGLDmic / TGLDmicEx entry** and add:

   | Key            | Value                      |
   | -------------- | -------------------------- |
   | BundlePath     | `TGLDmicJK.kext`           |
   | ExecutablePath | `Contents/MacOS/TGLDmicJK` |
   | PlistPath      | `Contents/Info.plist`      |
   | Enabled        | `true`                     |
   | MinKernel      | `19.0.0`                   |

   The entry must come **after Lilu** (and after AppleALC) in the list.

4. Add the boot argument `-tgldmiclilu`. Keep your other args (for example `alcid=18`); on a beta macOS you also need `-lilubetaall`.
5. Reboot.

Optional boot arguments:

| Argument                | Effect                                                                 |
| ----------------------- | ---------------------------------------------------------------------- |
| `tgldmicgain=<percent>` | software gain on the mic, 0 to 400 (default 100; 200 is twice as loud) |
| `-tgldmicoff`           | disable the kext without removing it                                   |
| `-tgldmicdbg`           | verbose kext logging                                                   |

## Verify

While a recording is running (Voice Memos, or System Settings → Sound → Input with the level meter visible), run:

```
ioreg -l -w0 -c TGLDmic | grep -E '"(BootState|HookFills|ImicStreams|InjectImicTag|InjectState|Streaming|PowerHold|ADSPCS|PPCTL)"'
ioreg -l -w0 -c TGLDmic | grep '"Log"' | tr ',' '\n' | tail -n 15
```

A healthy recording shows:

| Value                           | Healthy                                   |
| ------------------------------- | ----------------------------------------- |
| `BootState`                     | `1`                                       |
| `ImicStreams` / `InjectImicTag` | `1`                                       |
| `InjectState`                   | `2` while recording                       |
| `Streaming` / `PowerHold`       | `Yes` while recording                     |
| `HookFills`                     | climbing every time you run the command   |
| `PPCTL`                         | has bit 30 set (for example `1073741888`) |

When nothing is recording, `InjectState` is `1`, `Streaming` and `PowerHold` are `No`, and `ADSPCS` reads `0x10f`. That is the normal idle state: the DSP is powered off and is booted again (about 120 ms) the next time an app opens the mic.

## Troubleshooting

| What you see                                               | Likely cause / fix                                                                                                                                                                                                                                                              |
| ---------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| The `ioreg` command prints nothing                         | The kext is not loaded. Check the `config.plist` entry (path, order after Lilu, enabled), `kmutil showloaded \| grep -i tgldmicjk`, and that `-tgldmiclilu` is in `nvram boot-args`.                                                                                            |
| `ImicStreams = 0` or `InjectImicTag = 0`                   | The kext has not found AppleHDA's Internal Microphone yet (wait up to ~4 min), or your layout does not expose one. Look for `inject: input engine ...` lines in the log: they show each input engine and what the kext made of its selector. Post them if the mic is not found. |
| Log shows `Lilu hook not installed`                        | Lilu is too old or too new for your macOS. Use `-lilubetaall` on a beta macOS.                                                                                                                                                                                                  |
| `boot: FAIL core0 power up (CPA)` with `ADSPCS 0x001c003c` | The DSP window is not enabled. This build handles it with `GPROCEN`. If it still happens, check that your BIOS has the DSP enabled (PCI class `0x040100`).                                                                                                                      |
| `boot: FAIL DMA alloc`                                     | Not enough contiguous low memory. This build reserves the buffers early. If it still shows up shortly after boot, post your log.                                                                                                                                                |
| `HookFills` rises but the recording is silent              | Raise `tgldmicgain`, and check the input device and level in System Settings → Sound.                                                                                                                                                                                           |
| Mic stops after sleep                                      | Post the last 50 lines of the log (command above) immediately, before rebooting, because a reboot clears it.                                                                                                                                                                    |

## Build

On macOS with the Xcode command line tools (`xcode-select --install`), git, python3 and an internet connection:

```
./build.sh
```

This clones Acidanthera's MacKernelSDK and Lilu 1.7.2 into a temp folder, builds the kext and writes:

```
kext/build/TGLDmicJK.kext
kext/build/TGLDmicJK.kext.zip
```

The kext embeds the Intel SOF firmwares in `firmware/intel/` (see `firmware/LICENCE.Intel`).

## Uninstall

Delete the kext from `EFI/OC/Kexts/`, remove its `config.plist` entry and the `-tgldmiclilu` boot argument, then reboot.

## Credits and license

- **labrouss**: the original TGLDmic (BSD-3-Clause)
- **qqaoshi888**: TGLDmicEx, the fork this build starts from
- **Intel**: Sound Open Firmware binaries (`firmware/LICENCE.Intel`)
- **Acidanthera**: Lilu and MacKernelSDK
- **JK**: 840 G6 modifications (mic detection by selector, `GPROCEN` DSP enable, persistent DMA buffers) and this packaging

Source is under the BSD 3-Clause license in `LICENSE`, unchanged from upstream. Upstream's own documentation is kept in `docs/` and `UPSTREAM-README.md`; those files still use the original TGLDmic names.
