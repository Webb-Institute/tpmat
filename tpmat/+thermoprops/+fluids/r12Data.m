function data = r12Data()
% thermoprops.fluids.r12Data  Coefficient data for the Marx-Pruss-Wagner-1992 R12 Helmholtz EOS.
%
%   data = thermoprops.fluids.r12Data()
%
%   Returns the data struct consumed by the thermoprops.helmholtz engine for
%   R12 (dichlorodifluoromethane, CCl2F2 / CFC-12), a pure fluid with a true
%   saturation line.  The residual uses only power/exponential term families
%   (22 terms; no Gaussian, no GaoB, no nonanalytic critical-region terms), so
%   the engine evaluates the COMPLETE EOS — there is no omitted-term exclusion
%   band (contrast CO2).
%
%   Source basis
%   ------------
%     Marx, V., Pruss, A. and Wagner, W. (1992), "Neue Zustandsgleichungen
%     fuer R 12, R 22, R 11 und R 113. Beschreibung des thermodynamischen
%     Zustandsverhaltens bei Temperaturen bis 525 K und Druecken bis 200 MPa",
%     VDI Fortschritt-Berichte, Reihe 19, Nr. 57 (CoolProp BibTeX
%     Marx-BOOK-1992).  This is the EOS pinned by the validation backend
%     "HEOS::R12".
%
%   Coefficient provenance (framework-fluid policy, owner-accepted 2026-06-16;
%   see docs/API_AND_UNITS.md §4h): the numeric coefficients below are
%   transcribed VERBATIM from the Marx-Pruss-Wagner-1992 R12 EOS encoded in
%   CoolProp 7.2.0 (CP.get_fluid_param_string("R12","JSON"), backend
%   "HEOS::R12"), the pinned validation backend.  Sourcing the coefficients and
%   the ideal-gas datum from the pinned backend guarantees the native model and
%   the reference fixtures use identical constants, so agreement is ~1e-5 with no
%   datum offset.  The residual contains power/exponential terms only (22 terms);
%   the engine evaluates them all, so NO terms are omitted.
%
%   Ideal-gas form: standard framework-fluid form (like R32/R134a/Propane) —
%   IdealGasHelmholtzLead {a1,a2}, LogTau {a}, four PlanckEinstein terms, plus an
%   IdealGasHelmholtzEnthalpyEntropyOffset {a1,a2} carrying the IIR datum.  The
%   offset constants are folded into the engine's generic alpha0 power family by
%   summing them into the Lead {a1,a2}:
%     polyN(1) (tau^0) = Lead a1 + Offset a1 = 10.0100905 + (-24.7279903483588)
%     polyN(2) (tau^1) = Lead a2 + Offset a2 = -4.66434985 + 14.0673715241366
%   The full reconstructed alpha0, dalpha0_dTau, and d2alpha0_dTau2 were verified
%   against CoolProp's low-level alpha0()/dalpha0_dTau()/d2alpha0_dTau2() across a
%   (T,rho) grid to ~1e-14 before transcription, so NO engine change is required.
%
%   Reducing state = critical point: the Marx-Pruss-Wagner R12 EOS reduces on the
%   critical point itself (Tc = 385.12 K, rhoc = 4672.781255944357 mol/m^3, pc =
%   4.1361 MPa), so the native EOS-consistent Maxwell construction separates the
%   two saturated-density roots up to essentially the true critical — there is NO
%   wider near-critical saturation exclusion (like R32, contrast R134a §4m).
%
%   Reference state: IIR — a genuine ASSIGNED datum (like CO2/Propane/Isobutane/
%   R134a/R32/R22).  The IIR reference assigns h = 200 kJ/kg and s = 1 kJ/(kg*K)
%   to the saturated liquid at 273.15 K, carried by the pinned alpha0
%   IdealGasHelmholtzEnthalpyEntropyOffset {a1,a2} folded into the net polyN
%   constant/linear terms above, so native output and fixtures agree with no
%   boundary offset (the model reports exactly h = 200000 J/kg, s = 1000 J/(kg*K)
%   at the saturated liquid at 273.15 K).
%
%   Melting line: CoolProp 7.2.0 "HEOS::R12" declares NO melting line in its
%   fluid JSON, so no melting/solid-region guard is applied (matching the
%   backend); the validity envelope still bounds the box.
%
%   See also thermoprops.fluids.R12, thermoprops.fluids.frameworkFluid,
%            thermoprops.helmholtz.propsTRho, thermoprops.helmholtz.alphaRDerivs,
%            thermoprops.helmholtz.alpha0Derivs

    persistent cached
    if ~isempty(cached)
        data = cached;
        return
    end

    data.name = "R12";

    % --- Constants ----------------------------------------------------------
    data.R_JmolK = 8.314471;         % gas constant used by the EOS (CoolProp)
    data.M_kgmol = 0.120913;         % molar mass, kg/mol (CoolProp HEOS::R12)

    % Reducing parameters = critical point (pure fluid; the EOS reduces on the
    % critical point itself, so the reducing density equals the critical
    % density -- like R32, contrast R134a).
    data.T_reducing_K       = 385.12;             % Tc, K
    data.rho_reducing_molm3 = 4672.781255944357;  % rhoc, mol/m^3
    data.p_reducing_Pa      = 4136100.0;          % pc, Pa (EOS reducing state)
    data.Tc_K  = 385.12;             % critical temperature
    data.pc_Pa = 4136100.0;          % critical pressure (EOS reducing value)
    data.rhoc_molm3 = 4672.781255944357;          % critical density

    % --- Ideal-gas Helmholtz energy alpha^0 ---------------------------------
    %   alpha^0 = ln(delta) + a1 + a2*tau + a*ln(tau)
    %            + sum_k n_k * ln(1 - exp(-theta_k*tau))   (Planck-Einstein)
    % CoolProp IdealGasHelmholtzLead {a1=10.0100905, a2=-4.66434985}; LogTau
    % {a=3.00361975}; PlanckEinstein {n,theta=t}; EnthalpyEntropyOffset
    % {a1=-24.7279903483588, a2=14.0673715241366} (IIR datum) folded into polyN.
    ideal.polyN = [10.0100905 - 24.7279903483588, -4.66434985 + 14.0673715241366]; % [tau^0, tau^1]
    ideal.polyT = [0, 1];
    ideal.logTauN   = 3.00361975;                          % LogTau a
    ideal.peN       = [3.16062357, 0.371258136, 3.56226039, 2.12152336];
    ideal.peTheta   = [3.72204562, 6.30985083, 1.78037889, 1.07087607];
    ideal.pe23N     = 0;                                   % no "2/3" term
    ideal.pe23Theta = 0;
    data.ideal = ideal;

    % --- Residual Helmholtz energy alpha^r ----------------------------------
    % Power / exponential terms (ResidualHelmholtzPower):
    %   sum_k N_k*delta^{d_k}*tau^{t_k}*exp(-delta^{l_k})  (exp factor = 1 when l=0)
    residual.N = [2.075343402, -2.962525996, 0.01001589616, 0.01781347612, ...
                  0.02556929157, 0.002352142637, -8.495553314e-05, ...
                  -0.01535945599, -0.2108816776, -0.01654228806, -0.0118131613, ...
                  -4.16029583e-05, 2.784861664e-05, 1.618686433e-06, ...
                  -0.1064614686, 0.0009369665207, 0.02590095447, -0.04347025025, ...
                  0.1012308449, -0.1100003438, -0.003361012009, 0.0003789190008];
    residual.d = [1, 1, 1, 2, 4, 6, 8, 1, 1, 5, 7, 12, 12, 14, 1, 9, 1, 1, 3, ...
                  3, 5, 9];
    residual.t = [0.5, 1, 2, 2.5, -0.5, 0, 0, -0.5, 1.5, 2.5, -0.5, 0, 0.5, ...
                  -0.5, 4, 4, 2, 4, 12, 14, 0, 14];
    residual.l = [0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 2, 2, 3, 3, 3, 3, ...
                  3, 4];

    % No Gaussian / GaoB / nonanalytic terms (residual.gauss and residual.gaoB
    % are intentionally absent; the engine skips those guarded loops).

    data.residual = residual;

    % --- Saturation ancillary equations (seeds for the EOS Maxwell solve) ---
    % CoolProp "HEOS::R12" ancillaries.  These are NOT property output; they only
    % seed and bracket thermoprops.helmholtz.saturationT / densityTPsat.  CoolProp
    % types: pS = pL (using_tau_r); rhoL = rhoLnoexp; rhoV = rhoV (using_tau_r).
    sat.Tc_K       = 385.12;
    sat.pc_Pa      = 4136100.0;
    sat.rhoc_molm3 = 4672.781255944357;
    sat.pS_n  = [-0.4180899251614923, -6.821426208906223, 1.4450198472690974, ...
                 -1.4837613030063526, -2.1731387101462754, -5.72739817030707];
    sat.pS_t  = [0.894, 1.009, 1.274, 3.0, 4.927, 19.696];
    sat.rhoL_n = [2.6029953147390845, -1.289157172326326, 1.8650658616334528, ...
                  -0.7403291941448226, 24.389351468278143, -67.79326638866661];
    sat.rhoL_t = [0.391, 0.803, 1.301, 2.566, 12.555, 16.134];
    sat.rhoV_n = [-7.9660647155295505, 23.959910083444367, -23.82796401904973, ...
                  3.215927599962643, -4.437766797843962, -3.5598094489847374];
    sat.rhoV_t = [0.499, 0.743, 0.857, 1.368, 3.716, 14.833];
    data.satAncillary = sat;

    % --- Implemented validity envelope (Marx-Pruss-Wagner 1992 / CoolProp) ----
    data.Tmin_K  = 116.099;      % triple-point temperature
    data.Tmax_K  = 525.0;        % CoolProp T_max
    data.Pmax_Pa = 200e6;        % CoolProp p_max
    data.pTriple_Pa = 0.2425500786449211;     % triple-point pressure (CoolProp)

    % Density-solver bracket cap (numerical guard, not a physical claim).
    % Compressed-liquid molar density to 200 MPa peaks under the cap: the cold
    % dense liquid at 116.099 K / 200 MPa is ~16206 mol/m^3 (measured against
    % CoolProp; rhoc ~ 4673 mol/m^3).
    % Supercritical seed (TASK-033): thermoprops.helmholtz.densityTPsat brackets
    % rho(T,P) for T>=Tc by two-sided geometric expansion around the ideal-gas
    % seed P/(R*T) instead of a wide [1e-9, rhoMax] bracket -- same root, fewer
    % fzero iterations.
    data.rhoMax_molm3 = 18000;

    % No melting line (CoolProp HEOS::R12 declares none in its fluid JSON) and no
    % near-critical exclusion band (all residual terms are evaluated, so the EOS
    % is complete; reducing state = critical point, so the native dome reaches
    % the true critical).

    cached = data;
end
