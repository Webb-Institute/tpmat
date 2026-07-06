# ThermoPropsMAT examples

Runnable engineering examples for the ThermoPropsMAT native-MATLAB property
library. Every script here uses **only the public API** — `FluidProps`,
`PropsSI`, `FluidState`, and `PropsConfig` — with the `tpmat/` folder on the
path. None of them add cycle or process functions to the shipped library; the
cycle bookkeeping lives in local subfunctions inside each example script
(the library ships properties only, not cycles).

## Running

```matlab
addpath("tpmat");      % put the library on the path
addpath("examples");    % (optional) so the scripts are callable by name
rankineSuperheated      % run any example below
```

Each example is a function (no input arguments). It prints a state/result table
to the command window and draws base-MATLAB figures. All calculations are in SI
(the library default); a couple of scripts also show the per-call `"US"`
switch. The thermodynamic models are real-fluid equations of state, so the
air-standard cycles use the actual `Air` Helmholtz EOS (temperature-dependent
`cp`, real-gas `u`/`h`), **not** a constant-`cp` ideal-gas shortcut — that is
itself part of the demonstration.

## Example index

| Script | Demonstrates | Fluid(s) |
|---|---|---|
| `rankineSuperheated.m` | Superheated Rankine cycle: boiler/turbine/condenser/pump, superheat, turbine isentropic efficiency, thermal efficiency, T–s diagram | Water |
| `rankineRegeneration.m` | Rankine with vs. without an open feedwater heater (regeneration); extraction fraction and efficiency gain | Water |
| `braytonGasTurbine.m` | Open air-standard Brayton (gas turbine): pressure ratio, compressor/turbine isentropic efficiencies, back-work ratio, thermal efficiency | Air |
| `braytonEnhancements.m` | Brayton with/without regeneration, intercooling, and reheat | Air |
| `airStandardPistonCycles.m` | Otto, Diesel, and Dual air-standard piston cycles side by side | Air |
| `pistonCycleCompressionSweep.m` | Thermal efficiency of Otto / Diesel / Dual swept over compression ratio | Air |
| `vaporCompressionRefrigeration.m` | Vapor-compression refrigerator: two-phase evaporator + superheated discharge, COP, T–s diagram | R134a |
| `vaporCompressionHeatPump.m` | Vapor-compression heat pump: heating COP, comparison to the refrigerator | R134a |
| `lindeHampsonLiquefaction.m` | Cryogenic Linde–Hampson liquefaction: Joule–Thomson expansion into the dome, liquid yield | Nitrogen |
| `failureAndEdgeDemos.m` | The error contract: out-of-range, `cp` undefined on the dome, unsupported input pair, unknown fluid/key | mixed |

## Notes and caveats

- The air-standard piston cycles model isentropic compression/expansion by
  holding entropy fixed across a known volume (density) ratio and solving the
  EOS for the end state — the same `(D,S)` / `(T,D)` inversions the library
  exposes publicly. Because `Air` is a pseudo-pure single-phase model, these
  cycles stay in the gas region.
- The Linde–Hampson yield uses the standard first-law balance around the
  heat-exchanger/throttle/separator control volume; it is an *ideal* yield
  (no heat leak, ideal counterflow recuperation).
- `failureAndEdgeDemos.m` deliberately triggers errors to show the identifier
  contract — seeing `ThermoPropsMAT:OutOfRange` etc. printed there is the
  expected, correct result, not a bug.
</content>
</invoke>
