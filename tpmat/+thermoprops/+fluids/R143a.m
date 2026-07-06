function value = R143a(outputKey, inputKey1, inputValue1, inputKey2, inputValue2)
% thermoprops.fluids.R143a  Native R143a property model (Lemmon-Jacobsen 2000, SI in/out).
%
%   value = thermoprops.fluids.R143a(outputKey, inputKey1, inputValue1, ...
%                                    inputKey2, inputValue2)
%
%   Self-contained SI-in / SI-out pure-fluid model for R143a (1,1,1-trifluoro-
%   ethane, CF3CH3, HFC-143a), evaluated through the data-driven
%   thermoprops.helmholtz engine via the shared full-dome driver
%   thermoprops.fluids.frameworkFluid.  All numeric inputs and the returned value
%   are SI (T in K, P in Pa, D in kg/m^3, H/U in J/kg, S/C in J/(kg*K)).  No
%   unit-system logic lives here; the public boundary (PropsSI/FluidProps)
%   performs all USCS<->SI conversion.
%
%   R143a is a FULL-DOME framework fluid (true saturation line), so it supports
%   vapor quality (Q) and two-phase mixtures, computed from the equation of
%   state itself (EOS-consistent Maxwell construction).  Its residual uses only
%   power/exponential term families (17 terms; no Gaussian, no GaoB, no
%   nonanalytic critical-region terms), so the engine evaluates the COMPLETE EOS
%   — there is no omitted-term exclusion band (contrast CO2).  CoolProp 7.2.0
%   declares no melting line for R143a, so no melting/solid-region guard is
%   applied.  The EOS reduces on the critical point itself (like R32, unlike
%   R134a), so the native dome reaches the true critical with no wider
%   near-critical exclusion.
%
%   Supported input pairs (either key order)
%     (T, P)                  single-phase forward evaluation
%     (P, Q), (T, Q)          saturation / two-phase mixture (0 <= Q <= 1)
%     (P, X), (T, X)          anchored 1-D inversion, X in {D,H,S,U}, with
%                             automatic two-phase handoff (P-anchor)
%     (X1, X2)                two-unknown inversion, both in {D,H,S,U}
%                             (single-phase scope)
%
%   Supported output keys (canonical, after alias resolution)
%     D, H, S, U, C, Q   (T and P returned as trivial pass-through)
%     C (cp) is undefined on the two-phase dome -> ThermoPropsMAT:NoImplementedModel.
%     Q from a single-phase anchored/(T,P) state is NaN.
%
%   Source basis
%   ------------
%   Lemmon & Jacobsen (2000), "An International Standard Formulation for the
%   Thermodynamic Properties of 1,1,1-Trifluoroethane (HFC-143a)", J. Phys.
%   Chem. Ref. Data 29(4), 521-552.  Coefficients transcribed from CoolProp
%   7.2.0 "HEOS::R143a" (the pinned validation backend); see
%   thermoprops.fluids.r143aData for provenance, including the conversion of
%   CoolProp's CP0PolyT ideal-gas heat-capacity term into the engine's generic
%   alpha0 form (verified against CoolProp alpha0() to ~7e-15).  Reference state:
%   IIR (h = 200 kJ/kg, s = 1 kJ/(kg*K) at the saturated liquid at 273.15 K), the
%   CoolProp default datum carried by the ideal-gas lead/offset constants; native
%   output and fixtures agree with no offset.
%
%   Validity (Lemmon-Jacobsen 2000 / CoolProp range)
%     161.34 K <= T <= 650 K, 0 < P <= 150 MPa (single-phase forward/inversion).
%     Saturation/two-phase: triple point to the critical point
%     (161.34 K <= Tsat < 345.857 K).  At/above the critical point and the
%     immediate near-critical region (merged density roots) ->
%     ThermoPropsMAT:OutOfRange.
%
%   Implementation note (TASK-026 / TASK-021)
%   -----------------------------------------
%   The full-dome dispatch, saturation/two-phase, inversion, guard, and output
%   logic is shared with the other framework fluids and lives in
%   thermoprops.fluids.frameworkFluid.  This wrapper only supplies R143a's data
%   function; all R143a-specific behaviour (validity envelope, no melting line,
%   reference state) is declared in thermoprops.fluids.r143aData.
%
%   See also PropsSI, FluidProps, thermoprops.fluids.frameworkFluid,
%            thermoprops.helmholtz.saturationT,
%            thermoprops.helmholtz.densityTPsat, thermoprops.inversion.solvePair,
%            thermoprops.fluids.r143aData

    value = thermoprops.fluids.frameworkFluid(@thermoprops.fluids.r143aData, ...
        outputKey, inputKey1, inputValue1, inputKey2, inputValue2);
end
