function value = Propane(outputKey, inputKey1, inputValue1, inputKey2, inputValue2)
% thermoprops.fluids.Propane  Native propane property model (Lemmon 2009, SI in/out).
%
%   value = thermoprops.fluids.Propane(outputKey, inputKey1, inputValue1, ...
%                                      inputKey2, inputValue2)
%
%   Self-contained SI-in / SI-out pure-fluid model for propane (R-290),
%   evaluated through the data-driven thermoprops.helmholtz engine via the
%   shared full-dome driver thermoprops.fluids.frameworkFluid.  All numeric
%   inputs and the returned value are SI (T in K, P in Pa, D in kg/m^3, H/U in
%   J/kg, S/C in J/(kg*K)).  No unit-system logic lives here; the public
%   boundary (PropsSI) performs all USCS<->SI conversion.
%
%   Propane is a FULL-DOME framework fluid (true saturation line), so it
%   supports vapor quality (Q) and two-phase mixtures, computed from the
%   equation of state itself (EOS-consistent Maxwell construction).  Its
%   residual uses only power/exponential and Gaussian term families (no GaoB,
%   no nonanalytic critical-region terms), so the engine evaluates the COMPLETE
%   EOS — there is no omitted-term exclusion band (contrast CO2).  CoolProp
%   7.2.0 declares no melting line for propane, so no melting/solid-region guard
%   is applied.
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
%   Lemmon, McLinden & Wagner (2009), "Thermodynamic Properties of Propane.
%   III.  A Reference Equation of State ...", J. Chem. Eng. Data 54(12),
%   3141-3180.  Coefficients transcribed from CoolProp 7.2.0 "HEOS::n-Propane"
%   (the pinned validation backend); see thermoprops.fluids.propaneData for
%   provenance.  Reference state: IIR (h = 200 kJ/kg, s = 1 kJ/(kg*K) at the
%   saturated liquid at 273.15 K), the CoolProp default datum folded into the
%   ideal-gas lead constants; native output and fixtures agree with no offset.
%
%   Validity (Lemmon 2009 / CoolProp range)
%     85.525 K <= T <= 650 K, 0 < P <= 1000 MPa.  Saturation/two-phase: triple
%     point to critical point (85.525 K <= Tsat < 369.89 K).  Outside ->
%     ThermoPropsMAT:OutOfRange.
%
%   Implementation note (TASK-015 / TASK-021)
%   -----------------------------------------
%   The full-dome dispatch, saturation/two-phase, inversion, guard, and output
%   logic is shared with the other framework fluids and lives in
%   thermoprops.fluids.frameworkFluid.  This wrapper only supplies propane's
%   data function; all propane-specific behaviour (validity envelope, no melting
%   line, reference state) is declared in thermoprops.fluids.propaneData.
%
%   See also PropsSI, thermoprops.fluids.frameworkFluid,
%            thermoprops.helmholtz.saturationT,
%            thermoprops.helmholtz.densityTPsat, thermoprops.inversion.solvePair,
%            thermoprops.fluids.propaneData

    value = thermoprops.fluids.frameworkFluid(@thermoprops.fluids.propaneData, ...
        outputKey, inputKey1, inputValue1, inputKey2, inputValue2);
end
