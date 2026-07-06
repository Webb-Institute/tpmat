function value = R1234yf(outputKey, inputKey1, inputValue1, inputKey2, inputValue2)
% thermoprops.fluids.R1234yf  Native R1234yf property model (Richter, McLinden & Lemmon 2011, SI in/out).
%
%   value = thermoprops.fluids.R1234yf(outputKey, inputKey1, inputValue1, ...
%                                      inputKey2, inputValue2)
%
%   Self-contained SI-in / SI-out pure-fluid model for R1234yf
%   (2,3,3,3-tetrafluoropropene, CF3CF=CH2, HFO-1234yf), evaluated through the
%   data-driven thermoprops.helmholtz engine via the shared full-dome driver
%   thermoprops.fluids.frameworkFluid.  All numeric inputs and the returned value
%   are SI (T in K, P in Pa, D in kg/m^3, H/U in J/kg, S/C in J/(kg*K)).  No
%   unit-system logic lives here; the public boundary (PropsSI/FluidProps)
%   performs all USCS<->SI conversion.
%
%   R1234yf is a FULL-DOME framework fluid (true saturation line), so it supports
%   vapor quality (Q) and two-phase mixtures, computed from the equation of state
%   itself (EOS-consistent Maxwell construction).  Its residual uses
%   power/exponential (10 terms) and Gaussian (5 terms) families only (no GaoB,
%   no nonanalytic critical-region terms), both supported by the engine, so the
%   engine evaluates the COMPLETE EOS — there is no omitted-term exclusion band
%   (contrast CO2).  CoolProp 7.2.0 declares no melting line for R1234yf, so no
%   melting/solid-region guard is applied.  The EOS reduces on the critical point
%   itself (like R32, unlike R134a), so the native dome reaches the true critical
%   with no wider near-critical exclusion.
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
%   Richter, McLinden & Lemmon (2011), "Thermodynamic Properties of
%   2,3,3,3-Tetrafluoroprop-1-ene (R1234yf) ...", J. Chem. Eng. Data 56(7),
%   3254-3264.  Coefficients transcribed from CoolProp 7.2.0 "HEOS::R1234yf"
%   (the pinned validation backend); see thermoprops.fluids.r1234yfData for
%   provenance.  Reference state: IIR (h = 200 kJ/kg, s = 1 kJ/(kg*K) at the
%   saturated liquid at 273.15 K), the CoolProp default datum carried by the
%   ideal-gas lead constants; native output and fixtures agree with no offset.
%
%   Validity (Richter-McLinden-Lemmon 2011 / CoolProp range)
%     220 K <= T <= 410 K, 0 < P <= 30 MPa (single-phase forward/inversion).
%     Saturation/two-phase: triple point to the critical point
%     (220 K <= Tsat < 367.85 K).  At/above the critical point and the immediate
%     near-critical region (merged density roots) -> ThermoPropsMAT:OutOfRange.
%
%   Implementation note (TASK-019 / TASK-021)
%   -----------------------------------------
%   The full-dome dispatch, saturation/two-phase, inversion, guard, and output
%   logic is shared with the other framework fluids and lives in
%   thermoprops.fluids.frameworkFluid.  This wrapper only supplies R1234yf's data
%   function; all R1234yf-specific behaviour (validity envelope, no melting line,
%   reference state) is declared in thermoprops.fluids.r1234yfData.
%
%   See also PropsSI, FluidProps, thermoprops.fluids.frameworkFluid,
%            thermoprops.helmholtz.saturationT,
%            thermoprops.helmholtz.densityTPsat, thermoprops.inversion.solvePair,
%            thermoprops.fluids.r1234yfData

    value = thermoprops.fluids.frameworkFluid(@thermoprops.fluids.r1234yfData, ...
        outputKey, inputKey1, inputValue1, inputKey2, inputValue2);
end
