function value = Ammonia(outputKey, inputKey1, inputValue1, inputKey2, inputValue2)
% thermoprops.fluids.Ammonia  Native ammonia property model (Gao 2020, SI in/out).
%
%   value = thermoprops.fluids.Ammonia(outputKey, inputKey1, inputValue1, ...
%                                      inputKey2, inputValue2)
%
%   Self-contained SI-in / SI-out pure-fluid model for ammonia (R-717),
%   evaluated through the data-driven thermoprops.helmholtz engine via the
%   shared full-dome driver thermoprops.fluids.frameworkFluid.  All numeric
%   inputs and the returned value are SI (T in K, P in Pa, D in kg/m^3, H/U in
%   J/kg, S/C in J/(kg*K)).  No unit-system logic lives here; the public
%   boundary (PropsSI) performs all USCS<->SI conversion.
%
%   Ammonia is a FULL-DOME framework fluid (true saturation line), so it
%   supports vapor quality (Q) and two-phase mixtures, computed from the
%   equation of state itself (EOS-consistent Maxwell construction).  It is the
%   first fluid to use the Gao "type-B" residual term family (TASK-020): its
%   pinned CoolProp EOS carries two ResidualHelmholtzGaoB terms alongside the
%   power/exponential and Gaussian families.  All three families are evaluated,
%   so the EOS is complete — there is no omitted-term exclusion band (contrast
%   CO2).  CoolProp 7.2.0 declares no melting line for ammonia, so no
%   melting/solid-region guard is applied.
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
%   Gao, Wu, Bell, Harvey & Lemmon (2020), "A Reference Equation of State ...
%   for Ammonia", J. Phys. Chem. Ref. Data (CoolProp BibTeX Gao-JPCRD-2020).
%   Coefficients transcribed from CoolProp 7.2.0 "HEOS::Ammonia" (the pinned
%   validation backend); see thermoprops.fluids.ammoniaData for provenance.
%   Reference state: CoolProp "HEOS::Ammonia" default datum (encoded in the
%   ideal-gas lead constants; native output and fixtures agree with no offset;
%   REPORTED, not assigned — see registry referenceState).
%
%   Validity (Gao 2020 / CoolProp range)
%     195.495 K <= T <= 725 K, 0 < P <= 1000 MPa.  Saturation/two-phase: triple
%     point to critical point (195.495 K <= Tsat < 405.56 K).  Outside ->
%     ThermoPropsMAT:OutOfRange.
%
%   Implementation note (TASK-014 / TASK-021)
%   -----------------------------------------
%   The full-dome dispatch, saturation/two-phase, inversion, guard, and output
%   logic is shared with the other framework fluids and lives in
%   thermoprops.fluids.frameworkFluid.  This wrapper only supplies ammonia's
%   data function; all ammonia-specific behaviour (validity envelope, no melting
%   line, reference state) is declared in thermoprops.fluids.ammoniaData.
%
%   See also PropsSI, thermoprops.fluids.frameworkFluid,
%            thermoprops.helmholtz.saturationT,
%            thermoprops.helmholtz.densityTPsat, thermoprops.inversion.solvePair,
%            thermoprops.fluids.ammoniaData

    value = thermoprops.fluids.frameworkFluid(@thermoprops.fluids.ammoniaData, ...
        outputKey, inputKey1, inputValue1, inputKey2, inputValue2);
end
