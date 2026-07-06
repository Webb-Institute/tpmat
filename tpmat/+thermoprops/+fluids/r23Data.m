function data = r23Data()
% thermoprops.fluids.r23Data  Coefficient data for the Penoncello-2003 R23 Helmholtz EOS.
%
%   data = thermoprops.fluids.r23Data()
%
%   Returns the data struct consumed by the thermoprops.helmholtz engine for
%   R23 (trifluoromethane, CHF3 / HFC-23), a pure fluid with a true saturation
%   line.  The residual uses only power/exponential term families (17 terms; no
%   Gaussian, no GaoB, no nonanalytic critical-region terms), so the engine
%   evaluates the COMPLETE EOS — there is no omitted-term exclusion band
%   (contrast CO2).
%
%   Source basis
%   ------------
%     Penoncello, S.G., Lemmon, E.W., Jacobsen, R.T. and Shan, Z. (2003), "A
%     Fundamental Equation for Trifluoromethane (R-23)", J. Phys. Chem. Ref.
%     Data 32(4), 1473-1499 (CoolProp BibTeX Penoncello-JPCRD-2003).  This is
%     the EOS pinned by the validation backend "HEOS::R23".
%
%   Coefficient provenance (framework-fluid policy, owner-accepted 2026-06-16;
%   see docs/API_AND_UNITS.md §4h): the numeric coefficients below are
%   transcribed VERBATIM from the Penoncello-2003 R23 EOS encoded in CoolProp
%   7.2.0 (CP.get_fluid_param_string("R23","JSON"), backend "HEOS::R23"), the
%   pinned validation backend.  Sourcing the coefficients and the ideal-gas
%   datum from the pinned backend guarantees the native model and the reference
%   fixtures use identical constants, so agreement is ~1e-5 with no datum
%   offset.  The residual contains power/exponential terms only (17 terms); the
%   engine evaluates them all, so NO terms are omitted.
%
%   Ideal-gas note: the pinned R23 alpha0 uses the standard framework-fluid form
%   (like R32/R12/R134a, contrast R143a/R22's CP0PolyT) — IdealGasHelmholtzLead
%   {a1,a2}, IdealGasHelmholtzLogTau {a=2.999}, and four
%   IdealGasHelmholtzPlanckEinstein terms, with NO IdealGasHelmholtzCP0PolyT,
%   IdealGasHelmholtzPower, or IdealGasHelmholtzEnthalpyEntropyOffset term.  The
%   IIR datum is therefore carried entirely by the Lead {a1,a2} constants.  Each
%   term maps directly onto the engine's generic alpha0 family: polyN/polyT =
%   Lead {tau^0, tau^1}; logTauN = LogTau a; peN/peTheta = the Planck-Einstein
%   {n,theta}.  The full reconstructed alpha0, dalpha0_dTau, and d2alpha0_dTau2
%   were verified against CoolProp's low-level alpha0() across a (T,rho) grid to
%   ~1.8e-15 before transcription, so NO engine change is required.
%
%   Reducing state = critical point: the Penoncello R23 EOS reduces on the
%   critical point itself (Tc = 299.293 K, rhoc = 7520 mol/m^3, pc =
%   4.832 MPa), so the native EOS-consistent Maxwell construction separates the
%   two saturated-density roots up to essentially the true critical — there is
%   NO wider near-critical saturation exclusion (like R32, contrast R134a §4m).
%
%   Reference state: IIR — a genuine ASSIGNED datum (like CO2/Propane/Isobutane/
%   R134a/R32/R22/R12/R143a/R152a).  The IIR reference assigns h = 200 kJ/kg and
%   s = 1 kJ/(kg*K) to the saturated liquid at 273.15 K, carried by the pinned
%   alpha0 IdealGasHelmholtzLead {a1,a2}, so native output and fixtures agree
%   with no boundary offset (the model reports exactly h = 200000 J/kg, s =
%   1000 J/(kg*K) at the saturated liquid at 273.15 K).
%
%   Melting line: CoolProp 7.2.0 "HEOS::R23" declares NO melting line in its
%   fluid JSON, so no melting/solid-region guard is applied (matching the
%   backend); the validity envelope still bounds the box.  The low triple-point
%   temperature (118.02 K) is handled by the TASK-024 saturation-convergence
%   robustness fix already in the shared engine.
%
%   See also thermoprops.fluids.R23, thermoprops.fluids.frameworkFluid,
%            thermoprops.helmholtz.propsTRho, thermoprops.helmholtz.alphaRDerivs,
%            thermoprops.helmholtz.alpha0Derivs

    persistent cached
    if ~isempty(cached)
        data = cached;
        return
    end

    data.name = "R23";

    % --- Constants ----------------------------------------------------------
    data.R_JmolK = 8.314472;         % gas constant used by the EOS (CoolProp)
    data.M_kgmol = 0.07001385;       % molar mass, kg/mol (CoolProp HEOS::R23)

    % Reducing parameters = critical point (pure fluid; the EOS reduces on the
    % critical point itself, so the reducing density equals the critical
    % density -- like R32, contrast R134a).
    data.T_reducing_K       = 299.293;        % Tc, K
    data.rho_reducing_molm3 = 7520.0;         % rhoc, mol/m^3
    data.p_reducing_Pa      = 4832000.0;      % pc, Pa (EOS reducing state)
    data.Tc_K  = 299.293;            % critical temperature
    data.pc_Pa = 4832000.0;          % critical pressure (EOS reducing value)
    data.rhoc_molm3 = 7520.0;        % critical density

    % --- Ideal-gas Helmholtz energy alpha^0 ---------------------------------
    %   alpha^0 = ln(delta) + a1 + a2*tau + a*ln(tau)
    %            + sum_k n_k * ln(1 - exp(-theta_k*tau))   (Planck-Einstein)
    % Standard framework-fluid form (no CP0PolyT / Power / EnthalpyEntropyOffset
    % term); IIR datum carried entirely by the Lead {a1,a2}.  Verified against
    % CoolProp alpha0() to ~1.8e-15.
    %   polyN(1) = Lead a1 (tau^0)
    %   polyN(2) = Lead a2 (tau^1)
    ideal.polyN = [-8.31386064, 6.55087253];
    ideal.polyT = [0, 1];
    ideal.logTauN   = 2.999;                               % LogTau a
    ideal.peN       = [2.371, 3.237, 2.61, 0.8274];
    ideal.peTheta   = [2.485858339486724, 4.874821663052594, ...
                       7.133477896242144, 16.4086697650797];
    ideal.pe23N     = 0;                                   % no "2/3" term
    ideal.pe23Theta = 0;
    data.ideal = ideal;

    % --- Residual Helmholtz energy alpha^r ----------------------------------
    % Power / exponential terms (ResidualHelmholtzPower):
    %   sum_k N_k*delta^{d_k}*tau^{t_k}*exp(-delta^{l_k})  (exp factor = 1 when l=0)
    residual.N = [7.041529, -8.259512, 0.00805304, -0.08617615, 0.00633341, ...
                  -0.1863285, 0.328051, 0.5191023, 0.06916144, -0.005045875, ...
                  -0.01744221, -0.05003972, 0.04729813, -0.06164031, ...
                  0.01583585, -0.00179579, -0.001099007];
    residual.d = [1, 1, 1, 2, 5, 1, 2, 3, 5, 1, 2, 2, 4, 4, 4, 2, 2];
    residual.t = [0.744, 0.94, 4.3, 1.46, 0.68, 4.8, 1.5, 2.07, 0.09, 9.6, ...
                  0.19, 11.2, 0.27, 1.6, 10.3, 14, 15];
    residual.l = [0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 2, 2, 3, 4];

    % No Gaussian / GaoB / nonanalytic terms (residual.gauss and residual.gaoB
    % are intentionally absent; the engine skips those guarded loops).

    data.residual = residual;

    % --- Saturation ancillary equations (seeds for the EOS Maxwell solve) ---
    % CoolProp "HEOS::R23" ancillaries.  These are NOT property output; they
    % only seed and bracket thermoprops.helmholtz.saturationT / densityTPsat.
    % CoolProp types: pS = pV (using_tau_r); rhoL = rhoLnoexp; rhoV = rhoV
    % (using_tau_r).
    sat.Tc_K       = 299.293;
    sat.pc_Pa      = 4832000.0;
    sat.rhoc_molm3 = 7520.0;
    sat.pS_n  = [-9.122332373664854, 3.016924110443656, -0.5967906858271617, ...
                 9.579184584147455, -12.877039154975156, 0.4375260704699433];
    sat.pS_t  = [1.014, 1.178, 2.077, 3.82, 3.866, 12.722];
    sat.rhoL_n = [-3.3533086837494186, 5.426490146945459, -0.27772667131392875, ...
                  1.022401312663457, 8.263580367250993, -245.19616208727248];
    sat.rhoL_t = [0.212, 0.25, 0.358, 0.841, 9.921, 17.541];
    sat.rhoV_n = [-5.0704437393717505, 4.7882747149545795, -23.58027456800221, ...
                  23.333602102883393, -9.217295829606783, 4.050830873748802];
    sat.rhoV_t = [0.475, 0.852, 1.451, 1.751, 2.978, 14.67];
    data.satAncillary = sat;

    % --- Implemented validity envelope (Penoncello 2003 / CoolProp) ----------
    data.Tmin_K  = 118.02;       % triple-point temperature
    data.Tmax_K  = 475.0;        % CoolProp T_max
    data.Pmax_Pa = 120e6;        % CoolProp p_max
    data.pTriple_Pa = 58.04099416222911;      % triple-point pressure (CoolProp)

    % Density-solver bracket cap (numerical guard, not a physical claim).
    % Compressed-liquid molar density to 120 MPa peaks under the cap: the cold
    % dense liquid at 118.02 K / 120 MPa is ~25679 mol/m^3 (measured against
    % CoolProp; rhoc ~ 7520 mol/m^3).
    % Supercritical seed (TASK-033): thermoprops.helmholtz.densityTPsat brackets
    % rho(T,P) for T>=Tc by two-sided geometric expansion around the ideal-gas
    % seed P/(R*T) instead of a wide [1e-9, rhoMax] bracket -- same root, fewer
    % fzero iterations.
    data.rhoMax_molm3 = 30000;

    % No melting line (CoolProp HEOS::R23 declares none in its fluid JSON) and
    % no near-critical exclusion band (all residual terms are evaluated, so the
    % EOS is complete; reducing state = critical point, so the native dome
    % reaches the true critical).

    cached = data;
end
