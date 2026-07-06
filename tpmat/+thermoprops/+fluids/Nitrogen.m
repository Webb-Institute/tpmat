function value = Nitrogen(outputKey, inputKey1, inputValue1, inputKey2, inputValue2)
% thermoprops.fluids.Nitrogen  Native nitrogen property model (Span 2000, SI in/out).
%
%   value = thermoprops.fluids.Nitrogen(outputKey, inputKey1, inputValue1, ...
%                                       inputKey2, inputValue2)
%
%   Self-contained SI-in / SI-out pure-fluid model for nitrogen, evaluated
%   through the data-driven thermoprops.helmholtz engine.  All numeric inputs
%   and the returned value are SI (T in K, P in Pa, D in kg/m^3, H/U in J/kg,
%   S/C in J/(kg*K)).  No unit-system logic lives here; the public boundary
%   (PropsSI) performs all USCS<->SI conversion.
%
%   Nitrogen is the first FULL-DOME framework fluid: it has a true saturation
%   line, so unlike pseudo-pure Air it supports vapor quality (Q) and two-phase
%   mixture states.  The saturation curve is computed from the equation of
%   state itself (EOS-consistent Maxwell construction,
%   thermoprops.helmholtz.saturationT), not from an ancillary fit.
%
%   Supported input pairs (either key order)
%     (T, P)                  single-phase forward evaluation
%     (P, Q), (T, Q)          saturation / two-phase mixture (0 <= Q <= 1)
%     (P, X), (T, X)          anchored 1-D inversion, X in {D,H,S,U}, with
%                             automatic two-phase handoff (constraint inside the
%                             dome returns the mixture state and quality)
%     (X1, X2)                two-unknown inversion, both in {D,H,S,U}
%                             (single-phase scope)
%
%   Supported output keys (canonical, after alias resolution)
%     D, H, S, U, C, Q   (T and P returned as trivial pass-through)
%     C (cp) is undefined on the two-phase dome -> ThermoPropsMAT:NoImplementedModel.
%     Q from a single-phase anchored/(T,P) state is NaN (see docs §4b/§4h).
%
%   Source basis
%   ------------
%   Span, Lemmon, Jacobsen, Wagner & Yokozeki (2000), "A Reference Equation of
%   State for the Thermodynamic Properties of Nitrogen for Temperatures from
%   63.151 to 1000 K and Pressures to 2200 MPa", J. Phys. Chem. Ref. Data
%   29(6), 1361-1433.  Coefficients transcribed from the CoolProp 7.2.0
%   "HEOS::Nitrogen" data (the pinned validation backend); see
%   thermoprops.fluids.nitrogenData for provenance and the owner-review note.
%   Reference state: CoolProp "HEOS::Nitrogen" default datum (encoded in the
%   ideal-gas lead constants; native output and fixtures agree with no offset).
%
%   Validity (Span-2000 publication range)
%     63.151 K <= T <= 2000 K, 0 < P <= 2200 MPa, fluid side of the melting
%     line.  Saturation/two-phase: triple point to critical point
%     (63.151 K <= Tsat < 126.192 K).  Outside -> ThermoPropsMAT:OutOfRange.
%
%   Errors thrown
%     ThermoPropsMAT:UnsupportedInputPair  – unsupported pair
%     ThermoPropsMAT:OutOfRange            – outside envelope, solid region,
%                                            saturation outside the dome, or no
%                                            state matches the inversion inputs
%     ThermoPropsMAT:NoImplementedModel    – cp (C) requested on the dome
%
%   Implementation note (TASK-021)
%   ------------------------------
%   The full-dome dispatch, saturation/two-phase, inversion, guard, and output
%   logic is shared with the other framework fluids and lives in
%   thermoprops.fluids.frameworkFluid.  This wrapper only supplies nitrogen's
%   data function; all nitrogen-specific behaviour (validity envelope, melting
%   line, reference state) is declared in thermoprops.fluids.nitrogenData.
%
%   See also PropsSI, thermoprops.fluids.frameworkFluid,
%            thermoprops.helmholtz.saturationT,
%            thermoprops.helmholtz.densityTPsat, thermoprops.inversion.solvePair,
%            thermoprops.fluids.nitrogenData

    value = thermoprops.fluids.frameworkFluid(@thermoprops.fluids.nitrogenData, ...
        outputKey, inputKey1, inputValue1, inputKey2, inputValue2);
end
