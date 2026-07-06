# ThermoPropsMAT

A lean, portable, **native-MATLAB** thermofluid-property library with a
CoolProp-style query interface. Retrieve a thermodynamic property from two
independent state inputs — no Python, CoolProp, MEX, Java, .NET, web services,
or optional MATLAB toolboxes at runtime. The entire runtime is base-MATLAB
`.m` code; installation is just adding one folder to the path.

All fluids are validated against checked-in reference fixtures generated with
**CoolProp 7.2.0** to a **≤ 1 % relative** tolerance band. CoolProp is a
fixture-generation tool only and is never called at runtime.

## Install

Two equivalent ways to install; pick one. **Minimum MATLAB release: R2019b.**

**Option A — MATLAB toolbox (recommended for users).** Download
`ThermoPropsMAT.mltbx` from the [GitHub Releases](https://github.com/SystemsDoctor/thermopropsmat/releases)
page and either double-click it in MATLAB or run:

```matlab
matlab.addons.toolbox.installToolbox("ThermoPropsMAT.mltbx");
```

The Add-On Manager puts the library on your path automatically (and keeps it
across sessions) — no manual `addpath`. The packaged examples and the user
guide are bundled. Uninstall any time via **Home ▸ Add-Ons ▸ Manage Add-Ons**,
or `matlab.addons.toolbox.uninstallToolbox("ThermoPropsMAT")`.

**Option B — folder on path (for developers / a raw checkout).** Add the
`tpmat/` library folder to the path:

```matlab
addpath("path/to/thermopropsmat/tpmat");   % use fullfile / your OS path
```

That is the whole installation. Only `tpmat/` is needed by end users;
`tests/`, `examples/`, and `docs/` are not required to run the library.

> **Upgrading from an earlier checkout (TASK-045):** the library folder was
> renamed `matlab/` → `tpmat/`, and the per-call unit-system value was shortened
> `"USCS"` → `"US"`. Update your path call from `addpath("matlab")` to
> `addpath("tpmat")`, and pass `"US"` (not `"USCS"`) as the trailing unit-system
> argument. An existing `config.json` holding the old `"USCS"` value is read
> back as `"US"` automatically and self-heals on the next `PropsConfig` setter.

## Quick start

```matlab
addpath("tpmat");

% Saturation temperature of water at 1 atm (SI: Pa in, K out)
Tsat = FluidProps("T", "P", 101325, "Q", 0, "Water");

% Enthalpy of superheated steam
h = FluidProps("H", "T", 500, "P", 1.0e6, "Water");

% CoolProp-style SI alias (always SI)
h = PropsSI("H", "T", 500, "P", 1.0e6, "Water");

% USCS units for one call (degR, psia in; Btu/lbm out)
h_us = FluidProps("H", "T", 900, "P", 145, "Water", "US");

% Every supported property at one state, as a struct
S = FluidState("T", 300, "P", 101325, "Air");
```

Public functions: `FluidProps` (primary query), `PropsSI` (SI-only alias),
`FluidState` (all properties at one state), `PropsConfig` (optional memoization
cache control). **`PropsConfig`'s stored unit-system value is reference-only in
this release** — no property call reads it automatically, so pass `"SI"`
(default) or `"US"` explicitly as the trailing argument on every
`FluidProps`/`FluidState` call (see [docs/USER_GUIDE.md §4.4](docs/USER_GUIDE.md#44-propsconfig--session-configuration)).
Both short (`T,P,D,H,S,U,C,Q`) and long CoolProp aliases
(`DMASS,HMASS,SMASS,UMASS,CPMASS`) are accepted, case-insensitive.

## Supported fluids (16)

| | | |
|---|---|---|
| Water (`H2O`) | Air (`R729`) | Nitrogen (`N2`,`R728`) |
| CarbonDioxide (`CO2`,`R744`) | Ammonia (`NH3`,`R717`) | Propane (`R290`,`C3H8`) |
| Isobutane (`R600a`) | R134a | R32 |
| R1234yf | R22 | R12 |
| R143a | R152a | R1234ze(E) |
| R23 | | |

Water uses an IAPWS-IF97-compatible model (validated vs `IF97::Water`); the
rest are multiparameter Helmholtz EOS models (validated vs the matching
`HEOS::` backend). **Air is pseudo-pure** (single-phase only, no vapor quality);
the others are full-dome (true saturation line, quality, two-phase mixtures).
Per-fluid EOS basis, citations, validity ranges, reference states, and caveats
are in the user guide.

A fluid name known to CoolProp is **not** automatically supported here — only
the fluids above have native models tied to approved fixtures.

## Documentation

- **[docs/USER_GUIDE.md](docs/USER_GUIDE.md)** — full user guide: API, units,
  input pairs, the per-fluid limitation/source table, and error contract.

## Status

**Release 1.0.** All planned fluids are implemented and validated.
Out of scope for 1.0: mixtures, humid air, transport properties, cycle/process
functions in the library, and any runtime Python/CoolProp.

## License & citation

Released under the **MIT License** — see [LICENSE](LICENSE). When citing
results, cite ThermoPropsMAT **and** the underlying EOS publication for the
fluid used (each is listed with its source in
[docs/USER_GUIDE.md](docs/USER_GUIDE.md) §8). Reference fixtures and framework-
fluid coefficients were sourced (development-time only) from
[CoolProp](https://www.coolprop.org) 7.2.0, which is itself MIT-licensed.
