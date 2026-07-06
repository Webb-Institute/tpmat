function value = R134a(outputKey, inputKey1, inputValue1, inputKey2, inputValue2)
% thermoprops.fluids.R134a  Native R134a property model (Tillner-Roth & Baehr 1994, SI in/out).
%
%   value = thermoprops.fluids.R134a(outputKey, inputKey1, inputValue1, ...
%                                    inputKey2, inputValue2)
%
%   Self-contained SI-in / SI-out pure-fluid model for R134a
%   (1,1,1,2-tetrafluoroethane, HFC-134a), evaluated through the data-driven
%   thermoprops.helmholtz engine via the shared full-dome driver
%   thermoprops.fluids.frameworkFluid.  All numeric inputs and the returned
%   value are SI (T in K, P in Pa, D in kg/m^3, H/U in J/kg, S/C in J/(kg*K)).
%   No unit-system logic lives here; the public boundary (PropsSI/FluidProps)
%   performs all USCS<->SI conversion.
%
%   R134a is a FULL-DOME framework fluid (true saturation line), so it supports
%   vapor quality (Q) and two-phase mixtures, computed from the equation of
%   state itself (EOS-consistent Maxwell construction).  Its residual uses only
%   power/exponential term families (no Gaussian, no GaoB, no nonanalytic
%   critical-region terms), so the engine evaluates the COMPLETE EOS — there is
%   no omitted-term exclusion band (contrast CO2).  CoolProp 7.2.0 declares no
%   melting line for R134a, so no melting/solid-region guard is applied.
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
%   Tillner-Roth & Baehr (1994), "An International Standard Formulation for the
%   Thermodynamic Properties of 1,1,1,2-Tetrafluoroethane (HFC-134a) ...",
%   J. Phys. Chem. Ref. Data 23(5), 657-729.  Coefficients transcribed from
%   CoolProp 7.2.0 "HEOS::R134a" (the pinned validation backend); see
%   thermoprops.fluids.r134aData for provenance.  Reference state: IIR
%   (h = 200 kJ/kg, s = 1 kJ/(kg*K) at the saturated liquid at 273.15 K), the
%   CoolProp default datum carried by the ideal-gas lead constants; native
%   output and fixtures agree with no offset.
%
%   Validity (Tillner-Roth-Baehr 1994 / CoolProp range)
%     169.85 K <= T <= 455 K, 0 < P <= 70 MPa (single-phase forward/inversion).
%     Saturation/two-phase: triple point up to an operational near-critical cap
%     (169.85 K <= Tsat <= 373.8 K); the true critical is 374.212 K but the
%     native Maxwell construction is reliable only to ~373.9 K for this
%     offset-reducing EOS, so the thin sliver above raises OutOfRange (see
%     thermoprops.fluids.r134aData and docs/API_AND_UNITS.md §4m).  Outside ->
%     ThermoPropsMAT:OutOfRange.
%
%   Implementation note (TASK-017 / TASK-021)
%   -----------------------------------------
%   The full-dome dispatch, saturation/two-phase, inversion, guard, and output
%   logic is shared with the other framework fluids and lives in
%   thermoprops.fluids.frameworkFluid.  This wrapper only supplies R134a's data
%   function; all R134a-specific behaviour (validity envelope, no melting line,
%   reference state) is declared in thermoprops.fluids.r134aData.
%
%   See also PropsSI, FluidProps, thermoprops.fluids.frameworkFluid,
%            thermoprops.helmholtz.saturationT,
%            thermoprops.helmholtz.densityTPsat, thermoprops.inversion.solvePair,
%            thermoprops.fluids.r134aData

    value = thermoprops.fluids.frameworkFluid(@thermoprops.fluids.r134aData, ...
        outputKey, inputKey1, inputValue1, inputKey2, inputValue2);
end
