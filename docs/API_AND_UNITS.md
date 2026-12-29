# Technical Contract: API, Units, Configuration, and Errors

This file defines the boundary Claude must follow before implementing production code. Changes require owner review.

## 1. Public property-query entry point

### Required function

```matlab
value = FluidProps(outputKey, inputKey1, inputValue1, inputKey2, inputValue2, fluidName)
value = FluidProps(outputKey, inputKey1, inputValue1, inputKey2, inputValue2, fluidName, unitSystem)
```

`FluidProps` is the primary, MATLAB-native entry point. It shares the common
CoolProp high-level 6-argument arrangement, plus an optional 7th argument that
selects the unit system for that call:

```text
FluidProps(Output, Name1, Prop1, Name2, Prop2, FluidName [, UnitSystem])
```

#### Per-call unit system (7th argument)

The optional 7th argument `unitSystem` is `"SI"` (default) or `"US"` and applies
to **that call only**. When omitted, `FluidProps` operates in **SI regardless of
any `PropsConfig("setUnitSystem", ...)` session setting** — each call is explicit
and side-effect-free with respect to unit system. `FluidProps` does **not** read
`PropsConfig`. To honour a session setting, pass it explicitly:

```matlab
h = FluidProps("H", "T", 500, "P", 1.0e6, "Water");                          % SI (default)
h = FluidProps("H", "T", 900, "P", 145,   "Water", "US");                  % degR, psia -> Btu/lbm
h = FluidProps("H", "T", 900, "P", 145,   "Water", PropsConfig("get").unitSystem); % honour session config
```

In the U.S. customary example, `T` is degrees Rankine (degR), `P` is psia, and
returned `H` is Btu/lbm. An invalid `unitSystem` (not `"SI"` or `"US"`) raises
`ThermoPropsMAT:InvalidUnitSystem`.

> **Value rename (2026-06-30):** the U.S. customary
> unit-system value is `"US"` (was `"USCS"`). `"USCS"` is a clean break at the
> call boundary — it now raises `ThermoPropsMAT:InvalidUnitSystem` like any other
> unrecognized value. The one exception is back-compat config reading: a
> `config.json` left holding the legacy `"USCS"` value is accepted and reported
> as `"US"` (no `ConfigReadFailure`); `writeConfig` only ever writes `"US"`, so
> the file self-heals on the next `PropsConfig("setUnitSystem", ...)` call.

`PropsConfig("setUnitSystem", ...)` still exists for session-level configuration
and as the source for the `PropsConfig("get").unitSystem` value a caller may pass
as the 7th argument; it no longer changes `FluidProps` behaviour implicitly.

### `PropsSI` compatibility alias (SI-only)

`PropsSI` is retained as a thin compatibility alias for users familiar with the
CoolProp convention. It accepts the **same 6-argument signature** and forwards to
`FluidProps(..., "SI")`, so it **always operates in SI** and never reads or mutates
the `PropsConfig` session setting:

```matlab
h = PropsSI("H", "T", 500, "P", 1.0e6, "Water");   % always SI in/out
```

The relaxation of the original "primary entry point is `PropsSI`" requirement is
owner-authorized (2026-06-18).

### Public-boundary behavior

- Keys and fluid names shall accept MATLAB string scalars; character-vector normalization may be supported internally.
- Keys shall be case-insensitive after normalization.
- The public entry point shall not expose internal model/backend files.
- A valid but unimplemented query shall fail clearly rather than silently approximate.
- `inputValue1`/`inputValue2` accept a scalar or equal-length column vector; `FluidProps` returns a matching scalar or column vector. `outputKey`, the input keys, and `fluidName` remain scalar. The `PropsSI` alias forwards vector inputs unchanged.

### Multi-property state — `FluidState`

`FluidState` returns every supported property at one state point as a struct, so a
caller reads many properties from a single call rather than one `FluidProps` call
per property:

```matlab
S = FluidState(inputKey1, inputValue1, inputKey2, inputValue2, fluidName)
S = FluidState(inputKey1, inputValue1, inputKey2, inputValue2, fluidName, unitSystem)
```

- The last six arguments occupy the same positions as the last six arguments of
  `FluidProps` (drop the leading `outputKey`). Inputs are scalar.
- The optional trailing `unitSystem` is the same per-call mechanism as `FluidProps`
  (§1, default `"SI"`); the struct values are in the selected unit system.
- Struct fields: `T, P, D, H, S, U, C, Q`. A field is `NaN` where the property is
  undefined for the resolved state — `C` (cp) and `Q` on the two-phase dome, and
  `Q` for a pseudo-pure fluid (Air) that has no single vapor quality.
- Each field equals the corresponding individual `FluidProps` call. Genuine input
  problems (unrecognized key, non-finite value, invalid unit system, unsupported
  fluid, unsupported input pair, out-of-range) raise the same identifiers as
  `FluidProps`; only an undefined-for-phase property is reported as `NaN`.

## 2. Configuration helper

### Required helper function

```matlab
config = PropsConfig("get")
PropsConfig("setUnitSystem", "SI")
PropsConfig("setUnitSystem", "US")
PropsConfig("reset")
PropsConfig("setCache", true)      % enable memoization (default ON since 2026-06-30)
PropsConfig("setCache", false)     % disable memoization
enabled = PropsConfig("getCache")  % current flag (logical)
PropsConfig("clearCache")          % empty the result cache, keep the flag
```

`PropsConfig` controls user preferences; it does not calculate fluid properties and therefore does not create a second property-query interface.

### Persistence behavior

Proposed location:

```matlab
configPath = fullfile(prefdir, "ThermoPropsMAT", "config.json");
```

Proposed JSON content:

```json
{
  "schemaVersion": 1,
  "unitSystem": "SI",
  "cacheEnabled": true
}
```

Behavior:
- Missing config file: use default `"SI"` and `cacheEnabled = true`; write the file only when explicitly configured or otherwise intentionally initialized.
- Valid config file: load and cache the parsed struct.
- Invalid or unreadable config: throw `ThermoPropsMAT:ConfigReadFailure` with repair/reset guidance.
- `PropsConfig("reset")`: restore default SI behavior, clear persistent cached configuration, and empty the result cache.
- A MATLAB `persistent` variable may cache config in a session, but JSON provides cross-session persistence.
- **Read-only `prefdir` (portability note):** property *queries* (`FluidProps`/`PropsSI`/`FluidState`) never require write access to `prefdir` — a missing `config.json` falls back to the SI default with no file written. Only an explicit `PropsConfig` setter (`setUnitSystem`, `setCache`, `reset`) writes to disk, so the library works on a read-only `prefdir` as long as the caller does not invoke a setter.

### Memoization cache

A fixed-capacity LRU cache (`thermoprops.cache`, 256 entries) memoizes
repeated identical property lookups for iterative callers (e.g. a cycle
solver re-evaluating one operating point). **Default ON since 2026-06-30**
(it originally shipped opt-in/default-off; the owner switched the
default after release-prep review).

- Disabled via `PropsConfig("setCache", false)`; the `cacheEnabled` flag
  persists in `config.json`. A disabled cache is checked only by a single
  session-cached config read per dispatch, so it adds no measurable overhead.
- The cache key is the SI-boundary query tuple — `outputKey`, `fluidName`, both
  input keys, and both input values **after** conversion to SI — so SI and USCS
  calls to the same physical state share one slot, and a hit returns a value
  bit-identical to the cold call. (`outputKey` is part of the key so different
  outputs at one state do not collide.)
- The cache holds only successfully computed results; queries that raise an
  error cache nothing.
- The cache is emptied on `PropsConfig("setUnitSystem", ...)`,
  `PropsConfig("reset")`, and `PropsConfig("clearCache")`.
- Implementation uses base-MATLAB `persistent` storage only (no
  `containers.Map`/`dictionary`); R2019b compatible.

## 3. Internal unit convention

All model calculations, model validity checks, and reference fixture numeric values use SI units.

```text
Configured external/user units
  -> input conversion to SI
  -> native model evaluation in SI
  -> output conversion from SI
  -> configured external/user units
```

Model modules must never embed user unit-mode logic. Models accept SI and return SI.

## 4. Initial key and unit table

| Key | Meaning | SI internal/user unit in SI mode | USCS user-boundary unit | Notes |
|---|---|---:|---:|---|
| `T` | Absolute temperature | K | degR | Multiply/divide by 1.8 only; no offset. Model uses K. |
| `P` | Absolute pressure | Pa | psia | Do not treat `P` as gauge pressure |
| `D` | Mass density | kg/m^3 | lbm/ft^3 | Mass density only |
| `H` | Specific enthalpy | J/kg | Btu/lbm | Reference state follows documented model |
| `S` | Specific entropy | J/(kg*K) | Btu/(lbm*degR) | Reference state follows documented model |
| `U` | Specific internal energy | J/kg | Btu/lbm | Reference state follows documented model |
| `C` / `CPMASS` | Isobaric specific heat | J/(kg*K) | Btu/(lbm*degR) | Both short (`C`) and long (`CPMASS`) aliases accepted; see §4a |
| `Q` | Vapor quality | 1 | 1 | Only when model supports it |

Transport keys such as viscosity and thermal conductivity are excluded from the first unit contract until their native correlation bases and accepted USCS conventions are approved.

## 4a. Property key alias policy

Both short and long key aliases are accepted at the public boundary for all keys that have them. The conversion and dispatch layer normalizes all aliases to a canonical internal key before processing.

| Canonical key | Accepted aliases | Notes |
|---|---|---|
| `T` | `T` | No long alias |
| `P` | `P` | No long alias |
| `D` | `D`, `DMASS` | `DMASS` is the CoolProp long form |
| `H` | `H`, `HMASS` | `HMASS` is the CoolProp long form |
| `S` | `S`, `SMASS` | `SMASS` is the CoolProp long form |
| `U` | `U`, `UMASS` | `UMASS` is the CoolProp long form |
| `C` | `C`, `CPMASS` | Both aliases fully supported |
| `Q` | `Q` | No long alias |

Rules:
- All key matching is case-insensitive after normalization.
- Aliases must be documented in code (inline comment on the alias table) and in this file.
- An unrecognized alias throws `ThermoPropsMAT:InvalidPropertyKey` with the list of accepted keys/aliases.
- Adding a new alias requires updating the canonical alias table, this documentation, and the corresponding test.

## 4b. Vapor quality `Q` as an output — two-phase `(H,P)` (Water/IF97)

`Q` is accepted both as an input (with `P`, on the saturation curve) and, for
Water/IF97, as an **output** computed from the enthalpy–pressure pair `(H,P)`:

```matlab
Q = PropsSI("Q", "H", 1.5e6, "P", 101325, "Water");   % SI: H in J/kg, P in Pa
```

Definition and contract:

- **Quality from enthalpy.** Inside the two-phase dome, quality is fixed by
  enthalpy at the given pressure: `Q = (H − h_f) / (h_g − h_f)`, where `h_f` and
  `h_g` are the saturated-liquid and saturated-vapor enthalpies at `P`. The
  result is clamped to `[0,1]`. `(T,P)` cannot return a mixture quality — inside
  the dome `P = psat(T)`, so `T` and `P` are not independent — which is why
  `(H,P)` is the supported pair.
- **Single-phase states return `NaN`** (no exception). When the `(H,P)` point
  lies outside the saturation dome (compressed liquid or superheated vapor), the
  call returns `NaN`, so vectorized/sweeping callers can test `isnan(Q)` without
  `try`/`catch`. `NaN` is used deliberately instead of a numeric sentinel
  (e.g. `-1`) because it cannot be mistaken for a valid quality.
- **Two-phase detection.** Saturated endpoints are computed over the **full
  saturation line** (triple point to critical point — see §4e). When `(H,P)`
  resolves to a single-phase state instead, the `Q` output is `NaN` (see above).
  Inputs with no resolvable state raise `ThermoPropsMAT:OutOfRange`.
- **Output scope of `(H,P)`.** `(H,P)` (and the other anchored pairs) return
  **any** supported output, not just `Q` — see §4c.

## 4c. Single-phase input-pair inversion (Water/IF97)

`PropsSI` accepts input pairs with **one anchor** (`T` or `P`) plus **one
constraint property** in `{D,H,S,U}`, and returns any supported output:

```
(P,H) (P,S) (P,U) (P,D)    solve T at fixed P
(T,D) (T,H) (T,S) (T,U)    solve P at fixed T
```

```matlab
T = PropsSI("T", "P", 1.0e6, "H", 2.8e6, "Water");   % superheated steam T(P,H)
D = PropsSI("D", "T", 700,   "S", 6.0e3, "Water");   % density from (T,S)
P = PropsSI("P", "T", 300,   "H", 1.13e5, "Water");  % compressed-liquid pressure
```

Method and contract:

- **Numerical inversion of the verified forward model.** The state is recovered
  by a bracketed 1-D root find (`fzero`, base MATLAB) over the validated
  `(T,P) → property` evaluator — no separate IAPWS *backward-equation* releases
  are transcribed. The free variable is split into liquid / vapor branches at
  the saturation boundary so each search interval is monotonic in the
  constraint.
- **Phase resolution.** At **fixed P** the dome is a clean gap in the
  constraint, so the state is classified against the saturated endpoints first
  (this also avoids the metastable Region-3 continuation). At **fixed T** the
  compressed liquid overlaps the dome in `H` (liquid `H` rises above `h_f` with
  pressure), so the single-phase liquid branch is tried first; this makes
  `(T,H)→P` (and `(T,S)`, `(T,U)`, `(T,D)`) recover the compressed-liquid
  pressure to within `1%` rather than collapsing onto `psat`.
- **Automatic two-phase handoff.** If the constraint lies inside the saturation
  dome, the output is the saturated-mixture value and `Q` is available (§4b).
  `cp` (`C`) is undefined on the dome and raises
  `ThermoPropsMAT:NoImplementedModel`. A single-phase result with `Q` requested
  returns `NaN`.
- **Degenerate / out-of-domain inputs.** If no state can be bracketed
  (inconsistent inputs or the immediate near-critical point) the call raises
  `ThermoPropsMAT:OutOfRange` rather than silently extrapolating.

Validation: the approved CoolProp `"IF97::Water"` single-phase fixtures are
inverted (recover `T` from `(P,X)` and `P` from `(T,X)` within 1%); round-trip
self-consistency on the forward model recovers the anchor to `1e-6`.

## 4d. Two-unknown input-pair inversion (Water/IF97, Phase 2)

`PropsSI` also accepts pairs where **both** inputs are constraints in
`{D,H,S,U}` (neither `T` nor `P` given): `(H,S) (D,H) (D,S) (D,U) (U,S)`.

```matlab
T = PropsSI("T", "H", 2.95e6, "S", 6.5e3, "Water");   % T(H,S)
P = PropsSI("P", "D", 5.0,    "H", 2.9e6, "Water");   % P(D,H)
```

- **Nested 1-D solve.** Pressure is the outer variable; for each trial `P` the
  full state is recovered from the inner anchored solve `(P, key1)` (§4c,
  including its two-phase handoff), and the second constraint `key2` is driven
  to its target. This reuses the verified forward model and the robust 1-D
  machinery — no 2-D Newton or backward equations.
- **Two-phase aware.** A pair whose solution lies in the dome returns the
  saturated-mixture state (and quality); cross-phase `(D,H)` etc. behave like
  CoolProp.
- **Degenerate pair `(H,U)`.** `H` and `U` are near-collinear for liquids
  (`U = H − Pv`, with `Pv` small), so `(H,U)` does **not** uniquely fix the
  state. It is accepted but its result is not guaranteed unique; prefer a pair
  that includes `D` or `S`.
- **Out of scope / inconsistent.** No bracketed solution raises
  `ThermoPropsMAT:OutOfRange`. Pairs mixing `Q` with a non-`T`/`P` key
  (e.g. `(H,Q)`) raise `ThermoPropsMAT:UnsupportedInputPair`.

## 4e. Saturation-line coverage (Water/IF97)

Saturation-defined queries — `(P,Q)`, `(T,Q)`, and the two-phase handoff of the
inversion paths — are supported over the **entire saturation line**, from the
triple point to the critical point:

`273.16 K ≤ Tsat ≤ 647.096 K`,  `611.657 Pa ≤ Psat ≤ 22.064 MPa`.

- Below `623.15 K` the saturated-liquid and saturated-vapor endpoints come from
  Regions 1 and 2; above `623.15 K` (up to `Tc`) they are the two density roots
  of the Region 3 equation of state at `psat(T)` (Eq. 30) — the van der Waals
  loop's smallest and largest density roots. Saturated densities match CoolProp
  `"IF97::Water"` within `1%` up to `645 K`.
- Both `(P,Q)` and `(T,Q)` anchorings are accepted and describe the same curve.
- States at or above the critical point, and the immediate near-critical region
  where the two density roots cannot be separated, raise
  `ThermoPropsMAT:OutOfRange`.

## 4f. Air — Lemmon-2000 pseudo-pure Helmholtz EOS

`"Air"` (alias `"R729"`) is implemented as a data-driven multiparameter
Helmholtz-energy EOS (`thermoprops.helmholtz` engine + coefficient data in
`thermoprops.fluids.airData`), basis: Lemmon, Jacobsen, Penoncello & Friend
(2000), J. Phys. Chem. Ref. Data 29(3), 331–385.

- **Input pairs:** `(T,P)` forward; anchored pairs (`T` or `P` plus one of
  `{D,H,S,U}`); two-unknown pairs from `{D,H,S,U}` — the latter two via the
  fluid-agnostic inversion layer (§4g). Either key order.
- **Outputs:** `D, H, S, U, C` (plus trivial `T`/`P` pass-through).
- **Validity (full publication range):** `60 K ≤ T ≤ 2000 K`,
  `0 < P ≤ 2000 MPa`, fluid side of the freezing line (publication Eq. (8)).
- **Pseudo-pure scope — single-phase only.** Air is a mixture treated as a
  pseudo-pure fluid with distinct bubble and dew curves (temperature glide);
  a single saturation line and a vapor quality are **not defined**. States
  between the bubble/dew ancillary curves (publication Eqs. (1)–(3)) raise
  `ThermoPropsMAT:OutOfRange`; any query involving `Q` raises
  `ThermoPropsMAT:UnsupportedInputPair`.
- **Reference backend:** CoolProp `"HEOS::Air"` (CoolProp 7.2.0), fixture
  `tests/fixtures/air_lemmon2000_reference.json`, ≤ 1 % band. Molar mass at
  the mass-basis boundary is the CoolProp 7.2.0 value (28.96546 g/mol) by
  owner directive (2026-06-11) so native output tracks the validation
  backend (~1e-5 agreement); the publication's own value (28.9586 g/mol) is
  recorded in `airData` for traceability. The molar EOS itself is the
  verbatim publication transcription.

## 4g. Fluid-agnostic input-pair inversion layer

`thermoprops.inversion.solvePair` generalizes the anchored 1-D and two-unknown
2-D inversion machinery proven inside Water/IF97 (§4c/§4d) so that no future
fluid module re-implements it. A fluid module hands the layer a spec
containing its verified forward `(T,P) → properties` evaluator, its validity
box, and (where the fluid has one) a phase-split interface that marks the
two-phase exclusion interval; the layer recovers the state by bracketed
`fzero` root finding (base MATLAB) over that forward evaluator.

- **Scope: single-phase states only.** The layer never constructs two-phase
  mixture states; a constraint value that falls inside a fluid's two-phase
  region finds no single-phase root and raises `ThermoPropsMAT:OutOfRange`.
  The generic saturation/two-phase handoff (quality output, `(P,Q)`/`(T,Q)`)
  is provided by the full-dome framework fluids (§4h onward).
- **Branch conventions match §4c:** at fixed `T` the liquid branch (above the
  bubble/saturation pressure) is searched first, so e.g. `(T,H)` resolves to
  the compressed-liquid pressure where liquid and gas values could both
  match; otherwise the first bracketed root scanning the interval upward is
  taken. Dense-fluid `H` falls and then rises with pressure at fixed `T`, so
  `(T,H)` can match two pressures; one of them is returned.
- **Pairs without `T` or `P` are solved along lines of constant density.** At
  fixed `D`, each of `P`, `H`, `S` and `U` rises with `T` in the single-phase
  region, so a pair that includes `D` has one root and a 1-D solve finds it.
  `(H,S)`, `(S,U)` and `(H,U)` scan density instead of pressure, with grid
  points on the saturation curve so that narrow single-phase ranges are not
  stepped over. A fluid opts in by adding `isochore` and `DGrid` to its spec;
  without them the nested solve of §4d is used. `(H,U)` is accepted but
  near-collinear (degenerate) — prefer a pair including `D` or `S`.
- **First consumer: Air** — all 8 anchored pairs and the 5 two-unknown pairs,
  single-phase only; any `Q` involvement still raises
  `ThermoPropsMAT:UnsupportedInputPair` (§4f). Validation: the approved
  `"HEOS::Air"` fixtures are inverted (recover `T` from `(P,X)` and `P` from
  `(T,X)` within the 1 % band) plus native round-trip self-consistency to
  `1e-6` (`tests/tAirInversion.m`).
- **Water/IF97 is unchanged.** Its internal inversion copy (with the
  IF97-specific dome handoff) remains in `WaterIF97.m`; consolidating it onto
  this layer is a separate owner decision.

## 4h. Nitrogen — Span-2000 pure-fluid Helmholtz EOS

`"Nitrogen"` (aliases `"N2"`, `"R728"`) is implemented as a multiparameter
Helmholtz-energy EOS (`thermoprops.helmholtz` engine + coefficient data in
`thermoprops.fluids.nitrogenData`), basis: Span, Lemmon, Jacobsen, Wagner &
Yokozeki (2000), J. Phys. Chem. Ref. Data 29(6), 1361–1433.  It is the first
**full-dome framework fluid**: a true (pure-component) saturation line, so
unlike pseudo-pure Air it supports vapor quality and two-phase mixtures.

- **New engine pieces (reusable by all later pure fluids):**
  - **Gaussian residual terms** added to `thermoprops.helmholtz.alphaRDerivs`
    (`N δ^d τ^t exp(−η(δ−ε)² − β(τ−γ)²)`); guarded by a `gauss` substruct so
    Air (no Gaussian terms) is unaffected.
  - **EOS-consistent saturation solve** `thermoprops.helmholtz.saturationT`
    (Maxwell criterion: equal pressure and equal Gibbs energy of the two
    phases), seeded by `thermoprops.helmholtz.satAncillaries`.  Returns
    `psat(T)`, `ρ′`, `ρ″` from the equation of state itself, not from an
    ancillary fit.
  - **Phase-aware density** `thermoprops.helmholtz.densityTPsat` selects the
    liquid/vapor root by comparing `P` to `psat(T)`.
- **Input pairs:** `(T,P)` forward; `(P,Q)`/`(T,Q)` saturation & two-phase
  mixtures; anchored pairs (`T` or `P` plus one of `{D,H,S,U}`); two-unknown
  pairs from `{D,H,S,U}`.  Either key order.
- **Outputs:** `D, H, S, U, C` (single-phase) plus `Q`, and `T`/`P`
  pass-through.  `C` (cp) is undefined on the two-phase dome →
  `ThermoPropsMAT:NoImplementedModel`.
- **Two-phase handoff** is applied for the **P-anchor** only: at fixed `P` the
  dome is a clean gap in the constraint, so `(P,X)` with `X` inside `[X_f,X_g]`
  returns the saturated mixture and quality.  At fixed `T` the compressed
  liquid overlaps the dome in `H`/`U` (the §4c lesson), so `(T,X)` resolves to
  the single-phase liquid branch first; genuine two-phase `(T,X)` states are
  reached via explicit `(T,Q)`.  A single-phase `Q` request returns `NaN`.
- **Saturation coverage:** triple point to critical point,
  `63.151 K ≤ Tsat < 126.192 K`.  At/above the critical point and the
  immediate near-critical region (where the two density roots merge) →
  `ThermoPropsMAT:OutOfRange`.
- **Validity (Span-2000 publication range):** `63.151 K ≤ T ≤ 2000 K`,
  `0 < P ≤ 2200 MPa`, fluid side of the melting line (solid region →
  `OutOfRange`).
- **Conditioning note:** liquid `(T,X)→P` for `X ∈ {H,S,U}` is ill-conditioned
  (the property is nearly pressure-independent in the compressed liquid), as
  documented for Water (§4c) and Air (§4g); the well-conditioned `(P,X)→T`
  direction is the one pinned to 1 % against fixtures.
- **Reference backend:** CoolProp `"HEOS::Nitrogen"` (CoolProp 7.2.0), fixture
  `tests/fixtures/nitrogen_span2000_reference.json`, ≤ 1 % band.
- **Coefficient provenance (owner-accepted 2026-06-16).** For the
  multiparameter Helmholtz **framework fluids** (Nitrogen and the later
  refrigerants), the EOS coefficients *and* the ideal-gas reference datum are
  transcribed from the **pinned CoolProp backend's own fluid data**
  (`CP.get_fluid_param_string("<fluid>","JSON")`), not re-keyed from the
  journal PDF.  Because the native model and the reference fixtures then use
  identical constants, native output agrees with the fixtures to ~1e-5 with no
  datum offset.  This is the accepted policy going forward and **intentionally
  differs from the Air precedent** (§4f, which transcribed the journal PDF
  and reconciled molar mass / datum separately, then validated against
  independent paper-table anchors).  The journal citation remains the
  authoritative *scientific* basis; CoolProp's data is the transcription
  *channel* for the exact pinned numbers.

## 4i. Carbon dioxide — Span-Wagner-1996 pure-fluid Helmholtz EOS

`"CarbonDioxide"` (aliases `"CO2"`, `"R744"`) is implemented as a
multiparameter Helmholtz-energy EOS (`thermoprops.helmholtz` engine +
coefficient data in `thermoprops.fluids.co2Data`), basis: Span & Wagner
(1996), J. Phys. Chem. Ref. Data 25(6), 1509–1596.  Like Nitrogen it is a
full-dome framework fluid (true saturation line, vapor quality, two-phase
mixtures).

- **Complete EOS.** All 42 residual terms are evaluated, including the three
  nonanalytic critical-region terms (`data.residual.nonAnalytic`, evaluated by
  `thermoprops.helmholtz.alphaRDerivs`). The critical region is in scope.
- **Critical-point guard.** A rectangle around the critical point itself,
  `304.127 K ≤ T ≤ 304.129 K` **and** `7.3771 MPa ≤ P ≤ 7.3775 MPa`, raises
  `ThermoPropsMAT:OutOfRange` for **all** queries whose resolved state lands
  inside it (forward `(T,P)`, saturation, and inversions).  `cp` diverges there
  and `(T,P)` does not resolve density in double precision.
- **Input pairs:** `(T,P)` forward; `(P,Q)`/`(T,Q)` saturation & two-phase
  mixtures; anchored pairs (`T` or `P` plus one of `{D,H,S,U}`) with P-anchor
  two-phase handoff and `Q` output; two-unknown pairs from `{D,H,S,U}`
  (single-phase scope).  Either key order.
- **Outputs:** `D, H, S, U, C` (single-phase) plus `Q`, and `T`/`P`
  pass-through.  `C` (cp) is undefined on the two-phase dome →
  `ThermoPropsMAT:NoImplementedModel`.
- **Saturation coverage:** `216.592 K ≤ Tsat < 304.127 K`, i.e. the triple
  point to 1.2 mK below `Tc = 304.1282 K`.  Sublimation (`T <` triple point) is
  out of scope.
- **Validity (Span-Wagner / CoolProp range):** `216.592 K ≤ T ≤ 2000 K`,
  `0 < P ≤ 800 MPa`, fluid side of the melting line (CO₂
  `polynomial_in_Theta` melting curve; solid region → `OutOfRange`).  Note the
  CO₂ solid region is reachable within the box (e.g. 300 K / 800 MPa is solid,
  `p_melt ≈ 548 MPa`), unlike the cryogenic fluids.
- **Conditioning note:** liquid `(T,X)→P` for `X ∈ {H,S,U}` is ill-conditioned
  (property nearly pressure-independent in the compressed liquid), as
  documented for Water (§4c), Air (§4g) and Nitrogen (§4h); the
  well-conditioned `(P,X)→T` direction is the one pinned to 1 % against
  fixtures.
- **Reference state:** IIR — a genuine *assigned* datum (unlike Nitrogen's
  reported values): `h = 200 kJ/kg` and `s = 1 kJ/(kg·K)` for the saturated
  liquid at 273.15 K.  This is the CoolProp `"HEOS::CarbonDioxide"` default
  datum, folded into the ideal-gas lead constants `a1,a2`, so native output and
  fixtures agree with no offset.
- **Coefficient provenance:** the framework-fluid policy (§4h, owner-accepted
  2026-06-16) — EOS coefficients and the ideal-gas datum are transcribed from
  the pinned CoolProp 7.2.0 `"HEOS::CarbonDioxide"` data
  (`CP.get_fluid_param_string`).
- **Reference backend:** CoolProp `"HEOS::CarbonDioxide"` (CoolProp 7.2.0),
  fixture `tests/fixtures/co2_spanwagner1996_reference.json` (140 cases, ≤ 1 %
  band) and `tests/fixtures/co2_criticalregion_reference.json` (543
  cases: 296–316 K, 6.6–10 MPa, the top of the dome, and four states just
  outside; held to 1e-6).

## 4j. Ammonia — Gao-2020 pure-fluid Helmholtz EOS

`"Ammonia"` (aliases `"NH3"`, `"R717"`) is implemented as a multiparameter
Helmholtz-energy EOS (`thermoprops.helmholtz` engine + coefficient data in
`thermoprops.fluids.ammoniaData`, evaluated through the shared full-dome driver
`thermoprops.fluids.frameworkFluid`), basis: Gao, Wu, Bell, Harvey & Lemmon
(2020), J. Phys. Chem. Ref. Data (CoolProp BibTeX `Gao-JPCRD-2020`).  Like
Nitrogen and CO₂ it is a full-dome framework fluid (true saturation line, vapor
quality, two-phase mixtures).

- **First user of the GaoB residual term family.** The pinned
  CoolProp EOS carries two `ResidualHelmholtzGaoB` terms alongside the
  power/exponential and Gaussian families.  All three families are evaluated, so
  the EOS is **complete** — unlike CO₂ there is **no omitted-term exclusion
  band**, and native output tracks CoolProp `"HEOS::Ammonia"` across the whole
  surface (including the near-critical cp ridge) to ~1e-5.
- **No melting line.** CoolProp 7.2.0 `"HEOS::Ammonia"` declares no melting
  line, so no solid-region guard is applied (the driver's melting guard is
  skipped when a fluid declares no `melt` data); the validity envelope still
  bounds the box.
- **Input pairs:** `(T,P)` forward; `(P,Q)`/`(T,Q)` saturation & two-phase
  mixtures; anchored pairs (`T` or `P` plus one of `{D,H,S,U}`) with P-anchor
  two-phase handoff and `Q` output; two-unknown pairs from `{D,H,S,U}`
  (single-phase scope).  Either key order.
- **Outputs:** `D, H, S, U, C` (single-phase) plus `Q`, and `T`/`P`
  pass-through.  `C` (cp) is undefined on the two-phase dome →
  `ThermoPropsMAT:NoImplementedModel`.
- **Saturation coverage:** triple point to critical point,
  `195.495 K ≤ Tsat < 405.56 K`.  At/above the critical point and the immediate
  near-critical region (merged density roots) → `ThermoPropsMAT:OutOfRange`.
- **Validity (Gao 2020 / CoolProp range):** `195.495 K ≤ T ≤ 725 K`,
  `0 < P ≤ 1000 MPa`.
- **Conditioning note:** liquid `(T,X)→P` for `X ∈ {H,S,U}` is ill-conditioned
  (property nearly pressure-independent in the compressed liquid), as documented
  for Water (§4c), Air (§4g), Nitrogen (§4h) and CO₂ (§4i); the well-conditioned
  `(P,X)→T` direction is the one pinned to 1 % against fixtures.
- **Reference state:** CoolProp `"HEOS::Ammonia"` default datum, encoded in the
  ideal-gas lead constants `a1,a2` (no EnthalpyEntropyOffset; not IIR).  The
  datum is abstract — the `assigned*` fields are **REPORTED** values at the
  saturated liquid at 273.15 K (see §6a "reported vs. assigned"), as for
  Nitrogen.  Native output and fixtures agree with no offset.
- **Coefficient provenance:** the framework-fluid policy (§4h, owner-accepted
  2026-06-16) — EOS coefficients and the ideal-gas datum transcribed verbatim
  from the pinned CoolProp 7.2.0 `"HEOS::Ammonia"` data
  (`CP.get_fluid_param_string`).
- **Reference backend:** CoolProp `"HEOS::Ammonia"` (CoolProp 7.2.0), fixture
  `tests/fixtures/ammonia_gao2020_reference.json` (145 cases), ≤ 1 % band.

## 4k. Propane — Lemmon-2009 pure-fluid Helmholtz EOS

`"Propane"` (aliases `"R290"`, `"C3H8"`) is implemented as a multiparameter
Helmholtz-energy EOS (`thermoprops.helmholtz` engine + coefficient data in
`thermoprops.fluids.propaneData`, evaluated through the shared full-dome driver
`thermoprops.fluids.frameworkFluid`), basis: Lemmon, McLinden & Wagner (2009),
J. Chem. Eng. Data 54(12), 3141–3180.  Like Nitrogen, CO₂ and Ammonia it is a
full-dome framework fluid (true saturation line, vapor quality, two-phase
mixtures), and it is the first data-only refrigerant added on the shared
driver.

- **Complete EOS — no exclusion band.** The residual uses only
  power/exponential and Gaussian term families (no GaoB, no nonanalytic
  critical-region terms), both already supported by the engine, so the EOS is
  evaluated **complete**.  Unlike CO₂ there is **no near-critical exclusion
  band**, and native output tracks CoolProp `"HEOS::n-Propane"` across the whole
  surface (including the near-critical cp ridge) to ~1e-5.
- **No melting line.** CoolProp 7.2.0 `"HEOS::n-Propane"` declares no melting
  line in its fluid JSON, so no solid-region guard is applied (the driver's
  melting guard is skipped when a fluid declares no `melt` data); the validity
  envelope still bounds the box.
- **Input pairs:** `(T,P)` forward; `(P,Q)`/`(T,Q)` saturation & two-phase
  mixtures over the full saturation line; anchored pairs (`T` or `P` plus one of
  `{D,H,S,U}`) with P-anchor two-phase handoff and `Q` output; two-unknown pairs
  from `{D,H,S,U}` (single-phase scope).  Either key order.
- **Outputs:** `D, H, S, U, C` (single-phase) plus `Q`, and `T`/`P`
  pass-through.  `C` (cp) is undefined on the two-phase dome →
  `ThermoPropsMAT:NoImplementedModel`.
- **Saturation coverage:** triple point to critical point,
  `85.525 K ≤ Tsat < 369.89 K`.  At/above the critical point and the immediate
  near-critical region (merged density roots) → `ThermoPropsMAT:OutOfRange`.
- **Validity (Lemmon 2009 / CoolProp range):** `85.525 K ≤ T ≤ 650 K`,
  `0 < P ≤ 1000 MPa`.
- **Conditioning note:** liquid `(T,X)→P` for `X ∈ {H,S,U}` is ill-conditioned
  (property nearly pressure-independent in the compressed liquid), and the dense
  supercritical region is likewise loosely determined in this direction, as
  documented for Water (§4c), Air (§4g), Nitrogen (§4h), CO₂ (§4i) and Ammonia
  (§4j); the well-conditioned `(P,X)→T` direction is the one pinned to 1 %
  against fixtures.
- **Reference state:** IIR — a genuine *assigned* datum (like CO₂):
  `h = 200 kJ/kg` and `s = 1 kJ/(kg·K)` for the saturated liquid at 273.15 K.
  This is the CoolProp `"HEOS::n-Propane"` default datum, folded into the
  ideal-gas lead constants `a1,a2`, so native output and fixtures agree with no
  offset.
- **Coefficient provenance:** the framework-fluid policy (§4h, owner-accepted
  2026-06-16) — EOS coefficients and the ideal-gas datum transcribed verbatim
  from the pinned CoolProp 7.2.0 `"HEOS::n-Propane"` data
  (`CP.get_fluid_param_string`).
- **Reference backend:** CoolProp `"HEOS::n-Propane"` (CoolProp 7.2.0), fixture
  `tests/fixtures/propane_lemmon2009_reference.json` (145 cases), ≤ 1 % band.

## 4l. Isobutane — Bücker-Wagner-2006 pure-fluid Helmholtz EOS

`"Isobutane"` (aliases `"R600a"`, `"IsoButane"`) is implemented as a
multiparameter Helmholtz-energy EOS (`thermoprops.helmholtz` engine +
coefficient data in `thermoprops.fluids.isobutaneData`, evaluated through the
shared full-dome driver `thermoprops.fluids.frameworkFluid`), basis: Bücker &
Wagner (2006), J. Phys. Chem. Ref. Data 35(2), 929–1019.  Like Propane it is a
full-dome framework fluid (true saturation line, vapor quality, two-phase
mixtures) added as a data-only refrigerant on the shared driver.

- **Complete EOS — no exclusion band.** The residual uses only
  power/exponential (23 terms) and Gaussian (2 terms) families (no GaoB, no
  nonanalytic critical-region terms), both already supported by the engine, so
  the EOS is evaluated **complete**.  Unlike CO₂ there is **no near-critical
  exclusion band**, and native output tracks CoolProp `"HEOS::IsoButane"` across
  the whole surface (including the near-critical cp ridge) to ~1e-8.
- **No melting line.** CoolProp 7.2.0 `"HEOS::IsoButane"` declares no melting
  line in its fluid JSON, so no solid-region guard is applied (the driver's
  melting guard is skipped when a fluid declares no `melt` data); the validity
  envelope still bounds the box.
- **Input pairs:** `(T,P)` forward; `(P,Q)`/`(T,Q)` saturation & two-phase
  mixtures over the full saturation line; anchored pairs (`T` or `P` plus one of
  `{D,H,S,U}`) with P-anchor two-phase handoff and `Q` output; two-unknown pairs
  from `{D,H,S,U}` (single-phase scope).  Either key order.
- **Outputs:** `D, H, S, U, C` (single-phase) plus `Q`, and `T`/`P`
  pass-through.  `C` (cp) is undefined on the two-phase dome →
  `ThermoPropsMAT:NoImplementedModel`.
- **Saturation coverage:** triple point to critical point,
  `113.73 K ≤ Tsat < 407.817 K`.  At/above the critical point and the immediate
  near-critical region (merged density roots) → `ThermoPropsMAT:OutOfRange`.
- **Validity (Bücker-Wagner 2006 / CoolProp range):** `113.73 K ≤ T ≤ 575 K`,
  `0 < P ≤ 35 MPa`.  Note the pinned envelope is lower-pressure than the other
  framework fluids (Tc = 407.817 K, pc = 3.629 MPa).
- **Conditioning note:** liquid `(T,X)→P` for `X ∈ {H,S,U}` is ill-conditioned
  (property nearly pressure-independent in the compressed liquid), and the dense
  supercritical region is likewise loosely determined in this direction, as
  documented for Water (§4c), Air (§4g), Nitrogen (§4h), CO₂ (§4i), Ammonia
  (§4j) and Propane (§4k); the well-conditioned `(P,X)→T` direction is the one
  pinned to 1 % against fixtures.
- **Reference state:** IIR — a genuine *assigned* datum (like CO₂/Propane):
  `h = 200 kJ/kg` and `s = 1 kJ/(kg·K)` for the saturated liquid at 273.15 K.
  This is the CoolProp `"HEOS::IsoButane"` default datum, carried by an
  `IdealGasHelmholtzEnthalpyEntropyOffset` term that is folded into the
  ideal-gas lead constants `a1,a2`, so native output and fixtures agree with no
  offset.
- **Coefficient provenance:** the framework-fluid policy (§4h, owner-accepted
  2026-06-16) — EOS coefficients and the ideal-gas datum (including the folded
  enthalpy/entropy offset) transcribed verbatim from the pinned CoolProp 7.2.0
  `"HEOS::IsoButane"` data (`CP.get_fluid_param_string`).
- **Reference backend:** CoolProp `"HEOS::IsoButane"` (CoolProp 7.2.0), fixture
  `tests/fixtures/isobutane_buckerwagner2006_reference.json` (145 cases),
  ≤ 1 % band.

## 4m. R134a — Tillner-Roth-Baehr-1994 pure-fluid Helmholtz EOS

`"R134a"` (alias `"HFC134a"`) is implemented as a multiparameter
Helmholtz-energy EOS (`thermoprops.helmholtz` engine + coefficient data in
`thermoprops.fluids.r134aData`, evaluated through the shared full-dome driver
`thermoprops.fluids.frameworkFluid`), basis: Tillner-Roth & Baehr (1994),
J. Phys. Chem. Ref. Data 23(5), 657–729.  Like the other refrigerants it is a
full-dome framework fluid (true saturation line, vapor quality, two-phase
mixtures), added as a data-only refrigerant on the shared driver.

- **Complete EOS — no exclusion band.** The residual uses only
  power/exponential terms (21 terms; no Gaussian, no GaoB, no nonanalytic
  critical-region terms), all supported by the engine, so the EOS is evaluated
  **complete**.  Unlike CO₂ there is **no near-critical exclusion band**, and
  native output tracks CoolProp `"HEOS::R134a"` across the whole surface
  (including the near-critical cp ridge) to ~1e-5.
- **Ideal-gas form note.** Unlike the other framework fluids (Planck-Einstein
  ideal-gas terms), the pinned R134a `alpha0` carries `IdealGasHelmholtzPower`
  terms (`N·τ^t`, fractional `t`) in addition to the Lead and LogTau terms.
  These are folded into the engine's generic `alpha0` power family
  (`ideal.polyN`/`ideal.polyT`), so **no engine change is required**; the
  ideal-gas reconstruction was verified against CoolProp's low-level `alpha0()`
  to ~1e-16.
- **No melting line.** CoolProp 7.2.0 `"HEOS::R134a"` declares no melting line
  in its fluid JSON, so no solid-region guard is applied (the driver's melting
  guard is skipped when a fluid declares no `melt` data); the validity envelope
  still bounds the box.
- **Input pairs:** `(T,P)` forward; `(P,Q)`/`(T,Q)` saturation & two-phase
  mixtures over the full saturation line; anchored pairs (`T` or `P` plus one of
  `{D,H,S,U}`) with P-anchor two-phase handoff and `Q` output; two-unknown pairs
  from `{D,H,S,U}` (single-phase scope).  Either key order.
- **Outputs:** `D, H, S, U, C` (single-phase) plus `Q`, and `T`/`P`
  pass-through.  `C` (cp) is undefined on the two-phase dome →
  `ThermoPropsMAT:NoImplementedModel`.
- **Saturation coverage:** triple point up to an operational near-critical cap,
  `169.85 K ≤ Tsat ≤ 373.8 K` (`Psat ≤ ~4.025 MPa`).  The true critical point is
  `Tc = 374.212 K`, `pc = 4.059 MPa`, but the Tillner-Roth-Baehr EOS reduces on
  a state (374.18 K / 4978.8 mol·m⁻³) offset from its own critical point
  (374.212 K / 5017.5 mol·m⁻³), and the native EOS-consistent Maxwell
  construction (`thermoprops.helmholtz.saturationT`) cleanly separates the two
  saturated-density roots only up to ~373.91 K, collapsing to the trivial
  `ρ′ = ρ″` branch at 373.92 K.  The dome guard is therefore set
  conservatively at 373.8 K; saturation/two-phase queries above it (the thin
  ~0.4 K / ~0.034 MPa near-critical sliver) raise `ThermoPropsMAT:OutOfRange`.
  This is a **wider near-critical exclusion than the other framework fluids**
  and could be narrowed later with a tighter cap or an engine-level
  near-critical saturation improvement.  Single-phase
  forward `(T,P)` is unaffected throughout `169.85–455 K` — states above 373.8 K
  route through the robust monotonic supercritical density branch.
- **Validity (Tillner-Roth-Baehr 1994 / CoolProp range):**
  `169.85 K ≤ T ≤ 455 K`, `0 < P ≤ 70 MPa` (single-phase forward and inversion).
  Note the pinned envelope is lower-temperature and lower-pressure than the
  other framework fluids (Tc = 374.212 K, pc = 4.059 MPa).
- **Conditioning note:** liquid `(T,X)→P` for `X ∈ {H,S,U}` is ill-conditioned
  (property nearly pressure-independent in the compressed liquid), and the dense
  supercritical region is likewise loosely determined in this direction, as
  documented for Water (§4c), Air (§4g), Nitrogen (§4h), CO₂ (§4i), Ammonia
  (§4j), Propane (§4k) and Isobutane (§4l); the well-conditioned `(P,X)→T`
  direction is the one pinned to 1 % against fixtures.
- **Reference state:** IIR — a genuine *assigned* datum (like CO₂/Propane/
  Isobutane): `h = 200 kJ/kg` and `s = 1 kJ/(kg·K)` for the saturated liquid at
  273.15 K.  This is the CoolProp `"HEOS::R134a"` default datum, carried
  directly by the ideal-gas lead constants `a1,a2` (no separate
  `EnthalpyEntropyOffset` term), so native output and fixtures agree with no
  offset.
- **Coefficient provenance:** the framework-fluid policy (§4h, owner-accepted
  2026-06-16) — EOS coefficients and the ideal-gas datum transcribed verbatim
  from the pinned CoolProp 7.2.0 `"HEOS::R134a"` data
  (`CP.get_fluid_param_string`).
- **Reference backend:** CoolProp `"HEOS::R134a"` (CoolProp 7.2.0), fixture
  `tests/fixtures/r134a_tillnerroth1994_reference.json` (130 cases), ≤ 1 % band.

## 4n. R32 — Tillner-Roth-Yokozeki-1997 pure-fluid Helmholtz EOS

`"R32"` (alias `"HFC32"`) is implemented as a multiparameter Helmholtz-energy
EOS (`thermoprops.helmholtz` engine + coefficient data in
`thermoprops.fluids.r32Data`, evaluated through the shared full-dome driver
`thermoprops.fluids.frameworkFluid`), basis: Tillner-Roth & Yokozeki (1997),
J. Phys. Chem. Ref. Data 26(6), 1273–1328.  Like the other refrigerants it is a
full-dome framework fluid (true saturation line, vapor quality, two-phase
mixtures), added as a data-only refrigerant on the shared driver.

- **Complete EOS — no exclusion band.** The residual uses only
  power/exponential terms (19 terms; no Gaussian, no GaoB, no nonanalytic
  critical-region terms), all supported by the engine, so the EOS is evaluated
  **complete**.  Unlike CO₂ there is **no near-critical exclusion band**, and
  native output tracks CoolProp `"HEOS::R32"` across the whole surface
  (including the near-critical cp ridge) to ~1e-5.
- **Reducing state = critical point.** Unlike R134a (§4m), the
  Tillner-Roth-Yokozeki EOS reduces on the critical point itself
  (`Tc = 351.255 K`, `rhoc = 8150.0846 mol/m³`, `pc = 5.782 MPa`), so the
  native EOS-consistent Maxwell construction separates the two saturated-density
  roots up to essentially the true critical — there is **no wider near-critical
  saturation exclusion** (contrast R134a's 373.8 K operational cap).
- **Ideal-gas form.** Standard framework-fluid form (Lead + LogTau +
  Planck-Einstein terms, like Propane/Isobutane), folded into the engine's
  generic `alpha0` family; the reconstruction was verified against CoolProp's
  low-level `alpha0()` to ~1e-16.  **No engine change is required.**
- **No melting line.** CoolProp 7.2.0 `"HEOS::R32"` declares no melting line in
  its fluid JSON, so no solid-region guard is applied (the driver's melting
  guard is skipped when a fluid declares no `melt` data); the validity envelope
  still bounds the box.
- **Input pairs:** `(T,P)` forward; `(P,Q)`/`(T,Q)` saturation & two-phase
  mixtures over the full saturation line; anchored pairs (`T` or `P` plus one of
  `{D,H,S,U}`) with P-anchor two-phase handoff and `Q` output; two-unknown pairs
  from `{D,H,S,U}` (single-phase scope).  Either key order.
- **Outputs:** `D, H, S, U, C` (single-phase) plus `Q`, and `T`/`P`
  pass-through.  `C` (cp) is undefined on the two-phase dome →
  `ThermoPropsMAT:NoImplementedModel`.
- **Saturation coverage:** triple point to critical point,
  `136.34 K ≤ Tsat < 351.255 K`.  At/above the critical point and the immediate
  near-critical region (merged density roots) → `ThermoPropsMAT:OutOfRange`.
- **Validity (Tillner-Roth-Yokozeki 1997 / CoolProp range):**
  `136.34 K ≤ T ≤ 435 K`, `0 < P ≤ 70 MPa`.
- **Conditioning note:** liquid `(T,X)→P` for `X ∈ {H,S,U}` is ill-conditioned
  (property nearly pressure-independent in the compressed liquid), and the dense
  supercritical region is likewise loosely determined in this direction, as
  documented for Water (§4c), Air (§4g), Nitrogen (§4h), CO₂ (§4i), Ammonia
  (§4j), Propane (§4k), Isobutane (§4l) and R134a (§4m); the well-conditioned
  `(P,X)→T` direction is the one pinned to 1 % against fixtures.
- **Reference state:** IIR — a genuine *assigned* datum (like CO₂/Propane/
  Isobutane/R134a): `h = 200 kJ/kg` and `s = 1 kJ/(kg·K)` for the saturated
  liquid at 273.15 K.  This is the CoolProp `"HEOS::R32"` default datum, carried
  directly by the ideal-gas lead constants `a1,a2` (no separate
  `EnthalpyEntropyOffset` term), so native output and fixtures agree with no
  offset.
- **Coefficient provenance:** the framework-fluid policy (§4h, owner-accepted
  2026-06-16) — EOS coefficients and the ideal-gas datum transcribed verbatim
  from the pinned CoolProp 7.2.0 `"HEOS::R32"` data
  (`CP.get_fluid_param_string`).
- **Reference backend:** CoolProp `"HEOS::R32"` (CoolProp 7.2.0), fixture
  `tests/fixtures/r32_tillnerrothyokozeki1997_reference.json` (130 cases),
  ≤ 1 % band.

## 4o. R1234yf — Richter-McLinden-Lemmon-2011 pure-fluid Helmholtz EOS

`"R1234yf"` (alias `"HFO1234yf"`) is implemented as a multiparameter
Helmholtz-energy EOS (`thermoprops.helmholtz` engine + coefficient data in
`thermoprops.fluids.r1234yfData`, evaluated through the shared full-dome driver
`thermoprops.fluids.frameworkFluid`), basis: Richter, McLinden & Lemmon (2011),
J. Chem. Eng. Data 56(7), 3254–3264.  Like the other refrigerants it is a
full-dome framework fluid (true saturation line, vapor quality, two-phase
mixtures), added as a data-only refrigerant on the shared driver.

- **Complete EOS — no exclusion band.** The residual uses power/exponential
  (10 terms) and Gaussian (5 terms) families only (no GaoB, no nonanalytic
  critical-region terms), both supported by the engine, so the EOS is evaluated
  **complete**.  Unlike CO₂ there is **no near-critical exclusion band**, and
  native output tracks CoolProp `"HEOS::R1234yf"` across the whole surface
  (including the near-critical cp ridge) to ~1e-5.
- **Reducing state = critical point.** Like R32 (§4n) and unlike R134a (§4m),
  the Richter-McLinden-Lemmon EOS reduces on the critical point itself
  (`Tc = 367.85 K`, `rhoc = 4170 mol/m³`, `pc = 3.3822 MPa`), so the native
  EOS-consistent Maxwell construction separates the two saturated-density roots
  up to essentially the true critical — there is **no wider near-critical
  saturation exclusion** (contrast R134a's 373.8 K operational cap).
- **Ideal-gas form.** Standard framework-fluid form (Lead + LogTau +
  Planck-Einstein terms, like Propane/Isobutane/R32), folded into the engine's
  generic `alpha0` family; the reconstruction was verified against CoolProp's
  low-level `alpha0()` to ~4e-16.  **No engine change is required.**
- **No melting line.** CoolProp 7.2.0 `"HEOS::R1234yf"` declares no melting line
  in its fluid JSON, so no solid-region guard is applied (the driver's melting
  guard is skipped when a fluid declares no `melt` data); the validity envelope
  still bounds the box.
- **Input pairs:** `(T,P)` forward; `(P,Q)`/`(T,Q)` saturation & two-phase
  mixtures over the full saturation line; anchored pairs (`T` or `P` plus one of
  `{D,H,S,U}`) with P-anchor two-phase handoff and `Q` output; two-unknown pairs
  from `{D,H,S,U}` (single-phase scope).  Either key order.
- **Outputs:** `D, H, S, U, C` (single-phase) plus `Q`, and `T`/`P`
  pass-through.  `C` (cp) is undefined on the two-phase dome →
  `ThermoPropsMAT:NoImplementedModel`.
- **Saturation coverage:** triple point to critical point,
  `220 K ≤ Tsat < 367.85 K`.  At/above the critical point and the immediate
  near-critical region (merged density roots) → `ThermoPropsMAT:OutOfRange`.
- **Validity (Richter-McLinden-Lemmon 2011 / CoolProp range):**
  `220 K ≤ T ≤ 410 K`, `0 < P ≤ 30 MPa`.  Note the pinned envelope is
  lower-pressure than most of the other framework fluids (Tc = 367.85 K,
  pc = 3.3822 MPa).
- **Conditioning note:** liquid `(T,X)→P` for `X ∈ {H,S,U}` is ill-conditioned
  (property nearly pressure-independent in the compressed liquid), and the dense
  supercritical region is likewise loosely determined in this direction, as
  documented for Water (§4c), Air (§4g), Nitrogen (§4h), CO₂ (§4i), Ammonia
  (§4j), Propane (§4k), Isobutane (§4l), R134a (§4m) and R32 (§4n); the
  well-conditioned `(P,X)→T` direction is the one pinned to 1 % against fixtures.
- **Reference state:** IIR — a genuine *assigned* datum (like CO₂/Propane/
  Isobutane/R134a/R32): `h = 200 kJ/kg` and `s = 1 kJ/(kg·K)` for the saturated
  liquid at 273.15 K.  This is the CoolProp `"HEOS::R1234yf"` default datum,
  carried directly by the ideal-gas lead constants `a1,a2` (no separate
  `EnthalpyEntropyOffset` term), so native output and fixtures agree with no
  offset.
- **Coefficient provenance:** the framework-fluid policy (§4h, owner-accepted
  2026-06-16) — EOS coefficients and the ideal-gas datum transcribed verbatim
  from the pinned CoolProp 7.2.0 `"HEOS::R1234yf"` data
  (`CP.get_fluid_param_string`).
- **Reference backend:** CoolProp `"HEOS::R1234yf"` (CoolProp 7.2.0), fixture
  `tests/fixtures/r1234yf_richtermclindenlemmon2011_reference.json` (130 cases),
  ≤ 1 % band.

## 4p. R22 — Kamei-Beyerlein-Jacobsen-1995 pure-fluid Helmholtz EOS

`"R22"` (alias `"HCFC22"`) is implemented as a multiparameter Helmholtz-energy
EOS (`thermoprops.helmholtz` engine + coefficient data in
`thermoprops.fluids.r22Data`, evaluated through the shared full-dome driver
`thermoprops.fluids.frameworkFluid`), basis: Kamei, Beyerlein & Jacobsen
(1995), Int. J. Thermophys. 16(5), 1155-1164 (CoolProp BibTeX
`Kamei-IJT-1995`).  Like the other refrigerants it is a
full-dome framework fluid (true saturation line, vapor quality, two-phase
mixtures), added as a data-only refrigerant on the shared driver.

- **Complete EOS — no exclusion band.** The residual uses only
  power/exponential terms (35 terms; no Gaussian, no GaoB, no nonanalytic
  critical-region terms), all supported by the engine, so the EOS is evaluated
  **complete**.  Unlike CO₂ there is **no near-critical exclusion band**, and
  native output tracks CoolProp `"HEOS::R22"` across the whole surface
  (including the near-critical cp ridge) to ~1e-5.
- **Reducing state = critical point.** Like R32 (§4n) and R1234yf (§4o), and
  unlike R134a (§4m), the Kamei-Beyerlein-Jacobsen EOS reduces on the critical
  point itself (`Tc = 369.295 K`, `rhoc = 6058.22 mol/m³`, `pc = 4.990 MPa`), so
  the native EOS-consistent Maxwell construction separates the two
  saturated-density roots up to essentially the true critical — there is **no
  wider near-critical saturation exclusion** (contrast R134a's 373.8 K
  operational cap).
- **Ideal-gas form note.** Unlike the other power-only refrigerants (R134a's
  `IdealGasHelmholtzPower`, R32's Planck-Einstein-only form), the pinned R22
  `alpha0` is given by CoolProp as a heat-capacity expansion —
  `IdealGasHelmholtzLead`, `LogTau`, `CP0Constant`, `CP0PolyT`, nine
  `PlanckEinstein` terms, and an `EnthalpyEntropyOffset` (IIR).  These are
  converted analytically to the engine's generic `alpha0` form
  (`ideal.polyN`/`ideal.polyT` power terms, `ideal.logTauN`, `ideal.peN`/
  `ideal.peTheta`): the `CP0Constant cp0/R = c` folds into the `ln(τ)`
  coefficient (`logTauN = −1 + c`), the `CP0PolyT cp0/R = c1·T` term integrates
  to a single `τ⁻¹` power term, and the net `τ⁰`/`τ¹` constants absorb the
  `Lead` and `EnthalpyEntropyOffset` constants plus the CP0 reference-integration
  constants.  The reconstructed `alpha0`, `dalpha0_dTau`, and `d2alpha0_dTau2`
  were verified against CoolProp's low-level `alpha0()` to ~5e-15, so **no engine
  change is required**.
- **No melting line.** CoolProp 7.2.0 `"HEOS::R22"` declares no melting line in
  its fluid JSON, so no solid-region guard is applied (the driver's melting
  guard is skipped when a fluid declares no `melt` data); the validity envelope
  still bounds the box.
- **Input pairs:** `(T,P)` forward; `(P,Q)`/`(T,Q)` saturation & two-phase
  mixtures over the full saturation line; anchored pairs (`T` or `P` plus one of
  `{D,H,S,U}`) with P-anchor two-phase handoff and `Q` output; two-unknown pairs
  from `{D,H,S,U}` (single-phase scope).  Either key order.
- **Outputs:** `D, H, S, U, C` (single-phase) plus `Q`, and `T`/`P`
  pass-through.  `C` (cp) is undefined on the two-phase dome →
  `ThermoPropsMAT:NoImplementedModel`.
- **Saturation coverage:** triple point to critical point,
  `115.73 K ≤ Tsat < 369.295 K`.  At/above the critical point and the immediate
  near-critical region (merged density roots) → `ThermoPropsMAT:OutOfRange`.
- **Validity (Kamei-Beyerlein-Jacobsen 1995 / CoolProp range):**
  `115.73 K ≤ T ≤ 550 K`, `0 < P ≤ 60 MPa`.
- **Conditioning note:** liquid `(T,X)→P` for `X ∈ {H,S,U}` is ill-conditioned
  (property nearly pressure-independent in the compressed liquid), and the dense
  supercritical region is likewise loosely determined in this direction, as
  documented for Water (§4c), Air (§4g), Nitrogen (§4h), CO₂ (§4i), Ammonia
  (§4j), Propane (§4k), Isobutane (§4l), R134a (§4m), R32 (§4n) and R1234yf
  (§4o); the well-conditioned `(P,X)→T` direction is the one pinned to 1 %
  against fixtures.
- **Reference state:** IIR — a genuine *assigned* datum (like CO₂/Propane/
  Isobutane/R134a/R32/R1234yf): `h = 200 kJ/kg` and `s = 1 kJ/(kg·K)` for the
  saturated liquid at 273.15 K.  This is the CoolProp `"HEOS::R22"` default
  datum, carried by the ideal-gas lead and `EnthalpyEntropyOffset` constants
  (folded into the net `polyN` constant/linear terms), so native output and
  fixtures agree with no offset.
- **Coefficient provenance:** the framework-fluid policy (§4h, owner-accepted
  2026-06-16) — EOS coefficients and the ideal-gas datum transcribed verbatim
  from the pinned CoolProp 7.2.0 `"HEOS::R22"` data
  (`CP.get_fluid_param_string`), with the ideal-gas `alpha0` reconstruction
  described above.
- **Reference backend:** CoolProp `"HEOS::R22"` (CoolProp 7.2.0), fixture
  `tests/fixtures/r22_kameibeyerleinjacobsen1995_reference.json` (130 cases),
  ≤ 1 % band.

## 4q. R12 — Marx-Pruss-Wagner-1992 pure-fluid Helmholtz EOS

`"R12"` (alias `"CFC12"`) is implemented as a multiparameter Helmholtz-energy
EOS (`thermoprops.helmholtz` engine + coefficient data in
`thermoprops.fluids.r12Data`, evaluated through the shared full-dome driver
`thermoprops.fluids.frameworkFluid`), basis: Marx, Pruss & Wagner (1992), VDI
Fortschritt-Berichte, Reihe 19, Nr. 57 (CoolProp BibTeX `Marx-BOOK-1992`).  Like
the other refrigerants it is a full-dome framework fluid (true saturation line,
vapor quality, two-phase mixtures), added as a data-only refrigerant on the
shared driver.

- **Complete EOS — no exclusion band.** The residual uses only
  power/exponential terms (22 terms; no Gaussian, no GaoB, no nonanalytic
  critical-region terms), all supported by the engine, so the EOS is evaluated
  **complete**.  Unlike CO₂ there is **no near-critical exclusion band**, and
  native output tracks CoolProp `"HEOS::R12"` across the whole surface
  (including the near-critical cp ridge) to ~1e-5.
- **Reducing state = critical point.** Like R32 (§4n), R1234yf (§4o) and R22
  (§4p), and unlike R134a (§4m), the Marx-Pruss-Wagner EOS reduces on the
  critical point itself (`Tc = 385.12 K`, `rhoc = 4672.78 mol/m³`,
  `pc = 4.1361 MPa`), so the native EOS-consistent Maxwell construction separates
  the two saturated-density roots up to essentially the true critical — there is
  **no wider near-critical saturation exclusion** (contrast R134a's 373.8 K
  operational cap).
- **Ideal-gas form.** Standard framework-fluid form (`IdealGasHelmholtzLead`,
  `LogTau`, four `PlanckEinstein` terms) plus an
  `IdealGasHelmholtzEnthalpyEntropyOffset` (IIR datum).  The offset constants are
  folded into the engine's generic `alpha0` power family by summing them into the
  `Lead` `{a1,a2}` (no separate offset term needed); the reconstruction was
  verified against CoolProp's low-level `alpha0()` to ~1e-14.  **No engine change
  is required.**
- **No melting line.** CoolProp 7.2.0 `"HEOS::R12"` declares no melting line in
  its fluid JSON, so no solid-region guard is applied (the driver's melting
  guard is skipped when a fluid declares no `melt` data); the validity envelope
  still bounds the box.
- **Input pairs:** `(T,P)` forward; `(P,Q)`/`(T,Q)` saturation & two-phase
  mixtures over the full saturation line; anchored pairs (`T` or `P` plus one of
  `{D,H,S,U}`) with P-anchor two-phase handoff and `Q` output; two-unknown pairs
  from `{D,H,S,U}` (single-phase scope).  Either key order.
- **Outputs:** `D, H, S, U, C` (single-phase) plus `Q`, and `T`/`P`
  pass-through.  `C` (cp) is undefined on the two-phase dome →
  `ThermoPropsMAT:NoImplementedModel`.
- **Saturation coverage:** triple point to critical point,
  `116.099 K ≤ Tsat < 385.12 K`.  At/above the critical point and the immediate
  near-critical region (merged density roots) → `ThermoPropsMAT:OutOfRange`.
- **Validity (Marx-Pruss-Wagner 1992 / CoolProp range):**
  `116.099 K ≤ T ≤ 525 K`, `0 < P ≤ 200 MPa`.
- **Conditioning note:** liquid `(T,X)→P` for `X ∈ {H,S,U}` is ill-conditioned
  (property nearly pressure-independent in the compressed liquid), and the dense
  supercritical region is likewise loosely determined in this direction, as
  documented for Water (§4c), Air (§4g), Nitrogen (§4h), CO₂ (§4i), Ammonia
  (§4j), Propane (§4k), Isobutane (§4l), R134a (§4m), R32 (§4n), R1234yf (§4o)
  and R22 (§4p); the well-conditioned `(P,X)→T` direction is the one pinned to
  1 % against fixtures.
- **Reference state:** IIR — a genuine *assigned* datum (like CO₂/Propane/
  Isobutane/R134a/R32/R1234yf/R22): `h = 200 kJ/kg` and `s = 1 kJ/(kg·K)` for the
  saturated liquid at 273.15 K.  This is the CoolProp `"HEOS::R12"` default
  datum, carried by the ideal-gas lead and `EnthalpyEntropyOffset` constants
  (folded into the net `polyN` constant/linear terms), so native output and
  fixtures agree with no offset.
- **Coefficient provenance:** the framework-fluid policy (§4h, owner-accepted
  2026-06-16) — EOS coefficients and the ideal-gas datum transcribed verbatim
  from the pinned CoolProp 7.2.0 `"HEOS::R12"` data
  (`CP.get_fluid_param_string`).
- **Reference backend:** CoolProp `"HEOS::R12"` (CoolProp 7.2.0), fixture
  `tests/fixtures/r12_marxprusswagner1992_reference.json` (130 cases),
  ≤ 1 % band.

## 4r. R143a — Lemmon-Jacobsen-2000 pure-fluid Helmholtz EOS

`"R143a"` (alias `"HFC143a"`) is implemented as a multiparameter
Helmholtz-energy EOS (`thermoprops.helmholtz` engine + coefficient data in
`thermoprops.fluids.r143aData`, evaluated through the shared full-dome driver
`thermoprops.fluids.frameworkFluid`), basis: Lemmon & Jacobsen (2000), J. Phys.
Chem. Ref. Data 29(4), 521-552 (CoolProp BibTeX `LemmonJacobsen-JPCRD-2000`).
Like the other refrigerants it is a full-dome framework fluid (true saturation
line, vapor quality, two-phase mixtures), added as a data-only refrigerant on
the shared driver.

- **Complete EOS — no exclusion band.** The residual uses only
  power/exponential terms (17 terms; no Gaussian, no GaoB, no nonanalytic
  critical-region terms), all supported by the engine, so the EOS is evaluated
  **complete**.  Unlike CO₂ there is **no near-critical exclusion band**, and
  native output tracks CoolProp `"HEOS::R143a"` across the whole surface
  (including the near-critical cp ridge) to ~1e-5.
- **Reducing state = critical point.** Like R32 (§4n), R1234yf (§4o), R22 (§4p)
  and R12 (§4q), and unlike R134a (§4m), the Lemmon-Jacobsen EOS reduces on the
  critical point itself (`Tc = 345.857 K`, `rhoc = 5128.45 mol/m³`,
  `pc = 3.761 MPa`), so the native EOS-consistent Maxwell construction separates
  the two saturated-density roots up to essentially the true critical — there is
  **no wider near-critical saturation exclusion** (contrast R134a's 373.8 K
  operational cap).
- **Ideal-gas form note.** Like R22 (§4p) — and unlike R12/R32/R134a's pure
  Planck-Einstein form — the pinned R143a `alpha0` carries an
  `IdealGasHelmholtzCP0PolyT` heat-capacity term (`cp0/R` contribution
  `c·T^t`, `c = 1.0578`, `t = 0.33`) alongside `IdealGasHelmholtzLead`,
  `LogTau`, two `PlanckEinstein` terms and an `EnthalpyEntropyOffset` (IIR).  The
  `CP0PolyT` term is converted analytically to the engine's generic `alpha0`
  power family: a `cp0/R = c·T^t` term contributes a single power term
  `polyN = −(c·Tc^t)/(t·(t+1))` at exponent `polyT = −t` (here `−0.33`), because
  `alpha0_tautau = −(cp0/R)/τ²` and `T = Tc/τ`; the `−1` from `LogTau` is the
  `cv = cp − R` subtraction (net `ln(τ)` coefficient `−1`); the net `τ⁰`/`τ¹`
  constants absorb the `Lead`, `EnthalpyEntropyOffset` and CP0 reference-
  integration constants and were recovered by matching CoolProp's low-level
  `alpha0()`/`dalpha0_dTau()`.  The reconstructed `alpha0`, `dalpha0_dTau`, and
  `d2alpha0_dTau2` were verified against CoolProp to ~7e-15, so **no engine
  change is required**.
- **No melting line.** CoolProp 7.2.0 `"HEOS::R143a"` declares no melting line in
  its fluid JSON, so no solid-region guard is applied (the driver's melting
  guard is skipped when a fluid declares no `melt` data); the validity envelope
  still bounds the box.
- **Input pairs:** `(T,P)` forward; `(P,Q)`/`(T,Q)` saturation & two-phase
  mixtures over the full saturation line; anchored pairs (`T` or `P` plus one of
  `{D,H,S,U}`) with P-anchor two-phase handoff and `Q` output; two-unknown pairs
  from `{D,H,S,U}` (single-phase scope).  Either key order.
- **Outputs:** `D, H, S, U, C` (single-phase) plus `Q`, and `T`/`P`
  pass-through.  `C` (cp) is undefined on the two-phase dome →
  `ThermoPropsMAT:NoImplementedModel`.
- **Saturation coverage:** triple point to critical point,
  `161.34 K ≤ Tsat < 345.857 K`.  At/above the critical point and the immediate
  near-critical region (merged density roots) → `ThermoPropsMAT:OutOfRange`.
- **Validity (Lemmon-Jacobsen 2000 / CoolProp range):**
  `161.34 K ≤ T ≤ 650 K`, `0 < P ≤ 150 MPa`.
- **Conditioning note:** liquid `(T,X)→P` for `X ∈ {H,S,U}` is ill-conditioned
  (property nearly pressure-independent in the compressed liquid), and the dense
  supercritical region is likewise loosely determined in this direction, as
  documented for Water (§4c), Air (§4g), Nitrogen (§4h), CO₂ (§4i), Ammonia
  (§4j), Propane (§4k), Isobutane (§4l), R134a (§4m), R32 (§4n), R1234yf (§4o),
  R22 (§4p) and R12 (§4q); the well-conditioned `(P,X)→T` direction is the one
  pinned to 1 % against fixtures.
- **Reference state:** IIR — a genuine *assigned* datum (like CO₂/Propane/
  Isobutane/R134a/R32/R1234yf/R22/R12): `h = 200 kJ/kg` and `s = 1 kJ/(kg·K)` for
  the saturated liquid at 273.15 K.  This is the CoolProp `"HEOS::R143a"` default
  datum, carried by the ideal-gas lead and `EnthalpyEntropyOffset` constants
  (folded into the net `polyN` constant/linear terms), so native output and
  fixtures agree with no offset.
- **Coefficient provenance:** the framework-fluid policy (§4h, owner-accepted
  2026-06-16) — EOS coefficients and the ideal-gas datum transcribed verbatim
  from the pinned CoolProp 7.2.0 `"HEOS::R143a"` data
  (`CP.get_fluid_param_string`), with the ideal-gas `alpha0` reconstruction
  described above.
- **Reference backend:** CoolProp `"HEOS::R143a"` (CoolProp 7.2.0), fixture
  `tests/fixtures/r143a_lemmonjacobsen2000_reference.json` (130 cases),
  ≤ 1 % band.

## 4s. R152a — Outcalt-McLinden-1996 pure-fluid Helmholtz EOS

`"R152a"` (alias `"HFC152a"`) is implemented as a multiparameter
Helmholtz-energy EOS (`thermoprops.helmholtz` engine + coefficient data in
`thermoprops.fluids.r152aData`, evaluated through the shared full-dome driver
`thermoprops.fluids.frameworkFluid`), basis: Outcalt & McLinden (1996), J. Phys.
Chem. Ref. Data 25(2), 605-636 (CoolProp BibTeX `Outcalt-JPCRD-1996-R152A`).
Like the other refrigerants it is a full-dome framework fluid (true saturation
line, vapor quality, two-phase mixtures), added as a data-only refrigerant on
the shared driver.

- **Complete EOS — no exclusion band.** The residual uses only
  power/exponential terms (40 terms, with `d`/`t` exponents that may be
  zero/fractional and `l ∈ {0,2}`; no Gaussian, no GaoB, no nonanalytic
  critical-region terms), all supported by the engine, so the EOS is evaluated
  **complete**.  Unlike CO₂ there is **no near-critical exclusion band**, and
  native output tracks CoolProp `"HEOS::R152a"` across the whole surface
  (including the near-critical cp ridge) to ~1e-5.
- **Reducing state = critical point.** Like R32 (§4n), R1234yf (§4o), R22 (§4p),
  R12 (§4q) and R143a (§4r), and unlike R134a (§4m), the Outcalt-McLinden EOS
  reduces on the critical point itself (`Tc = 386.411 K`, `rhoc = 5571.45 mol/m³`,
  `pc = 4.52 MPa`), so the native EOS-consistent Maxwell construction separates
  the two saturated-density roots up to essentially the true critical — there is
  **no wider near-critical saturation exclusion** (contrast R134a's 373.8 K
  operational cap).
- **Ideal-gas form note.** Unlike the pure Planck-Einstein framework fluids and
  unlike R143a's single fractional `CP0PolyT` term, the pinned R152a `alpha0`
  carries a full `IdealGasHelmholtzCP0PolyT` heat-capacity polynomial
  (`cp0/R = Σ c_k T^{t_k}`, `c = [3.354951, 1.09864910678e-2, 2.50161504325e-5,
  −2.78744429549e-8]`, `t = [0,1,2,3]`, `T0 = 298.15 K`) alongside
  `IdealGasHelmholtzLead`, `LogTau` and an `EnthalpyEntropyOffset` (IIR); there
  are **no** Planck-Einstein terms.  The polynomial is converted analytically to
  the engine's generic `alpha0` power family: the constant term (`t=0`, `c0`)
  adds `c0` to the `ln(τ)` coefficient (net `logTau = c0 − 1 = 2.354951`); each
  non-constant term `c_k T^{t_k}` contributes a power term `N·τ^{−t_k}` with
  `N = −c_k·Tc^{t_k}/(t_k·(t_k+1))` (giving the τ⁻¹/τ⁻²/τ⁻³ coefficients), because
  `cv0/R = −τ²·alpha0_ττ` and `T = Tc/τ`.  The net `τ⁰`/`τ¹` constants absorb the
  `Lead`, `EnthalpyEntropyOffset` and CP0 reference-integration constants and were
  recovered by matching CoolProp's low-level `alpha0()`/`dalpha0_dTau()`.  The
  reconstructed `alpha0`, `dalpha0_dTau`, and `d2alpha0_dTau2` were verified
  against CoolProp to ~5e-15, so **no engine change is required**.
- **No melting line.** CoolProp 7.2.0 `"HEOS::R152a"` declares no melting line in
  its fluid JSON, so no solid-region guard is applied (the driver's melting
  guard is skipped when a fluid declares no `melt` data); the validity envelope
  still bounds the box.
- **Input pairs:** `(T,P)` forward; `(P,Q)`/`(T,Q)` saturation & two-phase
  mixtures over the full saturation line; anchored pairs (`T` or `P` plus one of
  `{D,H,S,U}`) with P-anchor two-phase handoff and `Q` output; two-unknown pairs
  from `{D,H,S,U}` (single-phase scope).  Either key order.
- **Outputs:** `D, H, S, U, C` (single-phase) plus `Q`, and `T`/`P`
  pass-through.  `C` (cp) is undefined on the two-phase dome →
  `ThermoPropsMAT:NoImplementedModel`.
- **Saturation coverage:** triple point to critical point,
  `154.56 K ≤ Tsat < 386.411 K`.  At/above the critical point and the immediate
  near-critical region (merged density roots) → `ThermoPropsMAT:OutOfRange`.
- **Validity (Outcalt-McLinden 1996 / CoolProp range):**
  `154.56 K ≤ T ≤ 500 K`, `0 < P ≤ 58 MPa`.
- **Conditioning note:** liquid `(T,X)→P` for `X ∈ {H,S,U}` is ill-conditioned
  (property nearly pressure-independent in the compressed liquid), and the dense
  supercritical region is likewise loosely determined in this direction, as
  documented for Water (§4c), Air (§4g), Nitrogen (§4h), CO₂ (§4i), Ammonia
  (§4j), Propane (§4k), Isobutane (§4l), R134a (§4m), R32 (§4n), R1234yf (§4o),
  R22 (§4p), R12 (§4q) and R143a (§4r); the well-conditioned `(P,X)→T` direction
  is the one pinned to 1 % against fixtures.
- **Reference state:** IIR — a genuine *assigned* datum (like CO₂/Propane/
  Isobutane/R134a/R32/R1234yf/R22/R12/R143a): `h = 200 kJ/kg` and
  `s = 1 kJ/(kg·K)` for the saturated liquid at 273.15 K.  This is the CoolProp
  `"HEOS::R152a"` default datum, carried by the ideal-gas lead and
  `EnthalpyEntropyOffset` constants (folded into the net `polyN` constant/linear
  terms), so native output and fixtures agree with no offset.
- **Coefficient provenance:** the framework-fluid policy (§4h, owner-accepted
  2026-06-16) — EOS coefficients and the ideal-gas datum transcribed verbatim
  from the pinned CoolProp 7.2.0 `"HEOS::R152a"` data
  (`CP.get_fluid_param_string`), with the ideal-gas `alpha0` reconstruction
  described above.
- **Reference backend:** CoolProp `"HEOS::R152a"` (CoolProp 7.2.0), fixture
  `tests/fixtures/r152a_outcaltmclinden1996_reference.json` (130 cases),
  ≤ 1 % band.

## 4t. R1234ze(E) — Thol-Lemmon-2016 pure-fluid Helmholtz EOS

`"R1234ze(E)"` (aliases `"R1234zeE"`, `"HFO1234ze(E)"`) is implemented as a
multiparameter Helmholtz-energy EOS (`thermoprops.helmholtz` engine +
coefficient data in `thermoprops.fluids.r1234zeData`, evaluated through the
shared full-dome driver `thermoprops.fluids.frameworkFluid`), basis: Thol &
Lemmon (2016), Int. J. Thermophys. 37, 28 (CoolProp BibTeX
`Thol-IJT-2016-R1234zeE`).  Like the other refrigerants it is a full-dome
framework fluid (true saturation line, vapor quality, two-phase mixtures), added
as a data-only refrigerant on the shared driver.

- **Complete EOS — no exclusion band.** The residual uses power/exponential
  (10 terms) and Gaussian (6 terms) families only (no GaoB, no nonanalytic
  critical-region terms), both supported by the engine, so the EOS is evaluated
  **complete**.  Unlike CO₂ there is **no near-critical exclusion band**, and
  native output tracks CoolProp `"HEOS::R1234ze(E)"` across the whole surface
  (including the near-critical cp ridge) to ~1e-5.
- **Reducing state = critical point.** Like R32 (§4n), R1234yf (§4o), R22 (§4p),
  R12 (§4q), R143a (§4r) and R152a (§4s), and unlike R134a (§4m), the Thol-Lemmon
  EOS reduces on the critical point itself (`Tc = 382.513 K`, `rhoc = 4290 mol/m³`,
  `pc = 3.635 MPa`), so the native EOS-consistent Maxwell construction separates
  the two saturated-density roots up to essentially the true critical — there is
  **no wider near-critical saturation exclusion** (contrast R134a's 373.8 K
  operational cap).
- **Ideal-gas form.** Standard framework-fluid form (Lead + LogTau + two
  Planck-Einstein terms, like Propane/Isobutane/R32/R1234yf) plus an
  `EnthalpyEntropyOffset` (IIR) folded into the engine's generic `alpha0` power
  family; the reconstruction was verified against CoolProp's low-level `alpha0()`
  to ~2e-15.  **No engine change is required.**
- **No melting line.** CoolProp 7.2.0 `"HEOS::R1234ze(E)"` declares no melting
  line in its fluid JSON, so no solid-region guard is applied (the driver's
  melting guard is skipped when a fluid declares no `melt` data); the validity
  envelope still bounds the box.
- **Input pairs:** `(T,P)` forward; `(P,Q)`/`(T,Q)` saturation & two-phase
  mixtures over the full saturation line; anchored pairs (`T` or `P` plus one of
  `{D,H,S,U}`) with P-anchor two-phase handoff and `Q` output; two-unknown pairs
  from `{D,H,S,U}` (single-phase scope).  Either key order.
- **Outputs:** `D, H, S, U, C` (single-phase) plus `Q`, and `T`/`P`
  pass-through.  `C` (cp) is undefined on the two-phase dome →
  `ThermoPropsMAT:NoImplementedModel`.
- **Saturation coverage:** triple point to critical point,
  `168.62 K ≤ Tsat < 382.513 K`.  At/above the critical point and the immediate
  near-critical region (merged density roots) → `ThermoPropsMAT:OutOfRange`.
- **Validity (Thol-Lemmon 2016 / CoolProp range):**
  `168.62 K ≤ T ≤ 420 K`, `0 < P ≤ 15 MPa`.  Note the pinned envelope is
  lower-pressure than most other framework fluids.
- **Conditioning note:** liquid `(T,X)→P` for `X ∈ {H,S,U}` is ill-conditioned
  (property nearly pressure-independent in the compressed liquid), and the dense
  supercritical region is likewise loosely determined in this direction, as
  documented for Water (§4c), Air (§4g), Nitrogen (§4h), CO₂ (§4i), Ammonia
  (§4j), Propane (§4k), Isobutane (§4l), R134a (§4m), R32 (§4n), R1234yf (§4o),
  R22 (§4p), R12 (§4q), R143a (§4r) and R152a (§4s); the well-conditioned
  `(P,X)→T` direction is the one pinned to 1 % against fixtures.
- **Reference state:** IIR — an *assigned* datum (like CO₂/Propane/Isobutane/
  R134a/R32/R1234yf/R22/R12/R143a/R152a): nominally `h = 200 kJ/kg` and
  `s = 1 kJ/(kg·K)` for the saturated liquid at 273.15 K.  This is the CoolProp
  `"HEOS::R1234ze(E)"` default datum, carried by the ideal-gas lead and
  `EnthalpyEntropyOffset` constants (folded into the net `polyN` constant/linear
  terms); native output and fixtures agree with no offset.  (CoolProp's offset is
  nominal — its sat-liquid datum is `h ≈ 200003 J/kg`, `s ≈ 1000.02 J/(kg·K)`;
  native tracks the backend to ~1e-4, not the exact round numbers.)
- **Coefficient provenance:** the framework-fluid policy (§4h, owner-accepted
  2026-06-16) — EOS coefficients and the ideal-gas datum transcribed verbatim
  from the pinned CoolProp 7.2.0 `"HEOS::R1234ze(E)"` data
  (`CP.get_fluid_param_string`).
- **Reference backend:** CoolProp `"HEOS::R1234ze(E)"` (CoolProp 7.2.0), fixture
  `tests/fixtures/r1234ze_thollemmon2016_reference.json` (130 cases),
  ≤ 1 % band.

## 4u. R23 — Penoncello-2003 pure-fluid Helmholtz EOS

`"R23"` (alias `"HFC23"`) is implemented as a multiparameter Helmholtz-energy
EOS (`thermoprops.helmholtz` engine + coefficient data in
`thermoprops.fluids.r23Data`, evaluated through the shared full-dome driver
`thermoprops.fluids.frameworkFluid`), basis: Penoncello, Lemmon, Jacobsen &
Shan (2003), "A Fundamental Equation for Trifluoromethane (R-23)", J. Phys.
Chem. Ref. Data 32(4), 1473–1499.  Like the other refrigerants it is a
full-dome framework fluid (true saturation line, vapor quality, two-phase
mixtures), added as a data-only refrigerant on the shared driver.
Trifluoromethane (CHF₃) is a common very-low-temperature / cascade refrigerant
and R503 component.

- **Complete EOS — no exclusion band.** The residual uses only
  power/exponential terms (17 terms; no Gaussian, no GaoB, no nonanalytic
  critical-region terms), all supported by the engine, so the EOS is evaluated
  **complete**.  Unlike CO₂ there is **no near-critical exclusion band**, and
  native output tracks CoolProp `"HEOS::R23"` across the whole surface
  (including the near-critical cp ridge) to ~1e-5.
- **Reducing state = critical point.** Like R32 (and unlike R134a §4m), the
  Penoncello EOS reduces on the critical point itself (`Tc = 299.293 K`,
  `rhoc = 7520 mol/m³`, `pc = 4.832 MPa`), so the native EOS-consistent Maxwell
  construction separates the two saturated-density roots up to essentially the
  true critical — there is **no wider near-critical saturation exclusion**.
- **Ideal-gas form.** Standard framework-fluid form (Lead + LogTau +
  4 Planck-Einstein terms, like R32/R12/R134a), with **no** `CP0PolyT`,
  `IdealGasHelmholtzPower`, or `EnthalpyEntropyOffset` term — the IIR datum is
  carried entirely by the Lead `a1,a2` constants.  Mapped directly onto the
  engine's generic `alpha0` family; the reconstruction was verified against
  CoolProp's low-level `alpha0()` to ~1.8e-15.  **No engine change is required.**
- **No melting line.** CoolProp 7.2.0 `"HEOS::R23"` declares no melting line in
  its fluid JSON, so no solid-region guard is applied (the driver's melting
  guard is skipped when a fluid declares no `melt` data); the validity envelope
  still bounds the box.  The low triple-point temperature (118.02 K) is handled
  by the saturation-convergence robustness fix already in the shared
  engine.
- **Input pairs:** `(T,P)` forward; `(P,Q)`/`(T,Q)` saturation & two-phase
  mixtures over the full saturation line; anchored pairs (`T` or `P` plus one of
  `{D,H,S,U}`) with P-anchor two-phase handoff and `Q` output; two-unknown pairs
  from `{D,H,S,U}` (single-phase scope).  Either key order.
- **Outputs:** `D, H, S, U, C` (single-phase) plus `Q`, and `T`/`P`
  pass-through.  `C` (cp) is undefined on the two-phase dome →
  `ThermoPropsMAT:NoImplementedModel`.
- **Saturation coverage:** triple point to critical point,
  `118.02 K ≤ Tsat < 299.293 K`.  At/above the critical point and the immediate
  near-critical region (merged density roots) → `ThermoPropsMAT:OutOfRange`.
- **Validity (Penoncello 2003 / CoolProp range):** `118.02 K ≤ T ≤ 475 K`,
  `0 < P ≤ 120 MPa`.
- **Conditioning note:** liquid `(T,X)→P` for `X ∈ {H,S,U}` is ill-conditioned
  (property nearly pressure-independent in the compressed liquid), and the dense
  supercritical region is likewise loosely determined in this direction, as
  documented for the other framework fluids (§4c/§4g–§4t); the well-conditioned
  `(P,X)→T` direction is the one pinned to 1 % against fixtures.
- **Reference state:** IIR — a genuine *assigned* datum (like CO₂/Propane/
  Isobutane/R134a/R32/R22/R12/R143a/R152a): `h = 200 kJ/kg` and `s = 1 kJ/(kg·K)`
  for the saturated liquid at 273.15 K.  This is the CoolProp `"HEOS::R23"`
  default datum, carried directly by the ideal-gas lead constants `a1,a2` (no
  separate `EnthalpyEntropyOffset` term), so native output and fixtures agree
  with no offset (the model reports exactly `h = 200000 J/kg`, `s = 1000 J/(kg·K)`
  at the saturated liquid at 273.15 K).
- **Coefficient provenance:** the framework-fluid policy (§4h, owner-accepted
  2026-06-16) — EOS coefficients and the ideal-gas datum transcribed verbatim
  from the pinned CoolProp 7.2.0 `"HEOS::R23"` data
  (`CP.get_fluid_param_string`).
- **Reference backend:** CoolProp `"HEOS::R23"` (CoolProp 7.2.0), fixture
  `tests/fixtures/r23_penoncello2003_reference.json` (130 cases), ≤ 1 % band.

## 5. Unit-conversion expectations

The conversion layer shall:
- centralize conversion definitions rather than duplicate factors across fluid models;
- treat absolute-temperature offsets separately from temperature intervals;
- reject keys lacking approved unit mappings;
- be independently tested without requiring a fluid model;
- make SI-to-USCS-to-SI round trips agree within documented floating-point tolerance.

Numerical conversion constants must be recorded with a source or justification during implementation review.

## 6. Fluid registry and dispatch behavior

The registry shall identify:

| Registry field | Meaning |
|---|---|
| Public fluid name/aliases | Names users may supply, e.g. `"Water"` |
| Native implementation identifier | Model module/function used |
| Model/reference basis | e.g. proposed IAPWS-IF97 basis |
| Supported keys/input pairs | Queries that may dispatch |
| Validity regions | Range/phase limits or dispatch rules |
| Fixture/reference identifier | Test dataset/backend |

For confirmed initial Water work:

```text
User alias:       "Water"
Native model:     thermoprops.fluids.WaterIF97
Reference oracle: CoolProp Python call with fluid "IF97::Water"
```

A fluid name known to CoolProp is not automatically supported by this native MATLAB library.

### Modularity note for future fluids

The fluid dispatch architecture must not assume IF97-style region structure. Future fluids may use cubic equations of state (e.g. Peng-Robinson, Soave-Redlich-Kwong), multi-parameter Helmholtz equations (e.g. REFPROP-style), or simple ideal-gas correlations with very different region/phase logic. The registry, dispatch, and fluid-module interface must be designed so that each fluid model is a self-contained module that:
- accepts SI inputs and returns SI outputs exclusively;
- declares its own supported input pairs, phases, and validity ranges;
- does not require changes to the dispatch layer when a new fluid is added.

## 7. Error contract

| Error identifier | Trigger | Minimum useful message content |
|---|---|---|
| `ThermoPropsMAT:InvalidPropertyKey` | Key is malformed or unrecognized | Invalid key and supported keys |
| `ThermoPropsMAT:InvalidInputValue` | Input is invalid or nonfinite | Affected key/value issue |
| `ThermoPropsMAT:UnsupportedFluid` | No native model/registry entry | Fluid name and supported list |
| `ThermoPropsMAT:UnsupportedInputPair` | Fluid exists but request is not implemented | Requested combination and supported alternatives |
| `ThermoPropsMAT:OutOfRange` | State is outside documented model domain | State/range; no silent extrapolation |
| `ThermoPropsMAT:InvalidUnitSystem` | Config not `"SI"` or `"US"` | Allowed options |
| `ThermoPropsMAT:InvalidAction` | Unknown `PropsConfig` action string | Action received and valid action list |
| `ThermoPropsMAT:ConfigReadFailure` | Config cannot be read/interpreted | Path and reset/remediation action |
| `ThermoPropsMAT:NoImplementedModel` | API skeleton exists but no model is coded | Deliberate implementation state |

## 6a. Per-fluid reference-state convention

### Policy

Reference states for enthalpy (H), entropy (S), and internal energy (U) are defined per fluid. No global convention is enforced across fluids. Each fluid module and its associated fixture file must declare its reference state explicitly so that:
- a user reading a numeric output can trace it to a documented standard;
- a fixture generated today remains interpretable if the library is updated;
- future fluids with different industry conventions (e.g. IIR for refrigerants) can coexist without offset corrections in the dispatch layer.

The dispatch and conversion layers do not apply any reference-state offset. Models accept SI inputs and return SI outputs using their own declared reference state.

### Required reference-state metadata fields

Every fluid module registry entry and every fixture file must include a `referenceState` block:

**In the fluid registry (`fluidRegistry.m` or equivalent):**

```matlab
% referenceState struct fields (all required for fluids with H, S, or U outputs):
%   convention       – short label, e.g. "IAPWS-IF97", "IIR", "ASHRAE", "custom"
%   description      – human-readable sentence describing the reference point
%   referenceT_K     – reference temperature in K
%   referenceP_Pa    – reference pressure in Pa (or NaN if phase-specified)
%   referencePhase   – "liquid", "vapor", "triple-point", or "custom" (use when P alone is ambiguous)
%   assignedH_Jkg    – value of H assigned at reference point (J/kg)
%   assignedS_JkgK   – value of S assigned at reference point (J/(kg·K))
%   source           – bibliographic citation or standard identifier
```

#### Reported vs. assigned values (read before trusting `assignedH_Jkg`/`assignedS_JkgK`)

Some equations of state set `H = 0` and/or `S = 0` at a specific, simple
reference point — Water/IF97 (triple point) and Air (NBP saturated liquid) both
do. For those fluids the `assigned*` fields are literally the *assigned* zeros.

Other equations of state — notably the multiparameter framework fluids whose
ideal-gas reference is baked into the lead constants `a1, a2` (Nitrogen, and the
later refrigerants) — do **not** assign zero at any simple state; the datum is
abstract. For those fluids the `assignedH_Jkg`/`assignedS_JkgK` fields hold
**REPORTED** values: the `H`/`S` the model (and the pinned CoolProp backend)
actually *report* at a recognizable reference point chosen to *characterize* the
datum, so an investigator can confirm two sources share the same datum. They are
descriptive, not prescriptive. The `convention`/`description` strings of such a
fluid state this explicitly ("REPORTED, not assigned"). This distinction matters
when comparing or subtracting `H`/`S` across fluids; the underlying numbers are
correct either way (no offset is applied at the boundary).

**In the fixture JSON (`referenceState` key at the top level):**

```json
"referenceState": {
  "convention": "IAPWS-IF97",
  "description": "H=0 and S=0 assigned at the triple point of water",
  "referenceT_K": 273.16,
  "referenceP_Pa": 611.657,
  "referencePhase": "triple-point",
  "assignedH_Jkg": 0.0,
  "assignedS_JkgK": 0.0,
  "source": "IAPWS Release on the IAPWS Industrial Formulation 1997 for the Thermodynamic Properties of Water and Steam (IF97), Table 1"
}
```

### Confirmed reference state — Water/IF97

| Field | Value |
|---|---|
| Convention | `"IAPWS-IF97"` |
| Reference point | Triple point of water |
| T_ref | 273.16 K |
| P_ref | 611.657 Pa |
| Phase | Triple point (liquid/vapor/solid equilibrium) |
| H assigned | 0.0 J/kg |
| S assigned | 0.0 J/(kg·K) |
| U derived | U = H − P/ρ at reference point (follows from H and equation of state) |
| Source | IAPWS-IF97, Table 1; matches CoolProp `"IF97::Water"` reference state |

This matches CoolProp `"IF97::Water"` exactly, so no offset correction is needed between native output and fixture values.

### Confirmed reference state — Air (Lemmon 2000)

| Field | Value |
|---|---|
| Convention | `"NBP"` (normal-boiling-point) |
| Reference point | Saturated liquid at the normal boiling point |
| T_ref | 78.903 K (Lemmon 2000 "Fixed Points for Air") |
| P_ref | 101 325 Pa |
| Phase | Liquid (bubble point) |
| H assigned | 0.0 J/kg |
| S assigned | 0.0 J/(kg·K) |
| Source | CoolProp 7.2.0 `"HEOS::Air"` default datum; NBP fixed point from Lemmon et al. (2000) |

This is the CoolProp `"HEOS::Air"` **default** datum, so native output and
fixtures agree with no offset. Note it differs
from the publication's tabulated ideal-gas fixed-point values
(h₀ = 8649.34 J/mol, s₀ = 194.0 J/(mol·K) at 298.15 K, 101.325 kPa); the
native model applies a recorded datum shift (constants and derivation in
`thermoprops.fluids.airData`), and the publication-datum appendix tables are
recovered by removing that shift (as the transcription-anchor tests do).

### Confirmed reference state — Nitrogen (Span 2000)

| Field | Value |
|---|---|
| Convention | `"CoolProp-default (Span 2000 ideal-gas reference)"` — H/S below are **REPORTED**, not assigned |
| Reference point (characterizing) | Saturated liquid at the normal boiling point |
| T_ref | 77.355 K |
| P_ref | 101 325 Pa |
| Phase | Liquid (saturated) |
| H **reported** | −122 018 J/kg |
| S **reported** | 2 834.18 J/(kg·K) |
| Source | CoolProp 7.2.0 `"HEOS::Nitrogen"` default datum; EOS from Span, Lemmon, Jacobsen, Wagner & Yokozeki (2000) |

Unlike Water and Air, the Nitrogen EOS does **not** assign `H = 0`/`S = 0` at
any simple point — the datum is fixed by the ideal-gas lead constants `a1, a2`,
which were transcribed verbatim from the pinned CoolProp backend (§4h). The
`assignedH_Jkg`/`assignedS_JkgK` values above are therefore **reported** values
that characterize the datum (see "Reported vs. assigned values" above), not
assigned zeros. Because `a1, a2` are taken verbatim, native output sits on
exactly the CoolProp `"HEOS::Nitrogen"` datum and the fixtures agree with no
offset. This reported-value convention is the owner-accepted pattern
(2026-06-16) for the later multiparameter refrigerants as well.

### Confirmed reference state — Carbon dioxide (Span-Wagner 1996)

| Field | Value |
|---|---|
| Convention | `"IIR"` (genuine **assigned** datum, unlike Nitrogen) |
| Reference point | Saturated liquid at 273.15 K |
| T_ref | 273.15 K |
| P_ref | NaN (saturation pressure at 273.15 K) |
| Phase | Liquid (saturated) |
| H assigned | 200 000 J/kg (IIR) |
| S assigned | 1 000 J/(kg·K) (IIR) |
| Source | CoolProp 7.2.0 `"HEOS::CarbonDioxide"` default (IIR) datum; EOS from Span & Wagner (1996), J. Phys. Chem. Ref. Data 25(6), 1509–1596 |

The IIR reference assigns `h = 200 kJ/kg` and `s = 1 kJ/(kg·K)` to the
saturated liquid at 273.15 K.  This is the CoolProp `"HEOS::CarbonDioxide"`
default datum, folded into the ideal-gas lead constants `a1,a2`
(`thermoprops.fluids.co2Data`), so native output and fixtures agree with no
offset.  Unlike Nitrogen, these are true *assigned* values (see "Reported vs.
assigned values" above), so the model reports exactly `h = 200 kJ/kg`,
`s = 1 kJ/(kg·K)` at the reference point.

### Confirmed reference state — Ammonia (Gao 2020)

| Field | Value |
|---|---|
| Convention | `"CoolProp-default (Gao 2020 ideal-gas reference)"` — H/S below are **REPORTED**, not assigned |
| Reference point (characterizing) | Saturated liquid at 273.15 K |
| T_ref | 273.15 K |
| P_ref | NaN (saturation pressure at 273.15 K) |
| Phase | Liquid (saturated) |
| H **reported** | 345 674.939 J/kg |
| S **reported** | 1 483.4915 J/(kg·K) |
| Source | CoolProp 7.2.0 `"HEOS::Ammonia"` default datum; EOS from Gao, Wu, Bell, Harvey & Lemmon (2020), J. Phys. Chem. Ref. Data (BibTeX `Gao-JPCRD-2020`) |

Like Nitrogen (and unlike CO₂'s IIR), the Gao ammonia EOS does **not** assign
`h = 0`/`s = 0` or the IIR values at any simple point — the datum is fixed by
the ideal-gas lead constants `a1,a2`, transcribed verbatim from the pinned
CoolProp backend (§4j).  The `assignedH_Jkg`/`assignedS_JkgK` values above are
therefore **reported** values that characterize the datum (see "Reported vs.
assigned values" above), not assigned zeros.  Because `a1,a2` are taken
verbatim, native output sits on exactly the CoolProp `"HEOS::Ammonia"` datum and
the fixtures agree with no offset.

### Confirmed reference state — Propane (Lemmon 2009)

| Field | Value |
|---|---|
| Convention | `"IIR"` (genuine **assigned** datum, like CO₂) |
| Reference point | Saturated liquid at 273.15 K |
| T_ref | 273.15 K |
| P_ref | NaN (saturation pressure at 273.15 K) |
| Phase | Liquid (saturated) |
| H assigned | 200 000 J/kg (IIR) |
| S assigned | 1 000 J/(kg·K) (IIR) |
| Source | CoolProp 7.2.0 `"HEOS::n-Propane"` default (IIR) datum; EOS from Lemmon, McLinden & Wagner (2009), J. Chem. Eng. Data 54(12), 3141–3180 |

The IIR reference assigns `h = 200 kJ/kg` and `s = 1 kJ/(kg·K)` to the
saturated liquid at 273.15 K.  This is the CoolProp `"HEOS::n-Propane"` default
datum, folded into the ideal-gas lead constants `a1,a2`
(`thermoprops.fluids.propaneData`), so native output and fixtures agree with no
offset.  Like CO₂, these are true *assigned* values (see "Reported vs. assigned
values" above), so the model reports exactly `h = 200 kJ/kg`, `s = 1 kJ/(kg·K)`
at the reference point.

### Confirmed reference state — Isobutane (Bücker-Wagner 2006)

| Field | Value |
|---|---|
| Convention | `"IIR"` (genuine **assigned** datum, like CO₂/Propane) |
| Reference point | Saturated liquid at 273.15 K |
| T_ref | 273.15 K |
| P_ref | NaN (saturation pressure at 273.15 K) |
| Phase | Liquid (saturated) |
| H assigned | 200 000 J/kg (IIR) |
| S assigned | 1 000 J/(kg·K) (IIR) |
| Source | CoolProp 7.2.0 `"HEOS::IsoButane"` default (IIR) datum; EOS from Bücker & Wagner (2006), J. Phys. Chem. Ref. Data 35(2), 929–1019 |

The IIR reference assigns `h = 200 kJ/kg` and `s = 1 kJ/(kg·K)` to the
saturated liquid at 273.15 K.  This is the CoolProp `"HEOS::IsoButane"` default
datum.  Unlike Propane (which has no offset term), the pinned isobutane `alpha0`
carries an `IdealGasHelmholtzEnthalpyEntropyOffset` term; as for CO₂ it is
**folded** into the ideal-gas lead constants `a1,a2`
(`thermoprops.fluids.isobutaneData`), so native output and fixtures agree with
no offset.  Like CO₂/Propane these are true *assigned* values, so the model
reports exactly `h = 200 kJ/kg`, `s = 1 kJ/(kg·K)` at the reference point.

### Confirmed reference state — R134a (Tillner-Roth-Baehr 1994)

| Field | Value |
|---|---|
| Convention | `"IIR"` (genuine **assigned** datum, like CO₂/Propane/Isobutane) |
| Reference point | Saturated liquid at 273.15 K |
| T_ref | 273.15 K |
| P_ref | NaN (saturation pressure at 273.15 K) |
| Phase | Liquid (saturated) |
| H assigned | 200 000 J/kg (IIR) |
| S assigned | 1 000 J/(kg·K) (IIR) |
| Source | CoolProp 7.2.0 `"HEOS::R134a"` default (IIR) datum; EOS from Tillner-Roth & Baehr (1994), J. Phys. Chem. Ref. Data 23(5), 657–729 |

The IIR reference assigns `h = 200 kJ/kg` and `s = 1 kJ/(kg·K)` to the
saturated liquid at 273.15 K.  This is the CoolProp `"HEOS::R134a"` default
datum.  Unlike Isobutane (which folds an `EnthalpyEntropyOffset` term), the
pinned R134a `alpha0` carries the datum directly in the ideal-gas lead constants
`a1,a2` (`thermoprops.fluids.r134aData`), so native output and fixtures agree
with no offset.  Like CO₂/Propane/Isobutane these are true *assigned* values, so
the model reports exactly `h = 200 kJ/kg`, `s = 1 kJ/(kg·K)` at the reference
point.

### Confirmed reference state — R32 (Tillner-Roth-Yokozeki 1997)

| Field | Value |
|---|---|
| Convention | `"IIR"` (genuine **assigned** datum, like CO₂/Propane/Isobutane/R134a) |
| Reference point | Saturated liquid at 273.15 K |
| T_ref | 273.15 K |
| P_ref | NaN (saturation pressure at 273.15 K) |
| Phase | Liquid (saturated) |
| H assigned | 200 000 J/kg (IIR) |
| S assigned | 1 000 J/(kg·K) (IIR) |
| Source | CoolProp 7.2.0 `"HEOS::R32"` default (IIR) datum; EOS from Tillner-Roth & Yokozeki (1997), J. Phys. Chem. Ref. Data 26(6), 1273–1328 |

The IIR reference assigns `h = 200 kJ/kg` and `s = 1 kJ/(kg·K)` to the saturated
liquid at 273.15 K.  This is the CoolProp `"HEOS::R32"` default datum, carried
directly in the ideal-gas lead constants `a1,a2`
(`thermoprops.fluids.r32Data`; no separate `EnthalpyEntropyOffset` term), so
native output and fixtures agree with no offset.  Like CO₂/Propane/Isobutane/
R134a these are true *assigned* values, so the model reports exactly
`h = 200 kJ/kg`, `s = 1 kJ/(kg·K)` at the reference point.

### Confirmed reference state — R1234yf (Richter-McLinden-Lemmon 2011)

| Field | Value |
|---|---|
| Convention | `"IIR"` (genuine **assigned** datum, like CO₂/Propane/Isobutane/R134a/R32) |
| Reference point | Saturated liquid at 273.15 K |
| T_ref | 273.15 K |
| P_ref | NaN (saturation pressure at 273.15 K) |
| Phase | Liquid (saturated) |
| H assigned | 200 000 J/kg (IIR) |
| S assigned | 1 000 J/(kg·K) (IIR) |
| Source | CoolProp 7.2.0 `"HEOS::R1234yf"` default (IIR) datum; EOS from Richter, McLinden & Lemmon (2011), J. Chem. Eng. Data 56(7), 3254–3264 |

The IIR reference assigns `h = 200 kJ/kg` and `s = 1 kJ/(kg·K)` to the saturated
liquid at 273.15 K.  This is the CoolProp `"HEOS::R1234yf"` default datum,
carried directly in the ideal-gas lead constants `a1,a2`
(`thermoprops.fluids.r1234yfData`; no separate `EnthalpyEntropyOffset` term), so
native output and fixtures agree with no offset.  Like CO₂/Propane/Isobutane/
R134a/R32 these are true *assigned* values, so the model reports exactly
`h = 200 kJ/kg`, `s = 1 kJ/(kg·K)` at the reference point.

### Adding a future fluid

When a new fluid is added, its implementer must:
1. Identify the industry-standard reference state for that fluid class.
2. Populate all required `referenceState` fields in the registry entry.
3. Ensure the Python fixture generator (`tests/generate_coolprop_reference.py`) records the same `referenceState` block in every fixture file for that fluid.
4. Document the choice in the fluid's implementation notes and flag any known incompatibilities with Water's reference state (relevant if a user ever subtracts cross-fluid enthalpies).

## 7a. Validated regions and numerical tolerance contract

### Confirmed fluid regions for Water/IF97

All standard IF97 fluid regions are in scope for implementation and validation:

| Region | Description | Notes |
|---|---|---|
| Liquid | Compressed (subcooled) liquid | Full IF97 region 1 |
| Two-phase | Liquid–vapor mixture | Saturation curve; quality 0 ≤ Q ≤ 1 |
| Superheated vapor | Gas above saturation | IF97 region 2; upper limit several thousand K |
| Supercritical | Above critical point (T > 647.096 K, P > 22.064 MPa) | IF97 region 2 and region 3 as applicable |
| Saturation boundary | Saturated liquid (Q=0) and saturated vapor (Q=1) | IF97 saturation equations |

IF97 region 5 (high-temperature steam, above ~1073 K) may also be implemented if the equations are straightforward; decision deferred to implementation review.

### Numerical tolerance policy

| Region | Relative tolerance target | Absolute fallback |
|---|---|---|
| Liquid and two-phase | ≤ 1 % of CoolProp `"IF97::Water"` reference value | Use when reference value is near zero |
| Superheated vapor (up to ~3000 K) | ≤ 1 % of CoolProp `"IF97::Water"` reference value | Use when reference value is near zero |
| Supercritical | ≤ 1 % of CoolProp `"IF97::Water"` reference value | Near-critical behavior may require separate review |

**Escalation rule:** If 1 % relative tolerance cannot be achieved for a region or property with a correct IF97 implementation, the implementer must stop, report the specific failing cases and actual deviations, and ask the owner for revised tolerance guidance before proceeding. Do not silently widen tolerances.

Absolute tolerances for near-zero reference values must be proposed by the implementer and approved by the owner before fixture generation.

### Native vs CoolProp audit (development only)

The fixtures check a small set of chosen states. The audit compares the native Helmholtz equation of state with CoolProp on a full `(T,P)` grid, by default 21 × 21 points around the critical point. It covers every registered fluid except Water. It is a manual report, not part of the test suite: it does not pass or fail, and `runtests` does not run it.

1. In MATLAB, export the native grid:

   ```matlab
   addpath("tpmat"); addpath("tests");
   f = export_native_grid("R32")
   ```

2. In a terminal, compare it with CoolProp, using the path from step 1:

   ```
   pip install CoolProp==7.2.0
   python tests/audit_native_vs_coolprop.py --native <path>
   ```

The report gives the worst deviation for `D`, `H`, `S`, `U` and `C`, and lists the points above 1 %. Two things to know when reading it:

- The exporter bypasses the exclusion-band and melting-line guards, so it can report states that `FluidProps` rejects.
- A single flagged point exactly at the critical point is expected, because `C` diverges there. A cluster of flagged points is a real accuracy gap.

## 8. MATLAB documentation requirements

Claude shall check implementation choices against official MathWorks documentation for:
- `arguments` validation blocks;
- namespaces (`+thermoprops`);
- `jsonencode`/`jsondecode`;
- persistent variables;
- function-based `matlab.unittest` tests and `runtests`;
- `error`/`MException` behavior;
- path handling if setup code is added.

Do not introduce advanced project packaging or optional testing products just to implement the first verified slice.

## 9. Reference fixture contract

A fixture generated using Python/CoolProp should contain at minimum:

```json
{
  "fixtureSchemaVersion": 1,
  "referenceLibrary": "CoolProp",
  "referenceLibraryVersion": "<recorded at generation time>",
  "fluid": "IF97::Water",
  "unitSystem": "SI",
  "cases": [
    {
      "id": "example_case",
      "outputKey": "H",
      "inputKey1": "T",
      "inputValue1": 500.0,
      "inputKey2": "P",
      "inputValue2": 1000000.0,
      "expectedValue": "<generated>",
      "relativeTolerance": "<owner-approved>",
      "absoluteTolerance": "<owner-approved>",
      "regionLabel": "<approved description>"
    }
  ]
}
```

Numeric expected values shall be generated and reviewed, not invented in documentation.

The fixtures are generated by `tests/generate_coolprop_reference.py`, a development-only script that needs Python and CoolProp 7.2.0. It writes one fluid per run:

```
pip install CoolProp==7.2.0
python tests/generate_coolprop_reference.py --fluid air --output build/air_lemmon2000_reference.json
```

Without `--output` it overwrites that fluid's file in `tests/fixtures/`. To review changes first, pass `--output` and compare the two files. Expect tiny floating-point differences (around 1e-12 relative or less) between machines.

`co2_criticalregion_reference.json` is the one exception. It comes from its own script, `tests/generate_co2_criticalregion_reference.py`.
