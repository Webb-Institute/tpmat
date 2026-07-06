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
%   NONANALYTIC CRITICAL-REGION TERMS OMITTED.  The Span-Wagner CO2 EOS contains
%   three nonanalytic terms that the current Helmholtz engine does not implement
%   (see thermoprops.fluids.co2Data).  Dropping them keeps D, H, S, U within 1 %
%   of CoolProp over the whole surface but degrades cp near the critical point.
%   A conservative near-critical exclusion band (data.criticalBand) raises
%   ThermoPropsMAT:OutOfRange for ALL queries whose state lies inside it, so no
%   value outside the validated 1 % envelope is returned.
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
%     line.  Saturation/two-phase: triple point up to the near-critical band
%     (216.592 K <= Tsat < ~296 K reachable; the top of the dome is in the
%     critical band).  Sublimation (T < triple point) is out of scope.
%     The near-critical band 296 K <= T <= 316 K AND 6.6 MPa <= P <= 10.0 MPa
%     raises ThermoPropsMAT:OutOfRange.
%
%   Errors thrown
%     ThermoPropsMAT:UnsupportedInputPair  – unsupported pair
%     ThermoPropsMAT:OutOfRange            – outside envelope, solid region,
%                                            near-critical band, saturation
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
%   near-critical exclusion band, reference state) is declared in
%   thermoprops.fluids.co2Data.
%
%   See also PropsSI, thermoprops.fluids.frameworkFluid,
%            thermoprops.helmholtz.saturationT,
%            thermoprops.helmholtz.densityTPsat, thermoprops.inversion.solvePair,
%            thermoprops.fluids.co2Data

    value = thermoprops.fluids.frameworkFluid(@thermoprops.fluids.co2Data, ...
        outputKey, inputKey1, inputValue1, inputKey2, inputValue2);
end
