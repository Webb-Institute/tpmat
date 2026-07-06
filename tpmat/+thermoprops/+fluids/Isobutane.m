function value = Isobutane(outputKey, inputKey1, inputValue1, inputKey2, inputValue2)
% thermoprops.fluids.Isobutane  Native isobutane property model (Bucker-Wagner 2006, SI in/out).
%
%   value = thermoprops.fluids.Isobutane(outputKey, inputKey1, inputValue1, ...
%                                        inputKey2, inputValue2)
%
%   Self-contained SI-in / SI-out pure-fluid model for isobutane (R-600a),
%   evaluated through the data-driven thermoprops.helmholtz engine via the
%   shared full-dome driver thermoprops.fluids.frameworkFluid.  All numeric
%   inputs and the returned value are SI (T in K, P in Pa, D in kg/m^3, H/U in
%   J/kg, S/C in J/(kg*K)).  No unit-system logic lives here; the public
%   boundary (PropsSI) performs all USCS<->SI conversion.
%
%   Isobutane is a FULL-DOME framework fluid (true saturation line), so it
%   supports vapor quality (Q) and two-phase mixtures, computed from the
%   equation of state itself (EOS-consistent Maxwell construction).  Its
%   residual uses only power/exponential and Gaussian term families (no GaoB,
%   no nonanalytic critical-region terms), so the engine evaluates the COMPLETE
%   EOS — there is no omitted-term exclusion band (contrast CO2).  CoolProp
%   7.2.0 declares no melting line for isobutane, so no melting/solid-region
%   guard is applied.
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
%   Bucker & Wagner (2006), "Reference Equations of State for the Thermodynamic
%   Properties of Fluid Phase n-Butane and Isobutane", J. Phys. Chem. Ref. Data
%   35(2), 929-1019.  Coefficients transcribed from CoolProp 7.2.0
%   "HEOS::IsoButane" (the pinned validation backend); see
%   thermoprops.fluids.isobutaneData for provenance.  Reference state: IIR
%   (h = 200 kJ/kg, s = 1 kJ/(kg*K) at the saturated liquid at 273.15 K), the
%   CoolProp default datum folded into the ideal-gas lead constants; native
%   output and fixtures agree with no offset.
%
%   Validity (Bucker-Wagner 2006 / CoolProp range)
%     113.73 K <= T <= 575 K, 0 < P <= 35 MPa.  Saturation/two-phase: triple
%     point to critical point (113.73 K <= Tsat < 407.817 K).  Outside ->
%     ThermoPropsMAT:OutOfRange.
%
%   Implementation note (TASK-016 / TASK-021)
%   -----------------------------------------
%   The full-dome dispatch, saturation/two-phase, inversion, guard, and output
%   logic is shared with the other framework fluids and lives in
%   thermoprops.fluids.frameworkFluid.  This wrapper only supplies isobutane's
%   data function; all isobutane-specific behaviour (validity envelope, no
%   melting line, reference state) is declared in
%   thermoprops.fluids.isobutaneData.
%
%   See also PropsSI, thermoprops.fluids.frameworkFluid,
%            thermoprops.helmholtz.saturationT,
%            thermoprops.helmholtz.densityTPsat, thermoprops.inversion.solvePair,
%            thermoprops.fluids.isobutaneData

    value = thermoprops.fluids.frameworkFluid(@thermoprops.fluids.isobutaneData, ...
        outputKey, inputKey1, inputValue1, inputKey2, inputValue2);
end
