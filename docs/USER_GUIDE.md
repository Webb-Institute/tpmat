# ThermoPropsMAT User Guide (Release 1.0)

A lean, portable, **native-MATLAB** thermofluid-property library with a
CoolProp-inspired query interface. No Python, CoolProp, MEX, Java, .NET, web
services, or optional MATLAB toolboxes are required at runtime — the entire
runtime is base-MATLAB `.m` code.

This guide reports the verified behavior of the shipped
library. Every per-fluid claim traces to an approved entry and the validity
ranges encoded in `tpmat/+thermoprops/fluidRegistry.m`. The guide does not
extend the contract; it summarizes it.

> **Validation basis.** All fluids are validated against checked-in reference
> fixtures generated with **CoolProp 7.2.0**, to a **≤ 1 % relative** tolerance
> band (escalation required if unachievable). CoolProp is a fixture-generation
> tool only; it is never called at runtime.

---

## Contents

1. [Package structure](#1-package-structure)
2. [Installation](#2-installation)
3. [Quick start](#3-quick-start)
4. [Public API](#4-public-api)
   - [`FluidProps`](#41-fluidprops--primary-property-query)
   - [`PropsSI`](#42-propssi--si-only-compatibility-alias)
   - [`FluidState`](#43-fluidstate--all-properties-at-one-state)
   - [`PropsConfig`](#44-propsconfig--session-configuration)
5. [Unit systems](#5-unit-systems)
6. [Property keys](#6-property-keys)
7. [Input pairs and inversion](#7-input-pairs-and-inversion)
8. [Supported fluids](#8-supported-fluids)
   - [Per-fluid limitation / source table](#81-per-fluid-limitation--source-table)
   - [Per-fluid detail](#82-per-fluid-detail)
9. [Error identifiers](#9-error-identifiers)
10. [Known limitations](#10-known-limitations)

---

## 1. Package structure

All user-installed code lives beneath `tpmat/`. End users interact only with
the four top-level functions; everything under `+thermoprops/` is internal.

```text
tpmat/
├── FluidProps.m          % primary property-query entry point
├── FluidState.m          % all supported properties at one state, as a struct
├── PropsSI.m             % SI-only CoolProp-compatibility alias
├── PropsConfig.m         % cache control + reference-only unit-system value
└── +thermoprops/         % internal namespace (not called directly)
    ├── dispatch.m, validateQuery.m, fluidRegistry.m
    ├── convertInputsToSI.m, convertOutputFromSI.m, unitDefinitions.m
    ├── getConfig.m, writeConfig.m, cache.m
    ├── +helmholtz/        % shared multiparameter Helmholtz EOS engine
    ├── +inversion/        % fluid-agnostic input-pair inversion layer
    └── +fluids/           % one self-contained module per fluid
```

`tests/`, `examples/`, and `docs/` are **not** required to use the library.

---

## 2. Installation

Two equivalent installation methods; pick one.

### Method A — MATLAB toolbox / Add-On (recommended)

1. Download `ThermoPropsMAT.mltbx` from the project's GitHub Releases page.

2. In MATLAB, double-click the file, or run:
   
   ```matlab
   matlab.addons.toolbox.installToolbox("ThermoPropsMAT.mltbx");
   ```

The Add-On Manager installs the library, puts it on the path automatically, and
persists it across sessions — no manual `addpath`/`savepath`. The packaged
`examples/` and this user guide are bundled inside the toolbox. To remove it,
use **Home ▸ Add-Ons ▸ Manage Add-Ons**, or:

```matlab
matlab.addons.toolbox.uninstallToolbox("ThermoPropsMAT");
```

### Method B — folder on the path (developers / raw checkout)

1. Obtain the repository (or the `tpmat/` folder).

2. In MATLAB, add the `tpmat/` folder to the path:
   
   ```matlab
   addpath("C:\path\to\thermopropsmat\tpmat");   % Windows
   % addpath("/path/to/thermopropsmat/tpmat");   % macOS / Linux
   ```

3. (Optional) `savepath` to persist across sessions.

Either way it is the complete installation — no compilation, no external
dependencies.

> **Building the toolbox from source (maintainers).** The committed
> `ThermoPropsMAT.prj` is the toolbox-packaging project; run
> `tools/build_toolbox.m` (or
> `matlab.addons.toolbox.packageToolbox("ThermoPropsMAT.prj","ThermoPropsMAT.mltbx")`)
> to produce the `.mltbx`. Building needs MATLAB R2023a+; the built toolbox
> runs on R2019b+.

**Minimum MATLAB release: R2019b** (the `arguments`-block floor). Uses only
base-MATLAB functions; paths are constructed with `fullfile` for cross-OS
portability. Queries run on a read-only `prefdir` (a missing `config.json`
falls back to the SI default with no write); only `PropsConfig` setters write.

---

## 3. Quick start

```matlab
addpath("tpmat");

% Saturation temperature of water at 1 atm (SI: Pa in, K out)
Tsat = FluidProps("T", "P", 101325, "Q", 0, "Water")     % ~373.12 K

% Enthalpy of superheated steam (SI)
h = FluidProps("H", "T", 500, "P", 1.0e6, "Water")       % J/kg

% Same query through the CoolProp-style SI alias
h = PropsSI("H", "T", 500, "P", 1.0e6, "Water")          % identical

% USCS units for one call (degR in, psia in, Btu/lbm out)
h_us = FluidProps("H", "T", 900, "P", 145, "Water", "US")

% Every property at one state, in one call
S = FluidState("T", 300, "P", 101325, "Air")             % struct of all keys
```

---

## 4. Public API

### 4.1 `FluidProps` — primary property query

```matlab
value = FluidProps(outputKey, inputKey1, inputValue1, inputKey2, inputValue2, fluidName)
value = FluidProps(outputKey, inputKey1, inputValue1, inputKey2, inputValue2, fluidName, unitSystem)
```

Same 6-argument shape as the common CoolProp high-level call, plus an optional
7th argument selecting the unit system **for that call**.

- Keys and `fluidName` accept MATLAB **string scalars** (char vectors are
  normalized). Keys are case-insensitive.
- The optional 7th argument `unitSystem` is `"SI"` (default) or `"US"`.
- **`FluidProps` does not read `PropsConfig`.** When the 7th argument is
  omitted, it operates in SI regardless of any session setting, so each call is
  explicit and side-effect-free. To honour a session default, pass it
  explicitly: `FluidProps(..., PropsConfig("get").unitSystem)`.
- A valid but unimplemented query fails clearly rather than silently
  approximating.

**Vectorized inputs.** `inputValue1` / `inputValue2` accept either two scalars
or two **equal-length** column vectors; the return matches (scalar or column
vector). There is **no scalar broadcasting** — to sweep one input at a constant
second input, pass the constant as a matching-length column. `outputKey`, the
input keys, and `fluidName` remain scalar.

```matlab
T = (300:10:400).';
P = 101325 * ones(size(T));                           % same length as T
h = FluidProps("H", "T", T, "P", P, "Water");         % column vector out
```

### 4.2 `PropsSI` — SI-only compatibility alias

```matlab
value = PropsSI(outputKey, inputKey1, inputValue1, inputKey2, inputValue2, fluidName)
```

Thin alias for users familiar with the CoolProp convention. Accepts the same
6-argument signature and forwards to `FluidProps(..., "SI")`, so it **always**
operates in SI and never reads or mutates the session setting. Vector inputs
forward unchanged.

### 4.3 `FluidState` — all properties at one state

```matlab
S = FluidState(inputKey1, inputValue1, inputKey2, inputValue2, fluidName)
S = FluidState(inputKey1, inputValue1, inputKey2, inputValue2, fluidName, unitSystem)
```

Returns every supported property at one state point as a struct, so you read
many properties from a single call. The last six arguments occupy the same
positions as the last six of `FluidProps` (drop the leading `outputKey`).
Inputs are scalar.

- Struct fields: `T, P, D, H, S, U, C, Q`.
- The optional trailing `unitSystem` is the same per-call mechanism as
  `FluidProps` (default `"SI"`); struct values are in the selected unit system.
- Each field equals the corresponding individual `FluidProps` call.
- A field is **`NaN`** where the property is undefined for the resolved state —
  `C` (cp) and `Q` on the two-phase dome, and `Q` for a pseudo-pure fluid (Air)
  with no single vapor quality.
- Genuine input problems (unrecognized key, non-finite value, invalid unit
  system, unsupported fluid, unsupported input pair, out-of-range) raise the
  same identifiers as `FluidProps`; only an undefined-for-phase property is
  reported as `NaN`.

```matlab
S = FluidState("P", 101325, "Q", 0, "Water");   % saturated liquid at 1 atm
S.T    % saturation temperature
S.D    % saturated-liquid density
S.C    % NaN (cp undefined on the dome)
```

### 4.4 `PropsConfig` — session configuration

`PropsConfig` controls user preferences only; it does **not** compute fluid
properties.

**Treat `PropsConfig` as a reference/storage file in this release, not a
behavior switch — with one exception.** Of the two settings it persists:

- **`unitSystem` has no automatic effect on any property call.** `FluidProps`,
  `FluidState`, and `PropsSI` never read `PropsConfig` (§4.1–§4.3; TASK-036).
  Setting it only stores a value you can retrieve and pass explicitly; it does
  not change what `"SI"` (the default) or an omitted 7th argument does anywhere.
  If you want one unit-system choice to apply across a whole script without
  retyping it, capture it once and reuse the variable —
  `us = PropsConfig("get").unitSystem;` (or simply `us = "US";`) — then pass
  `us` as the trailing argument at each call.
- **`cacheEnabled` *is* read automatically**, by `thermoprops.dispatch` on
  every call, to decide whether to use the memoization cache described below.
  This is the one `PropsConfig` setting with a direct, automatic runtime
  effect. **It defaults to ON** (since 2026-06-30) — call
  `PropsConfig("setCache", false)` if you want it off.

```matlab
config  = PropsConfig("get")              % struct with unitSystem, cacheEnabled
PropsConfig("setUnitSystem", "SI")        % stores a value only — not auto-applied
PropsConfig("setUnitSystem", "US")
PropsConfig("reset")                       % restore defaults, clear caches
PropsConfig("setCache", true)             % enable memoization (default ON) — this one IS live
PropsConfig("setCache", false)            % disable memoization
enabled = PropsConfig("getCache")         % current flag (logical)
PropsConfig("clearCache")                  % empty result cache, keep the flag
```

**Persistence.** Configuration is stored as JSON at
`fullfile(prefdir, "ThermoPropsMAT", "config.json")` — outside the installed
library, so user preferences never modify the shipped folder. A missing file
yields the SI default with `cacheEnabled = true`; the file is written only when
explicitly configured. An unreadable/invalid file raises
`ThermoPropsMAT:ConfigReadFailure` with reset guidance.

```json
{ "schemaVersion": 1, "unitSystem": "SI", "cacheEnabled": true }
```

**Memoization cache (default ON since 2026-06-30).** A fixed-capacity (256-entry) LRU
cache memoizes repeated identical lookups for iterative callers (e.g. a cycle
solver re-evaluating one operating point). The cache key is the SI-boundary
query tuple (`outputKey`, `fluidName`, both input keys, and both input values
*after* conversion to SI), so SI and USCS calls to the same physical state share
a slot and a hit is bit-identical to the cold call. Only successful results are
cached; errors cache nothing. The cache is emptied on `setUnitSystem`, `reset`,
and `clearCache`. A disabled cache adds no measurable overhead.

---

## 5. Unit systems

SI is the internal calculation system. USCS inputs are converted to SI before
evaluation and SI outputs converted back afterward.

| Key            | Meaning                  | SI unit           | USCS unit         |
| -------------- | ------------------------ | -----------------:| -----------------:|
| `T`            | Absolute temperature     | K                 | degR              |
| `P`            | Absolute pressure        | Pa                | psia              |
| `D`            | Mass density             | kg/m³             | lbm/ft³           |
| `H`            | Specific enthalpy        | J/kg              | Btu/lbm           |
| `S`            | Specific entropy         | J/(kg·K)          | Btu/(lbm·degR)    |
| `U`            | Specific internal energy | J/kg              | Btu/lbm           |
| `C` / `CPMASS` | Isobaric specific heat   | J/(kg·K)          | Btu/(lbm·degR)    |
| `Q`            | Vapor quality            | 1 (dimensionless) | 1 (dimensionless) |

Notes:

- **Temperature is degrees Rankine in USCS** — a pure ratio (× / ÷ 1.8, no
  offset). `P` is absolute (psia), never gauge.
- Entropy and specific-heat USCS denominators also use degR.
- An invalid `unitSystem` (anything other than `"SI"` or `"US"`) raises
  `ThermoPropsMAT:InvalidUnitSystem`.

```matlab
% SI (default)
T = FluidProps("T", "P", 101325, "Q", 0, "Water");        % K

% USCS — saturation temperature of water at 14.6959 psia, in degR
T = FluidProps("T", "P", 14.6959, "Q", 0, "Water", "US");
```

---

## 6. Property keys

Both short and long (CoolProp-style) aliases are accepted at the public
boundary; matching is case-insensitive after normalization.

| Canonical key | Accepted aliases |
| ------------- | ---------------- |
| `T`           | `T`              |
| `P`           | `P`              |
| `D`           | `D`, `DMASS`     |
| `H`           | `H`, `HMASS`     |
| `S`           | `S`, `SMASS`     |
| `U`           | `U`, `UMASS`     |
| `C`           | `C`, `CPMASS`    |
| `Q`           | `Q`              |

An unrecognized key/alias raises `ThermoPropsMAT:InvalidPropertyKey` with the
list of accepted keys.

**Outputs available** (all fluids): `D, H, S, U, C`, plus `T`/`P`
pass-through. Full-dome fluids also return `Q`. `C` (cp) is **undefined on the
two-phase dome** and raises `ThermoPropsMAT:NoImplementedModel` (or is reported
as `NaN` by `FluidState`).

---

## 7. Input pairs and inversion

The library recovers state by bracketed 1-D root finding (`fzero`, base MATLAB)
over each fluid's verified `(T,P) → property` evaluator — no separate backward
equations are transcribed. Supported pair categories (either key order):

- **Forward** `(T,P)`.
- **Saturation** `(P,Q)` and `(T,Q)` — full-dome fluids only.
- **Anchored** — one anchor (`T` or `P`) plus one constraint in `{D,H,S,U}`:
  `(P,H) (P,S) (P,U) (P,D)` and `(T,D) (T,H) (T,S) (T,U)`.
- **Two-unknown** — both constraints in `{D,H,S,U}` (single-phase scope):
  `(H,S) (D,H) (D,S) (D,U) (U,S)`.

Behaviour:

- **Two-phase handoff is applied for the P-anchor.** At fixed `P` the dome is a
  clean gap in the constraint, so `(P,X)` with `X` inside `[X_f, X_g]` returns
  the saturated mixture and quality. At fixed `T` the compressed liquid overlaps
  the dome in `H`/`U`, so `(T,X)` resolves to the single-phase liquid branch
  first; reach genuine two-phase states at fixed `T` via explicit `(T,Q)`.
- **Quality output from `(H,P)`** (and other supported pairs): inside the dome
  `Q = (H − h_f)/(h_g − h_f)`, clamped to `[0,1]`; single-phase states return
  **`NaN`** (no exception), so sweeping callers can test `isnan(Q)`.
- **Conditioning.** The liquid `(T,X)→P` direction for `X ∈ {H,S,U}` is
  ill-conditioned (the property is nearly pressure-independent in the compressed
  liquid); the well-conditioned `(P,X)→T` direction is the one pinned to 1 %
  against fixtures. Prefer a two-unknown pair that includes `D` or `S`; `(H,U)`
  is accepted but near-collinear (non-unique) for liquids.
- **Degenerate / out-of-domain inputs** raise `ThermoPropsMAT:OutOfRange`
  rather than silently extrapolating. Pairs mixing `Q` with a non-`T`/`P` key
  raise `ThermoPropsMAT:UnsupportedInputPair`.

```matlab
T = PropsSI("T", "P", 1.0e6, "H", 2.8e6, "Water");   % superheated steam T(P,H)
Q = PropsSI("Q", "H", 1.5e6, "P", 101325, "Water");  % quality from (H,P)
P = PropsSI("P", "D", 5.0,   "H", 2.9e6, "Water");   % two-unknown P(D,H)
```

---

## 8. Supported fluids

Sixteen fluids are registered. A fluid name known to CoolProp is **not**
automatically supported here — only the fluids below have native models tied to
approved reference fixtures.

Two model families:

- **Water/IF97** — an IAPWS-IF97-compatible formulation (the first model;
  Region 1/2/3 structure, full saturation line).
- **Multiparameter Helmholtz EOS** — Air plus the framework fluids and
  refrigerants, evaluated by the shared `thermoprops.helmholtz` engine and (for
  the refrigerants) the shared `thermoprops.fluids.frameworkFluid` driver.

**Air is pseudo-pure** (a mixture treated as one fluid): it has distinct
bubble/dew curves, so it has **no single saturation line and no vapor quality**
— single-phase only; any `Q` query raises `ThermoPropsMAT:UnsupportedInputPair`,
and states between the bubble/dew curves raise `ThermoPropsMAT:OutOfRange`. All
other fluids are full-dome (true saturation line, `Q`, two-phase mixtures).

### 8.1 Per-fluid limitation / source table

| Fluid (aliases)                            | EOS basis (citation)         | CoolProp backend (v7.2.0) | T range          | P range (max) | Saturation (Tsat) | Ref. state                  | Caveats                                                  |
| ------------------------------------------ | ---------------------------- | ------------------------- | ---------------- | ------------- | ----------------- | --------------------------- | -------------------------------------------------------- |
| **Water** (`H2O`)                          | IAPWS-IF97-compatible        | `IF97::Water`             | 273.15–1073.15 K | 100 MPa       | 273.16–647.096 K  | IF97 (H=0,S=0 at triple pt) | full dome; supercritical in scope                        |
| **Air** (`R729`)                           | Lemmon et al. 2000           | `HEOS::Air`               | 60–2000 K        | 2000 MPa      | — (pseudo-pure)   | NBP (CoolProp default)      | **single-phase only; no `Q`**                            |
| **Nitrogen** (`N2`,`R728`)                 | Span et al. 2000             | `HEOS::Nitrogen`          | 63.151–2000 K    | 2200 MPa      | 63.151–126.192 K  | reported, no offset         | full dome                                                |
| **CarbonDioxide** (`CO2`,`R744`)           | Span & Wagner 1996           | `HEOS::CarbonDioxide`     | 216.592–2000 K   | 800 MPa       | 216.592–304.127 K | IIR (assigned)              | complete EOS; solid region reachable                     |
| **Ammonia** (`NH3`,`R717`)                 | Gao et al. 2020              | `HEOS::Ammonia`           | 195.495–725 K    | 1000 MPa      | 195.495–405.56 K  | reported, no offset         | GaoB terms; no melting line                              |
| **Propane** (`R290`,`C3H8`)                | Lemmon et al. 2009           | `HEOS::n-Propane`         | 85.525–650 K     | 1000 MPa      | 85.525–369.89 K   | IIR (assigned)              | complete EOS                                             |
| **Isobutane** (`R600a`,`IsoButane`)        | Bücker & Wagner 2006         | `HEOS::IsoButane`         | 113.73–575 K     | 35 MPa        | 113.73–407.817 K  | IIR (assigned)              | low-pressure envelope                                    |
| **R134a** (`HFC134a`)                      | Tillner-Roth & Baehr 1994    | `HEOS::R134a`             | 169.85–455 K     | 70 MPa        | 169.85–373.8 K    | IIR (assigned)              | **wider near-critical sat. cap (373.8 K)**               |
| **R32** (`HFC32`)                          | Tillner-Roth & Yokozeki 1997 | `HEOS::R32`               | 136.34–435 K     | 70 MPa        | 136.34–351.255 K  | IIR (assigned)              | complete EOS                                             |
| **R1234yf** (`HFO1234yf`)                  | Richter et al. 2011          | `HEOS::R1234yf`           | 220–410 K        | 30 MPa        | 220–367.85 K      | IIR (assigned)              | low-pressure envelope                                    |
| **R22** (`HCFC22`)                         | Kamei et al. 1995            | `HEOS::R22`               | 115.73–550 K     | 60 MPa        | 115.73–369.295 K  | IIR (assigned)              | complete EOS                                             |
| **R12** (`CFC12`)                          | Marx et al. 1992             | `HEOS::R12`               | 116.099–525 K    | 200 MPa       | 116.099–385.12 K  | IIR (assigned)              | complete EOS                                             |
| **R143a** (`HFC143a`)                      | Lemmon & Jacobsen 2000       | `HEOS::R143a`             | 161.34–650 K     | 150 MPa       | 161.34–345.857 K  | IIR (assigned)              | complete EOS                                             |
| **R152a** (`HFC152a`)                      | Outcalt & McLinden 1996      | `HEOS::R152a`             | 154.56–500 K     | 58 MPa        | 154.56–386.411 K  | IIR (assigned)              | complete EOS                                             |
| **R1234ze(E)** (`R1234zeE`,`HFO1234ze(E)`) | Thol & Lemmon 2016           | `HEOS::R1234ze(E)`        | 168.62–420 K     | 15 MPa        | 168.62–382.513 K  | IIR (assigned)              | low-pressure envelope                                    |
| **R23** (`HFC23`)                          | Penoncello et al. 2003       | `HEOS::R23`               | 118.02–475 K     | 120 MPa       | 118.02–299.293 K  | IIR (assigned)              | low-T cascade refrigerant                                |

All bands are ≤ 1 % relative vs the listed CoolProp backend. "Reported" vs
"assigned" reference states: an *assigned* datum fixes `h`/`s` at a chosen
anchor (the IIR convention used by the refrigerants sets `h = 200 kJ/kg`,
`s = 1 kJ/(kg·K)` for the saturated liquid at 273.15 K; Water/IF97 assigns
`h = s = 0` at the triple point; Air assigns `h = s = 0` to the saturated
liquid at its normal boiling point, the CoolProp `HEOS::Air` default — which
differs from the Lemmon 2000 publication's tabulated fixed points), whereas a
*reported* datum (Nitrogen, Ammonia) records the model's computed values at a
recognizable anchor rather than zeroing them. In all cases the datum is folded
into the ideal-gas lead constants so native output and fixtures agree with no
offset.

### 8.2 Per-fluid detail

Full per-fluid contracts — EOS term families, ideal-gas reconstruction,
coefficient provenance, exact validity boxes, conditioning notes, and fixture
filenames — are documented in the model source under
`tpmat/+thermoprops/+fluids/` and the validity ranges in
`tpmat/+thermoprops/fluidRegistry.m`.

**Coefficient provenance (framework fluids).** For the multiparameter Helmholtz
framework fluids (Nitrogen and the refrigerants), the EOS coefficients and the
ideal-gas reference datum are transcribed verbatim from the pinned CoolProp
7.2.0 backend's own fluid data (`CP.get_fluid_param_string(...,"JSON")`), so the
native model and the reference fixtures use identical constants and agree to
~1e-5 with no datum offset (owner-accepted policy, 2026-06-16). The journal
citation remains the authoritative scientific basis; CoolProp is the
transcription channel for the exact pinned numbers. Air (Lemmon 2000) instead
transcribes the journal PDF and reconciles molar mass / datum separately.

**CO₂ critical region.** The CO₂ model evaluates the complete Span-Wagner
equation, including its three nonanalytic critical-region terms, so states near
the critical point (304.1282 K, 7.3773 MPa) are supported for every input pair,
and the saturation dome runs up to 304.127 K. Over 543 CoolProp 7.2.0 reference
values, nearly all within 296–316 K and 6.6–10 MPa (single-phase, saturation and inversion
queries, run in MATLAB R2026a), the largest relative difference is 7.5e-9, in
`cp` 1.8 mK above the critical temperature.

Only a sliver around the critical point itself is excluded:
`304.127 K ≤ T ≤ 304.129 K` **and** `7.3771 MPa ≤ P ≤ 7.3775 MPa` raises
`ThermoPropsMAT:OutOfRange` for any query whose resolved state lands inside it.
There `cp` diverges and density is not resolved by `(T,P)` in double precision.

Two things to expect close to the critical point. Properties change very
steeply, so a small difference in `T` or `P` moves `D` and `C` a lot. And within
about 100 Pa of the critical pressure, `cp` can differ from what CoolProp's
`PropsSI("C","T",T,"P",P,...)` prints, because CoolProp 7.2.0 evaluates `cp` there
slightly off its own converged density; re-evaluating CoolProp at that density
(`DmolarT_INPUTS`) removes the difference.

**R134a wider near-critical saturation cap.** The Tillner-Roth-Baehr EOS reduces
on a state offset from its own critical point, so the native Maxwell
construction cleanly separates the two saturated-density roots only up to
~373.91 K. The saturation/two-phase dome guard is set conservatively at 373.8 K;
saturation queries in the thin ~0.4 K sliver above it raise
`ThermoPropsMAT:OutOfRange`. Single-phase forward `(T,P)` is unaffected
throughout the full temperature range.

---

## 9. Error identifiers

All errors use the `ThermoPropsMAT:` prefix and state what is invalid, what is
supported, and (where practical) a corrective action.

| Identifier                            | Trigger                                                        |
| ------------------------------------- | -------------------------------------------------------------- |
| `ThermoPropsMAT:InvalidPropertyKey`   | Key malformed or unrecognized                                  |
| `ThermoPropsMAT:InvalidInputValue`    | Input nonfinite or otherwise invalid                           |
| `ThermoPropsMAT:UnsupportedFluid`     | No native model / registry entry                               |
| `ThermoPropsMAT:UnsupportedInputPair` | Fluid exists but the requested pair is not implemented         |
| `ThermoPropsMAT:OutOfRange`           | Resolved state outside the documented model domain             |
| `ThermoPropsMAT:InvalidUnitSystem`    | Unit system not `"SI"` or `"US"`                               |
| `ThermoPropsMAT:InvalidAction`        | Unknown `PropsConfig` action string                            |
| `ThermoPropsMAT:ConfigReadFailure`    | Configuration cannot be read/interpreted                       |
| `ThermoPropsMAT:NoImplementedModel`   | API path exists but no model is coded (also: `cp` on the dome) |

```matlab
try
    cp = FluidProps("C", "P", 101325, "Q", 0.5, "Water");   % cp on the dome
catch e
    disp(e.identifier)   % ThermoPropsMAT:NoImplementedModel
end
```

---

## 10. Known limitations

Out of scope for Release 1.0:

- **No runtime Python/CoolProp** by design.
- **No mixtures, humid air, or incompressible heat-transfer fluids.** Air is the
  only mixture currently, treated as pseudo-pure (single-phase, no `Q`).
- **No transport properties** (viscosity, thermal conductivity) — their
  correlation bases and USCS conventions are not yet decided.
- **No cycle/process functions** in the shipped library (Rankine, Brayton,
  heat-exchanger, nozzle, pump, turbine). Demonstration *scripts* may live under
  `examples/`, but cycle functions are not part of `tpmat/`.
- **Not a complete CoolProp equivalent** — only the fluids, pairs, and outputs
  documented above are supported, each to ≤ 1 % vs its listed backend.
- **CO₂ critical-point guard** (2 mK by 400 Pa) and **R134a near-critical
  saturation cap** restrict a small region of those surfaces (see §8.2).
- **Ill-conditioned liquid `(T,X)→P`** for `X ∈ {H,S,U}`; prefer `(P,X)` or a
  pair including `D`/`S`.
