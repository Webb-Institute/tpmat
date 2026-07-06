function data = r22Data()
% thermoprops.fluids.r22Data  Coefficient data for the Kamei-Beyerlein-Jacobsen-1995 R22 Helmholtz EOS.
%
%   data = thermoprops.fluids.r22Data()
%
%   Returns the data struct consumed by the thermoprops.helmholtz engine for
%   R22 (chlorodifluoromethane, CHClF2 / HCFC-22), a pure fluid with a true
%   saturation line.  The residual uses only power/exponential term families
%   (35 terms; no Gaussian, no GaoB, no nonanalytic critical-region terms), so
%   the engine evaluates the COMPLETE EOS — there is no omitted-term exclusion
%   band (contrast CO2).
%
%   Source basis
%   ------------
%     Kamei, A., Beyerlein, S.W. and Jacobsen, R.T. (1995), "Application of
%     Nonlinear Regression in the Development of a Wide Range Formulation for
%     HCFC-22", Int. J. Thermophys. 16(5), 1155-1164 (CoolProp BibTeX
%     Kamei-IJT-1995).  This is the EOS pinned by the validation backend
%     "HEOS::R22".
%
%   Coefficient provenance (framework-fluid policy, owner-accepted 2026-06-16;
%   see docs/API_AND_UNITS.md §4h): the numeric coefficients below are
%   transcribed VERBATIM from the Kamei-Beyerlein-Jacobsen-1995 R22 EOS encoded
%   in CoolProp 7.2.0 (CP.get_fluid_param_string("R22","JSON"), backend
%   "HEOS::R22"), the pinned validation backend.  Sourcing the coefficients and
%   the ideal-gas datum from the pinned backend guarantees the native model and
%   the reference fixtures use identical constants, so agreement is ~1e-5 with no
%   datum offset.  The residual contains power/exponential terms only (35 terms);
%   the engine evaluates them all, so NO terms are omitted.
%
%   Ideal-gas note: unlike the other power-only refrigerants (R134a, R32), the
%   pinned R22 alpha0 is given by CoolProp as a heat-capacity expansion —
%   IdealGasHelmholtzLead {a1,a2}, LogTau {a=-1}, CP0Constant {cp_over_R},
%   CP0PolyT {c,t}, nine PlanckEinstein terms, and an EnthalpyEntropyOffset
%   (IIR).  These are converted to the engine's generic alpha0 form (polyN/polyT
%   power terms, logTauN, peN/peTheta) analytically:
%     * net ln(tau) coefficient  = (LogTau a) + (CP0Constant cp_over_R)
%                                = -1 + 4.00526140446 = 3.00526140446
%       (the cp0/R = c constant integrates to +c*ln(tau); the "-1" from LogTau is
%       the cv = cp - R subtraction).
%     * CP0PolyT cp0/R = c1*T (c1 = 1.20662553e-4, t = 1) integrates to a single
%       power term polyN = -(c1*Tc/2)*tau^-1 (since alpha0_tautau = -(cp0/R)/tau^2
%       and T = Tc/tau).
%     * the constant (tau^0) and linear (tau^1) polyN coefficients are the NET of
%       the IdealGasHelmholtzLead {a1,a2}, the EnthalpyEntropyOffset {a1,a2}, and
%       the CP0Constant/CP0PolyT reference-integration constants (from the T0 =
%       273.15 K integration limit).  Rather than sum those by hand, the net
%       tau^0 and tau^1 coefficients were recovered by matching CoolProp's
%       low-level alpha0() and dalpha0_dTau() at a reference state.
%   The full reconstructed alpha0, dalpha0_dTau, and d2alpha0_dTau2 were verified
%   against CoolProp's low-level values across a (T,rho) grid to ~5e-15 before
%   transcription, so NO engine change is required.
%
%   Reducing state = critical point: the Kamei-Beyerlein-Jacobsen R22 EOS reduces
%   on the critical point itself (Tc = 369.295 K, rhoc = 6058.22 mol/m^3, pc =
%   4.990 MPa), so the native EOS-consistent Maxwell construction separates the
%   two saturated-density roots up to essentially the true critical — there is NO
%   wider near-critical saturation exclusion (like R32, contrast R134a §4m).
%
%   Reference state: IIR — a genuine ASSIGNED datum (like CO2/Propane/Isobutane/
%   R134a/R32, unlike the Nitrogen/Ammonia reported datums).  The IIR reference
%   assigns h = 200 kJ/kg and s = 1 kJ/(kg*K) to the saturated liquid at
%   273.15 K, carried by the pinned alpha0 IdealGasHelmholtzEnthalpyEntropyOffset
%   {a1,a2} folded into the net polyN constant/linear terms above, so native
%   output and fixtures agree with no boundary offset (the model reports exactly
%   h = 200000 J/kg, s = 1000 J/(kg*K) at the saturated liquid at 273.15 K).
%
%   Melting line: CoolProp 7.2.0 "HEOS::R22" declares NO melting line in its
%   fluid JSON, so no melting/solid-region guard is applied (matching the
%   backend); the validity envelope still bounds the box.
%
%   See also thermoprops.fluids.R22, thermoprops.fluids.frameworkFluid,
%            thermoprops.helmholtz.propsTRho, thermoprops.helmholtz.alphaRDerivs,
%            thermoprops.helmholtz.alpha0Derivs

    persistent cached
    if ~isempty(cached)
        data = cached;
        return
    end

    data.name = "R22";

    % --- Constants ----------------------------------------------------------
    data.R_JmolK = 8.31451;          % gas constant used by the EOS (CoolProp)
    data.M_kgmol = 0.086468;         % molar mass, kg/mol (CoolProp HEOS::R22)

    % Reducing parameters = critical point (pure fluid; the EOS reduces on the
    % critical point itself, so the reducing density equals the critical
    % density -- like R32, contrast R134a).
    data.T_reducing_K       = 369.295;        % Tc, K
    data.rho_reducing_molm3 = 6058.22;        % rhoc, mol/m^3
    data.p_reducing_Pa      = 4990000.0;      % pc, Pa (EOS reducing state)
    data.Tc_K  = 369.295;            % critical temperature
    data.pc_Pa = 4990000.0;          % critical pressure (EOS reducing value)
    data.rhoc_molm3 = 6058.22;       % critical density

    % --- Ideal-gas Helmholtz energy alpha^0 ---------------------------------
    %   alpha^0 = ln(delta) + a1 + a2*tau + b*tau^-1 + a*ln(tau)
    %            + sum_k n_k * ln(1 - exp(-theta_k*tau))   (Planck-Einstein)
    % See the header "Ideal-gas note" for the conversion of CoolProp's CP0Constant
    % / CP0PolyT heat-capacity expansion into this generic form (verified against
    % CoolProp alpha0() to ~5e-15).
    %   polyN(1) = net tau^0 constant (Lead a1 + Offset a1 + CP0 ref constants)
    %   polyN(2) = net tau^1 linear   (Lead a2 + Offset a2 + CP0 ref linears)
    %   polyN(3) = -(c1*Tc/2) tau^-1  (CP0PolyT t=1, c1 = 1.20662553e-4)
    ideal.polyN = [-11.853420922628636, 8.086894982106877, -0.0222800387550675];
    ideal.polyT = [0, 1, -1];
    ideal.logTauN   = 3.00526140446;          % net ln(tau): -1 (LogTau) + cp_over_R
    ideal.peN       = [1, 1, 1, 1, 1, 1, 1, 1, 1];
    ideal.peTheta   = [11.78545471777306, 5.240144329059424, 5.111575732138263, ...
                       4.589509308276581, 4.34795618678834, 3.147982615524174, ...
                       2.322026780757931, 1.640223615266927, 1.437630674663887];
    ideal.pe23N     = 0;                                   % no "2/3" term
    ideal.pe23Theta = 0;
    data.ideal = ideal;

    % --- Residual Helmholtz energy alpha^r ----------------------------------
    % Power / exponential terms (ResidualHelmholtzPower):
    %   sum_k N_k*delta^{d_k}*tau^{t_k}*exp(-delta^{l_k})  (exp factor = 1 when l=0)
    residual.N = [0.0695645445236, 25.2275419999, -202.351148311, 350.063090302, ...
                  -223.134648863, 48.8345904592, 0.0108874958556, 0.590315073614, ...
                  -0.689043767432, 0.284224445844, 0.125436457897, -0.0113338666416, ...
                  -0.063138895917, 0.00974021015232, -0.000408406844722, ...
                  0.00074194877357, 0.000315912525922, 8.76009723338e-06, ...
                  -0.000110343340301, -7.05323356879e-05, 0.23585073151, ...
                  -0.192640494729, 0.00375218008557, -4.48926036678e-05, ...
                  0.0198120520635, -0.0356958425255, 0.0319594161562, ...
                  2.60284291078e-06, -0.00897629021967, 0.0345482791645, ...
                  -0.00411831711251, 0.00567428536529, -0.00563368989908, ...
                  0.00191384919423, -0.00178930036389];
    residual.d = [1, 1, 1, 1, 1, 1, 1, 2, 2, 2, 3, 3, 4, 5, 6, 7, 7, 7, 8, 8, ...
                  2, 2, 2, 2, 3, 4, 4, 4, 4, 6, 6, 6, 8, 8, 8];
    residual.t = [-1, 1.75, 2.25, 2.5, 2.75, 3, 5.5, 1.5, 1.75, 3.5, 1, 4.5, ...
                  1.5, 0.5, 4.5, 1, 4, 5, -0.5, 3.5, 5, 7, 12, 15, 3.5, 3.5, ...
                  8, 15, 25, 3, 9, 19, 2, 7, 13];
    residual.l = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, ...
                  2, 2, 2, 2, 3, 2, 2, 2, 4, 2, 2, 4, 2, 2, 4];

    % No Gaussian / GaoB / nonanalytic terms (residual.gauss and residual.gaoB
    % are intentionally absent; the engine skips those guarded loops).

    data.residual = residual;

    % --- Saturation ancillary equations (seeds for the EOS Maxwell solve) ---
    % CoolProp "HEOS::R22" ancillaries.  These are NOT property output; they only
    % seed and bracket thermoprops.helmholtz.saturationT / densityTPsat.  CoolProp
    % types: pS = pV (using_tau_r); rhoL = rhoLnoexp; rhoV = rhoV (using_tau_r).
    sat.Tc_K       = 369.295;
    sat.pc_Pa      = 4990000.0;
    sat.rhoc_molm3 = 6058.22;
    sat.pS_n  = [-7.2670371701641265, 1.2860929616388512, -0.107901197942752, ...
                 -0.989473291657183, -2.9393096353041623, 0.488431917326884];
    sat.pS_t  = [0.999, 1.272, 1.692, 2.74, 4.539, 15.876];
    sat.rhoL_n = [1.854194439375902, 0.5825631843499427, 3.174073656022523, ...
                  -10.117473443656856, 12.021023952475511, -39.81997854716827];
    sat.rhoL_t = [0.351, 0.588, 3.365, 5.022, 6.849, 16.221];
    sat.rhoV_n = [-1.7899191799956613, -1.332183889152018, -2.5626654031276335, ...
                  -5.6750215901718954, 0.6059879695747222, 3.499235901423112];
    sat.rhoV_t = [0.343, 0.528, 1.104, 4.839, 7.214, 11.11];
    data.satAncillary = sat;

    % --- Implemented validity envelope (Kamei-Beyerlein-Jacobsen 1995 / CoolProp)
    data.Tmin_K  = 115.73;       % triple-point temperature
    data.Tmax_K  = 550.0;        % CoolProp T_max
    data.Pmax_Pa = 60e6;         % CoolProp p_max
    data.pTriple_Pa = 0.3794747321972858;     % triple-point pressure (CoolProp)

    % Density-solver bracket cap (numerical guard, not a physical claim).
    % Compressed-liquid molar density to 60 MPa peaks under the cap: the cold
    % dense liquid at 115.73 K / 60 MPa is ~20344 mol/m^3 (measured against
    % CoolProp; rhoc ~ 6058 mol/m^3).
    % Supercritical seed (TASK-033): thermoprops.helmholtz.densityTPsat brackets
    % rho(T,P) for T>=Tc by two-sided geometric expansion around the ideal-gas
    % seed P/(R*T) instead of a wide [1e-9, rhoMax] bracket -- same root, fewer
    % fzero iterations.
    data.rhoMax_molm3 = 25000;

    % No melting line (CoolProp HEOS::R22 declares none in its fluid JSON) and no
    % near-critical exclusion band (all residual terms are evaluated, so the EOS
    % is complete; reducing state = critical point, so the native dome reaches
    % the true critical).

    cached = data;
end
