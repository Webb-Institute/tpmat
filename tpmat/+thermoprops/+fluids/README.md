# Fluid model modules

Each file in this package implements one native MATLAB fluid model (a coefficient
`*Data.m` file plus a thin wrapper, or a self-contained model such as `WaterIF97.m`).
Files are added here only through an approved change with documented validation.

## Adding a new fluid

1. Document model basis, validity range, and reference-state convention.
2. Register the fluid in `+thermoprops/fluidRegistry.m`.
3. Generate CoolProp reference fixtures under `tests/fixtures/`.
4. Implement the `.m` model here; it must accept SI inputs and return SI outputs.
5. Add MATLAB tests that compare against the fixed fixtures.
