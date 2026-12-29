function value = CarbonDioxide(outputKey, inputKey1, inputValue1, inputKey2, inputValue2)
% thermoprops.fluids.CarbonDioxide  Native CO2 property model (Span-Wagner 1996, SI in/out).
%
%   value = thermoprops.fluids.CarbonDioxide(outputKey, inputKey1, inputValue1, ...
%                                            inputKey2, inputValue2)
%
%   Self-contained SI-in / SI-out pure-fluid model for carbon dioxide, evaluated
%   through the data-driven thermoprops.helmholtz engine.  All numeric inputs and
%   the returned value are SI (T in K, P in Pa, D in kg/m^3, H/U in J/kg,
%   S/C in J/(kg*K)).  No unit-system logic lives here; the public boundary
%   (PropsSI) performs all USCS<->SI conversion.
%
%   CO2 is a full-dome framework fluid (true saturation line), so it supports
%   vapor quality (Q) and two-phase mixtures, computed from the equation of
%   state itself (EOS-consistent Maxwell construction,
%   thermoprops.helmholtz.saturationT).
%
%   COMPLETE EOS.  All 42 Span-Wagner residual terms are evaluated, including the
%   three nonanalytic critical-region terms, so the critical region is in scope.
%   Only a 2 mK by 400 Pa rectangle around the critical point itself, where cp
%   diverges, raises ThermoPropsMAT:OutOfRange (data.criticalBand).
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
%   Span, R., and Wagner, W. (1996), "A New Equation of State for Carbon
%   Dioxide ...", J. Phys. Chem. Ref. Data 25(6), 1509-1596.  Coefficients
%   transcribed from CoolProp 7.2.0 "HEOS::CarbonDioxide" (the pinned validation
%   backend); see thermoprops.fluids.co2Data for provenance.  Reference state:
%   IIR (h = 200 kJ/kg, s = 1 kJ/(kg*K) for saturated liquid at 273.15 K), the
%   CoolProp default datum; native output and fixtures agree with no offset.
%
%   Validity (Span-Wagner / CoolProp range)
%     216.592 K <= T <= 2000 K, 0 < P <= 800 MPa, fluid side of the melting
%     line.  Saturation/two-phase: 216.592 K <= Tsat < 304.127 K (triple point
%     to just below Tc = 304.1282 K).  Sublimation (T < triple point) is out of
%     scope.  The critical-point guard 304.127 K <= T <= 304.129 K AND
%     7.3771 MPa <= P <= 7.3775 MPa raises ThermoPropsMAT:OutOfRange.
%
%   Errors thrown
%     ThermoPropsMAT:UnsupportedInputPair  – unsupported pair
%     ThermoPropsMAT:OutOfRange            – outside envelope, solid region,
%                                            critical-point guard, saturation
%                                            outside the dome, or no state
%                                            matches the inversion inputs
%     ThermoPropsMAT:NoImplementedModel    – cp (C) requested on the dome
%
%   Implementation note (TASK-021)
%   ------------------------------
%   The full-dome dispatch, saturation/two-phase, inversion, guard, and output
%   logic is shared with the other framework fluids and lives in
%   thermoprops.fluids.frameworkFluid.  This wrapper only supplies CO2's data
%   function; all CO2-specific behaviour (validity envelope, melting line,
%   critical-point guard, reference state) is declared in
%   thermoprops.fluids.co2Data.
%
%   See also PropsSI, thermoprops.fluids.frameworkFluid,
%            thermoprops.helmholtz.saturationT,
%            thermoprops.helmholtz.densityTPsat, thermoprops.inversion.solvePair,
%            thermoprops.fluids.co2Data

    value = thermoprops.fluids.frameworkFluid(@thermoprops.fluids.co2Data, ...
        outputKey, inputKey1, inputValue1, inputKey2, inputValue2);
end
