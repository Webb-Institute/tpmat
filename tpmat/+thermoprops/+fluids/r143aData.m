function data = r143aData()
% thermoprops.fluids.r143aData  Coefficient data for the Lemmon-Jacobsen-2000 R143a Helmholtz EOS.
%
%   data = thermoprops.fluids.r143aData()
%
%   Returns the data struct consumed by the thermoprops.helmholtz engine for
%   R143a (1,1,1-trifluoroethane, CF3CH3 / HFC-143a), a pure fluid with a true
%   saturation line.  The residual uses only power/exponential term families
%   (17 terms; no Gaussian, no GaoB, no nonanalytic critical-region terms), so
%   the engine evaluates the COMPLETE EOS — there is no omitted-term exclusion
%   band (contrast CO2).
%
%   Source basis
%   ------------
%     Lemmon, E.W. and Jacobsen, R.T. (2000), "An International Standard
%     Formulation for the Thermodynamic Properties of 1,1,1-Trifluoroethane
%     (HFC-143a) for Temperatures from 161 to 450 K and Pressures to 50 MPa",
%     J. Phys. Chem. Ref. Data 29(4), 521-552 (CoolProp BibTeX
%     LemmonJacobsen-JPCRD-2000).  This is the EOS pinned by the validation
%     backend "HEOS::R143a".
%
%   Coefficient provenance (framework-fluid policy, owner-accepted 2026-06-16;
%   see docs/API_AND_UNITS.md §4h): the numeric coefficients below are
%   transcribed VERBATIM from the Lemmon-Jacobsen-2000 R143a EOS encoded in
%   CoolProp 7.2.0 (CP.get_fluid_param_string("R143a","JSON"), backend
%   "HEOS::R143a"), the pinned validation backend.  Sourcing the coefficients and
%   the ideal-gas datum from the pinned backend guarantees the native model and
%   the reference fixtures use identical constants, so agreement is ~1e-5 with no
%   datum offset.  The residual contains power/exponential terms only (17 terms);
%   the engine evaluates them all, so NO terms are omitted.
%
%   Ideal-gas note: like R22 (but unlike R12/R32/R134a's pure Planck-Einstein
%   form), the pinned R143a alpha0 carries an IdealGasHelmholtzCP0PolyT
%   heat-capacity term (cp0/R contribution c*T^t, c = 1.0578, t = 0.33) in
%   addition to IdealGasHelmholtzLead {a1,a2}, LogTau {a=-1}, two PlanckEinstein
%   terms, and an IdealGasHelmholtzEnthalpyEntropyOffset (IIR).  The CP0PolyT
%   term is converted analytically to the engine's generic alpha0 power family:
%   a cp0/R = c*T^t term contributes a single power term polyN = -(c*Tc^t)/(t*(t+1))
%   at exponent polyT = -t (here -0.33), because alpha0_tautau = -(cp0/R)/tau^2 and
%   T = Tc/tau.  The "-1" from LogTau is the cv = cp - R subtraction (net ln(tau)
%   coefficient = -1).  The constant (tau^0) and linear (tau^1) polyN coefficients
%   are the NET of IdealGasHelmholtzLead {a1,a2}, the EnthalpyEntropyOffset
%   {a1,a2}, and the CP0PolyT reference-integration constants (T0 = 273.15 K);
%   rather than sum those by hand they were recovered by matching CoolProp's
%   low-level alpha0() and dalpha0_dTau() at a reference state.  The full
%   reconstructed alpha0, dalpha0_dTau, and d2alpha0_dTau2 were verified against
%   CoolProp's low-level values across a (T,rho) grid to ~7e-15 before
%   transcription, so NO engine change is required.
%
%   Reducing state = critical point: the Lemmon-Jacobsen R143a EOS reduces on the
%   critical point itself (Tc = 345.857 K, rhoc = 5128.45 mol/m^3, pc =
%   3.761 MPa), so the native EOS-consistent Maxwell construction separates the
%   two saturated-density roots up to essentially the true critical — there is NO
%   wider near-critical saturation exclusion (like R32, contrast R134a §4m).
%
%   Reference state: IIR — a genuine ASSIGNED datum (like CO2/Propane/Isobutane/
%   R134a/R32/R22/R12).  The IIR reference assigns h = 200 kJ/kg and s =
%   1 kJ/(kg*K) to the saturated liquid at 273.15 K, carried by the pinned alpha0
%   IdealGasHelmholtzEnthalpyEntropyOffset {a1,a2} folded into the net polyN
%   constant/linear terms above, so native output and fixtures agree with no
%   boundary offset (the model reports exactly h = 200000 J/kg, s = 1000 J/(kg*K)
%   at the saturated liquid at 273.15 K).
%
%   Melting line: CoolProp 7.2.0 "HEOS::R143a" declares NO melting line in its
%   fluid JSON, so no melting/solid-region guard is applied (matching the
%   backend); the validity envelope still bounds the box.
%
%   See also thermoprops.fluids.R143a, thermoprops.fluids.frameworkFluid,
%            thermoprops.helmholtz.propsTRho, thermoprops.helmholtz.alphaRDerivs,
%            thermoprops.helmholtz.alpha0Derivs

    persistent cached
    if ~isempty(cached)
        data = cached;
        return
    end

    data.name = "R143a";

    % --- Constants ----------------------------------------------------------
    data.R_JmolK = 8.314472;         % gas constant used by the EOS (CoolProp)
    data.M_kgmol = 0.084041;         % molar mass, kg/mol (CoolProp HEOS::R143a)

    % Reducing parameters = critical point (pure fluid; the EOS reduces on the
    % critical point itself, so the reducing density equals the critical
    % density -- like R32, contrast R134a).
    data.T_reducing_K       = 345.857;        % Tc, K
    data.rho_reducing_molm3 = 5128.45;        % rhoc, mol/m^3
    data.p_reducing_Pa      = 3761000.0;      % pc, Pa (EOS reducing state)
    data.Tc_K  = 345.857;            % critical temperature
    data.pc_Pa = 3761000.0;          % critical pressure (EOS reducing value)
    data.rhoc_molm3 = 5128.45;       % critical density

    % --- Ideal-gas Helmholtz energy alpha^0 ---------------------------------
    %   alpha^0 = ln(delta) + a1 + a2*tau + A*tau^-0.33 + a*ln(tau)
    %            + sum_k n_k * ln(1 - exp(-theta_k*tau))   (Planck-Einstein)
    % See the header "Ideal-gas note" for the conversion of CoolProp's CP0PolyT
    % heat-capacity term (c = 1.0578, t = 0.33) into the tau^-0.33 power term
    % A = -(c*Tc^t)/(t*(t+1)), and for the recovery of the net tau^0 / tau^1
    % constants (verified against CoolProp alpha0() to ~7e-15).
    %   polyN(1) = net tau^0 constant (Lead a1 + Offset a1 + CP0 ref constant)
    %   polyN(2) = net tau^1 linear   (Lead a2 + Offset a2 + CP0 ref linear)
    %   polyN(3) = A tau^-0.33        (CP0PolyT t=0.33)
    ideal.polyN = [5.9030481194316735, 7.3072506214916375, -16.591049152078973];
    ideal.polyT = [0, 1, -0.33];
    ideal.logTauN   = -1.0;                                % net ln(tau): LogTau a
    ideal.peN       = [4.4402, 3.7515];
    ideal.peTheta   = [5.178440800677737, 2.379596191489546];
    ideal.pe23N     = 0;                                   % no "2/3" term
    ideal.pe23Theta = 0;
    data.ideal = ideal;

    % --- Residual Helmholtz energy alpha^r ----------------------------------
    % Power / exponential terms (ResidualHelmholtzPower):
    %   sum_k N_k*delta^{d_k}*tau^{t_k}*exp(-delta^{l_k})  (exp factor = 1 when l=0)
    residual.N = [7.7736443, -8.70185, -0.27779799, 0.1460922, 0.0089581616, ...
                  -0.20552116, 0.10653258, 0.023270816, -0.013247542, ...
                  -0.04279387, 0.36221685, -0.25671899, -0.092326113, ...
                  0.083774837, 0.017128445, -0.01725611, 0.0049080492];
    residual.d = [1, 1, 1, 2, 5, 1, 3, 5, 7, 1, 2, 2, 3, 4, 2, 3, 5];
    residual.t = [0.67, 0.833, 1.7, 1.82, 0.35, 3.9, 0.95, 0, 1.19, 7.2, 5.9, ...
                  7.65, 7.5, 7.45, 15.5, 22, 19];
    residual.l = [0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 2, 3, 3, 3];

    % No Gaussian / GaoB / nonanalytic terms (residual.gauss and residual.gaoB
    % are intentionally absent; the engine skips those guarded loops).

    data.residual = residual;

    % --- Saturation ancillary equations (seeds for the EOS Maxwell solve) ---
    % CoolProp "HEOS::R143a" ancillaries.  These are NOT property output; they
    % only seed and bracket thermoprops.helmholtz.saturationT / densityTPsat.
    % CoolProp types: pS = pL (using_tau_r); rhoL = rhoLnoexp; rhoV = rhoV
    % (using_tau_r).
    sat.Tc_K       = 345.857;
    sat.pc_Pa      = 3761000.0;
    sat.rhoc_molm3 = 5128.45;
    sat.pS_n  = [0.002757544974908688, 0.38770586469190393, -6.752272877216631, ...
                 -0.5997730155885828, -3.2285390578912927, 91.83265252025414];
    sat.pS_t  = [0.286, 0.768, 0.952, 2.711, 4.226, 18.933];
    sat.rhoL_n = [2.664780959919923, -0.254772168947589, 97.84474908938734, ...
                  -105.1304757408368, 13272.94203979726, -116968.31229953804];
    sat.rhoL_t = [0.381, 0.463, 3.927, 4.049, 16.046, 19.95];
    sat.rhoV_n = [-6.218069939810391, 4.25938169894919, -4.417810181991655, ...
                  23.70234830311772, -50.98632502013336, 29.108143754921628];
    sat.rhoV_t = [0.454, 0.587, 1.058, 3.611, 4.279, 5.478];
    data.satAncillary = sat;

    % --- Implemented validity envelope (Lemmon-Jacobsen 2000 / CoolProp) ------
    data.Tmin_K  = 161.34;       % triple-point temperature
    data.Tmax_K  = 650.0;        % CoolProp T_max
    data.Pmax_Pa = 150e6;        % CoolProp p_max
    data.pTriple_Pa = 1074.9454431404574;     % triple-point pressure (CoolProp)

    % Density-solver bracket cap (numerical guard, not a physical claim).
    % Compressed-liquid molar density to 150 MPa peaks under the cap: the cold
    % dense liquid at 161.34 K / 150 MPa is ~17431 mol/m^3 (measured against
    % CoolProp; rhoc ~ 5128 mol/m^3).
    % Supercritical seed (TASK-033): thermoprops.helmholtz.densityTPsat brackets
    % rho(T,P) for T>=Tc by two-sided geometric expansion around the ideal-gas
    % seed P/(R*T) instead of a wide [1e-9, rhoMax] bracket -- same root, fewer
    % fzero iterations.
    data.rhoMax_molm3 = 20000;

    % No melting line (CoolProp HEOS::R143a declares none in its fluid JSON) and
    % no near-critical exclusion band (all residual terms are evaluated, so the
    % EOS is complete; reducing state = critical point, so the native dome
    % reaches the true critical).

    cached = data;
end
