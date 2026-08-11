# ProjectMD Device and Toolchain Matrix

Status: initial inventory; qualification matrix not complete  
Revision: 0.1  
Owner package: PQ-900  
Related plan: [`PROJECTM_PARITY_AND_QUALIFICATION_PLAN.md`](PROJECTM_PARITY_AND_QUALIFICATION_PLAN.md)

## Environment authority

The simulator is authoritative for launch, lifecycle, source/build contracts,
and deterministic smoke behavior only. Physical devices are authoritative for
cadence under load, GPU behavior, energy, thermal transitions, battery effects,
and sustained qualification.

## Known environments

| ID | Hardware/platform | Toolchain/OS | Role | Current availability/evidence | Qualification status |
|---|---|---|---|---|---|
| SIM-IP17 | iPhone 17 Pro simulator | Xcode 26.6 / iOS SDK 26.5 / simulator runtime 26.5 | Fast build, lifecycle, renderer smoke, interim telemetry | `simulator-v5-30s`: 2,775 samples / 46.248 s; report PASS under explicit interim simulator budgets | Not a physical GPU/thermal gate |
| DEV-A14 | Daniel's iPhone 12 Pro Max | Physical iOS device; exact current OS/build must be recorded at run time | A14 baseline and minimum-tier candidate | Signed build 24 launched and produced `ProjectMD-iphone.png` smoke capture; current source signed build blocked at CodeSign | Sustained qualification OPEN |
| MAC-MINI | `dan@macmini` | macOS host, Xcode 26.6, iOS SDK 26.5 | Build, install, capture, Instruments/Metal workflow | Remote checkout `/Users/macos/Documents/ProjectMD`; unsigned simulator and arm64 iOS builds pass | Host only; not a device tier |

## Required device tiers before release

The exact models must be selected and recorded before PQ-900 closes:

| Tier | Purpose | Minimum required evidence |
|---|---|---|
| Minimum supported | Oldest device that product policy permits | Standard and worst accepted quality; lifecycle, audio, memory, thermal |
| A14 baseline | Daniel's iPhone 12 Pro Max or approved replacement | Full standard matrix plus high-complexity/transition stress |
| Current mid-tier | Representative current-volume device | Full release matrix and energy comparison |
| Current high-tier | Fastest supported class | Native-quality worst-case and shader/blur pressure |
| Small thermal envelope | Smaller battery/thermal device if supported | Fixed/adaptive thermal policy and case/ambient scenario |

For each physical device, record model identifier, SoC/GPU family, memory
class, display/refresh capabilities, OS build, battery health, ownership,
availability window, case policy, and whether it can be reserved exclusively.

## Required run fingerprint

Every physical result records:

- product source hash, signed binary hash, build configuration, signing team,
  and Metal shader/cache version;
- preset/resource/audio fixture hashes, seed, transition schedule, and scenario;
- drawable dimensions, orientation, refresh behavior, target FPS, quality,
  adaptive policy, screen brightness, and Reduce Motion/Low Power state;
- battery percentage/health, charging state, case, ambient temperature, radio
  policy, foreground/background state, and preconditioning result;
- Xcode/SDK/OS versions, Instruments mode, screen capture/mirroring state, and
  external trace paths;
- warm-up, valid interval, sample count, invalid/aborted events, and recovery
  interval.

## Device preflight checklist

1. Verify physical identity and exact OS/build against the matrix.
2. Confirm the product hash and signing/profile state.
3. Confirm Developer Mode/trust, installability, and local telemetry access.
4. Stop unrelated heavy apps and disable Low Power Mode unless it is the
   named scenario.
5. Set documented brightness and radio policy; begin in the approved battery
   range and unplugged for standard energy/thermal runs.
6. Record ambient temperature and case/airflow state.
7. Cool/precondition to the approved initial thermal state.
8. Run a correctness fixture before timing and retain its hash.
9. Abort/reclassify if any prerequisite is not met; never publish an invalid
   run as a performance failure or pass.

## Current blockers

- Only simulator sustained telemetry is current-source evidence.
- The latest signed physical-device attempt on `dan@macmini` fails CodeSign
  with `errSecInternalComponent` after Xcode selects the development identity
  and profile. The keychain must be unlocked/repaired in an interactive
  session before a fresh v5 current-source physical run can be accepted.
- Device tiers beyond the A14 baseline have not been reserved or measured.
- Ambient, battery, case, energy, external trace, and long-run thermal data are
  not yet present.
