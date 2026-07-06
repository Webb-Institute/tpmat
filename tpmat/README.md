# MATLAB Runtime Distribution Folder

This folder contains the **entire** native-MATLAB code required by an end user.
Install by adding it to the MATLAB path:

```matlab
addpath("path/to/thermopropsmat/tpmat")
h = FluidProps("H", "T", 500, "P", 1.0e6, "Water");   % SI
```

Native MATLAB only — no Python, CoolProp, MEX, Java, .NET, web calls, Simulink, or
optional toolboxes at runtime. Requires base MATLAB R2019b or newer.

## Public entry points

| File | Purpose |
|---|---|
| `FluidProps.m` | Primary property-query function; 6 args + optional 7th unit-system arg (`"SI"` default / `"US"`). |
| `PropsSI.m` | SI-only compatibility alias for the CoolProp convention; forwards to `FluidProps(..., "SI")`. |
| `FluidState.m` | Returns all supported properties (`T,P,D,H,S,U,C,Q`) at one state point as a struct. |
| `PropsConfig.m` | Session configuration helper (unit-system default, memoization cache); not a property API. |

## Internal namespace

- `+thermoprops/` — dispatch, validation, unit conversion, configuration, the
  fluid registry, the memoization cache, and the inversion layer.
- `+thermoprops/+helmholtz/` — the multiparameter Helmholtz-energy EOS engine.
- `+thermoprops/+fluids/` — per-fluid coefficient data and model wrappers.

A MATLAB namespace folder begins with `+`; users add only the `tpmat/` folder to
their path.

## Supported fluids

Water (IAPWS-IF97), Air (Lemmon 2000 pseudo-pure, single-phase), and the full-dome
framework fluids: Nitrogen, CO₂, Ammonia, Propane, Isobutane, R134a, R32, R1234yf,
R22, R12, R143a, R152a, R1234ze(E), R23. Per-fluid validity ranges, sources,
reference states, and limitations are documented in `docs/API_AND_UNITS.md` (and
the release user guide).

## Examples

Runnable example scripts live in the top-level `examples/` folder (outside the
installed library path), including manual property samplers (`demoAir.m`,
`demoWaterIF97.m`).
