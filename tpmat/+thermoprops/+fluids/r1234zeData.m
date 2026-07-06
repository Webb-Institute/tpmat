function data = r1234zeData()
% thermoprops.fluids.r1234zeData  Coefficient data for the Thol-Lemmon-2016 R1234ze(E) Helmholtz EOS.
%
%   data = thermoprops.fluids.r1234zeData()
%
%   Returns the data struct consumed by the thermoprops.helmholtz engine for
%   R1234ze(E) (trans-1,3,3,3-tetrafluoropropene, CHF=CHCF3 / HFO-1234ze(E)), a
%   pure fluid with a true saturation line.  The residual uses power/exponential
%   (10 terms) and Gaussian (6 terms) term families only — no GaoB, no
%   nonanalytic critical-region terms — both already supported by the engine, so
%   the engine evaluates the COMPLETE EOS: there is no omitted-term exclusion
%   band (contrast CO2).
%
%   Source basis
%   ------------
%     Thol, M. and Lemmon, E.W. (2016), "Equation of State for the Thermodynamic
%     Properties of trans-1,3,3,3-Tetrafluoropropene [R-1234ze(E)]", Int. J.
%     Thermophys. 37, 28 (CoolProp BibTeX Thol-IJT-2016-R1234zeE).  This is the
%     EOS pinned by the validation backend "HEOS::R1234ze(E)".
%
%   Coefficient provenance (framework-fluid policy, owner-accepted 2026-06-16;
%   see docs/API_AND_UNITS.md §4h): the numeric coefficients below are
%   transcribed VERBATIM from the Thol-Lemmon-2016 R1234ze(E) EOS encoded in
%   CoolProp 7.2.0 (CP.get_fluid_param_string("R1234ze(E)","JSON"), backend
%   "HEOS::R1234ze(E)"), the pinned validation backend.  Sourcing the
%   coefficients and the ideal-gas datum from the pinned backend guarantees the
%   native model and the reference fixtures use identical constants, so agreement
%   is ~1e-5 with no datum offset.  The residual contains power/exponential
%   (10 terms) and Gaussian (6 terms) families only; the engine evaluates them
%   all, so NO terms are omitted.
%
%   Ideal-gas note: the pinned R1234ze(E) alpha0 uses the standard framework-fluid
%   form — IdealGasHelmholtzLead {a1,a2}, LogTau {a}, two Planck-Einstein terms
%   (like Propane/Isobutane/R32/R1234yf, unlike R134a's IdealGasHelmholtzPower
%   form), plus an IdealGasHelmholtzEnthalpyEntropyOffset {a1,a2} carrying the IIR
%   datum.  The offset constants are folded into the engine's generic alpha0 power
%   family by summing them into the Lead {a1,a2}:
%     polyN(1) (tau^0) = Lead a1 + Offset a1 = 0 + (-12.5586602313194)
%     polyN(2) (tau^1) = Lead a2 + Offset a2 = 0 + 8.79132625741231
%   The reconstructed alpha0 was verified against CoolProp's low-level alpha0()
%   across a (T,rho) grid to ~2e-15 before transcription, so NO engine change is
%   required.
%
%   Reducing state = critical point: like R32/R1234yf (and unlike R134a, whose
%   EOS reduces on a state offset from its own critical point), the Thol-Lemmon
%   R1234ze(E) EOS reduces on the critical point itself (Tc = 382.513 K,
%   rhoc = 4290 mol/m^3, pc = 3.6349 MPa), so the native EOS-consistent Maxwell
%   construction separates the two saturated-density roots up to essentially the
%   true critical — there is NO wider near-critical saturation exclusion
%   (contrast R134a §4m).
%
%   Reference state: IIR — a genuine ASSIGNED datum (like CO2/Propane/Isobutane/
%   R134a/R32/R1234yf/R22/R12/R143a/R152a).  The IIR reference assigns
%   h = 200 kJ/kg and s = 1 kJ/(kg*K) to the saturated liquid at 273.15 K,
%   carried by the pinned alpha0 IdealGasHelmholtzEnthalpyEntropyOffset {a1,a2}
%   folded into the net polyN constant/linear terms above, so native output and
%   fixtures agree with no boundary offset (the model reports exactly
%   h = 200000 J/kg, s = 1000 J/(kg*K) at the saturated liquid at 273.15 K).
%
%   Melting line: CoolProp 7.2.0 "HEOS::R1234ze(E)" declares NO melting line in
%   its fluid JSON, so no melting/solid-region guard is applied (matching the
%   backend); the validity envelope still bounds the box.
%
%   See also thermoprops.fluids.R1234ze, thermoprops.fluids.frameworkFluid,
%            thermoprops.helmholtz.propsTRho, thermoprops.helmholtz.alphaRDerivs,
%            thermoprops.helmholtz.alpha0Derivs

    persistent cached
    if ~isempty(cached)
        data = cached;
        return
    end

    data.name = "R1234ze(E)";

    % --- Constants ----------------------------------------------------------
    data.R_JmolK = 8.314472;         % gas constant used by the EOS (CoolProp)
    data.M_kgmol = 0.1140415928;     % molar mass, kg/mol (CoolProp HEOS::R1234ze(E))

    % Reducing parameters = critical point (pure fluid; the EOS reduces on the
    % critical point itself, so the reducing density equals the critical
    % density -- like R32/R1234yf, contrast R134a).
    data.T_reducing_K       = 382.513;        % Tc, K
    data.rho_reducing_molm3 = 4290.0;         % rhoc, mol/m^3
    data.p_reducing_Pa      = 3634870.5210620845;  % pc, Pa (EOS critical pressure)
    data.Tc_K  = 382.513;            % critical temperature
    data.pc_Pa = 3634870.5210620845; % critical pressure (EOS-consistent value)
    data.rhoc_molm3 = 4290.0;        % critical density

    % --- Ideal-gas Helmholtz energy alpha^0 ---------------------------------
    %   alpha^0 = ln(delta) + a1 + a2*tau + a*ln(tau)
    %            + sum_k n_k * ln(1 - exp(-theta_k*tau))   (Planck-Einstein)
    % CoolProp IdealGasHelmholtzLead {a1=0, a2=0}; LogTau {a=3}; PlanckEinstein
    % {n,theta=t}; EnthalpyEntropyOffset {a1=-12.5586602313194,
    % a2=8.79132625741231} (IIR datum) folded into polyN.
    ideal.polyN = [0 - 12.5586602313194, 0 + 8.79132625741231];  % [tau^0, tau^1]
    ideal.polyT = [0, 1];
    ideal.logTauN   = 3.0;                                 % LogTau a
    ideal.peN       = [9.3575, 10.717];
    ideal.peTheta   = [1.34113088966911, 5.15538034001459];
    ideal.pe23N     = 0;                                   % no "2/3" term
    ideal.pe23Theta = 0;
    data.ideal = ideal;

    % --- Residual Helmholtz energy alpha^r ----------------------------------
    % Power / exponential terms (ResidualHelmholtzPower):
    %   sum_k N_k*delta^{d_k}*tau^{t_k}*exp(-delta^{l_k})  (exp factor = 1 when l=0)
    residual.N = [0.03982797, 1.812227, -2.537512, -0.5333254, 0.1677031, ...
                  -1.323801, -0.6694654, 0.8072718, -0.7740229, -0.01843846];
    residual.d = [4, 1, 1, 2, 3, 1, 3, 2, 2, 7];
    residual.t = [1, 0.223, 0.755, 1.24, 0.44, 2, 2.2, 1.2, 1.5, 0.9];
    residual.l = [0, 0, 0, 0, 0, 2, 2, 1, 2, 1];

    % Gaussian terms (ResidualHelmholtzGaussian):
    %   G = N*delta^d*tau^t*exp(-eta*(delta-eps)^2 - beta*(tau-gamma)^2)
    gauss.N     = [1.407916, -0.4237082, -0.2270068, -0.805213, 0.00994318, -0.008798793];
    gauss.d     = [1, 1, 3, 3, 2, 1];
    gauss.t     = [1.33, 1.75, 2.11, 1, 1.5, 1];
    gauss.eta   = [1.0, 1.61, 1.24, 9.34, 5.78, 3.08];
    gauss.eps   = [0.728, 0.87, 0.855, 0.79, 1.3, 0.71];
    gauss.beta  = [1.21, 1.37, 0.98, 171, 47.4, 15.4];
    gauss.gamma = [0.943, 0.642, 0.59, 1.2, 1.33, 0.64];
    residual.gauss = gauss;

    % No GaoB / nonanalytic terms (residual.gaoB is intentionally absent; the
    % engine skips that guarded loop).

    data.residual = residual;

    % --- Saturation ancillary equations (seeds for the EOS Maxwell solve) ---
    % CoolProp "HEOS::R1234ze(E)" ancillaries.  These are NOT property output;
    % they only seed and bracket thermoprops.helmholtz.saturationT / densityTPsat.
    % CoolProp types: pS = pL (using_tau_r); rhoL = rhoLnoexp; rhoV = rhoV
    % (using_tau_r).  The ancillary fits use their own reducing T_r = 382.52 and
    % reducing values (pS 3.63625 MPa; rhoL/rhoV 4290 mol/m^3); these are seeds,
    % so the small difference from the EOS reducing T (382.513) is immaterial.
    sat.Tc_K       = 382.52;
    sat.pc_Pa      = 3636250.0;
    sat.rhoc_molm3 = 4290.0;
    sat.pS_n  = [-0.0007362365256237661, -7.554649594027046, 1.7584756226770677, ...
                 -2.0617331468344315, -0.9980943477495106, -3.038350758700181];
    sat.pS_t  = [0.052, 1.0, 1.5, 2.3333333333333335, 4.333333333333333, ...
                 4.833333333333333];
    sat.rhoL_n = [-8.42282936179494, 35.592169315198404, -27.748444759203856, ...
                  3.0869391194586315, 0.49297732386262993, 2436.2254360953007];
    sat.rhoL_t = [0.07, 0.096, 0.108, 0.383, 2.6666666666666665, 25.0];
    sat.rhoV_n = [1.9861295422409957, -3.601910664347684, 110.97544193749978, ...
                  -113.63727224413014, -1.701672039393988, -5.765500312051858];
    sat.rhoV_t = [0.105, 0.139, 0.3875, 0.3945, 1.3333333333333333, ...
                  4.166666666666667];
    data.satAncillary = sat;

    % --- Implemented validity envelope (Thol-Lemmon 2016 / CoolProp) ----------
    data.Tmin_K  = 168.62;       % triple-point temperature
    data.Tmax_K  = 420.0;        % CoolProp T_max
    data.Pmax_Pa = 15e6;         % CoolProp p_max
    data.pTriple_Pa = 218.65493176440043;     % triple-point pressure (CoolProp)

    % Density-solver bracket cap (numerical guard, not a physical claim).
    % Compressed-liquid molar density to 15 MPa peaks under the cap: the cold
    % dense liquid at 168.62 K / 15 MPa is ~13403 mol/m^3 (measured against
    % CoolProp; rhoc ~ 4290 mol/m^3).
    % Supercritical seed (TASK-033): thermoprops.helmholtz.densityTPsat brackets
    % rho(T,P) for T>=Tc by two-sided geometric expansion around the ideal-gas
    % seed P/(R*T) instead of a wide [1e-9, rhoMax] bracket -- same root, fewer
    % fzero iterations.
    data.rhoMax_molm3 = 16000;

    % No melting line (CoolProp HEOS::R1234ze(E) declares none in its fluid JSON)
    % and no near-critical exclusion band (all residual terms are evaluated, so
    % the EOS is complete; reducing state = critical point, so the native dome
    % reaches the true critical).

    cached = data;
end
