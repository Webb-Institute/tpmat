function data = r32Data()
% thermoprops.fluids.r32Data  Coefficient data for the Tillner-Roth-Yokozeki-1997 R32 Helmholtz EOS.
%
%   data = thermoprops.fluids.r32Data()
%
%   Returns the data struct consumed by the thermoprops.helmholtz engine for
%   R32 (difluoromethane, CH2F2 / HFC-32), a pure fluid with a true saturation
%   line.  The residual uses only power/exponential term families (19 terms; no
%   Gaussian, no GaoB, no nonanalytic critical-region terms), so the engine
%   evaluates the COMPLETE EOS — there is no omitted-term exclusion band
%   (contrast CO2).
%
%   Source basis
%   ------------
%     Tillner-Roth, R. and Yokozeki, A. (1997), "An International Standard
%     Equation of State for Difluoromethane (R-32) for Temperatures from the
%     Triple Point at 136.34 K to 435 K and Pressures up to 70 MPa",
%     J. Phys. Chem. Ref. Data 26(6), 1273-1328.  This is the EOS pinned by the
%     validation backend "HEOS::R32".
%
%   Coefficient provenance (framework-fluid policy, owner-accepted 2026-06-16;
%   see docs/API_AND_UNITS.md §4h): the numeric coefficients below are
%   transcribed VERBATIM from the Tillner-Roth-Yokozeki-1997 R32 EOS encoded in
%   CoolProp 7.2.0 (CP.get_fluid_param_string("R32","JSON"), backend
%   "HEOS::R32"), the pinned validation backend.  Sourcing the coefficients and
%   the ideal-gas datum from the pinned backend guarantees the native model and
%   the reference fixtures use identical constants, so agreement is ~1e-5 with no
%   datum offset.  The residual contains power/exponential terms only (19 terms);
%   the engine evaluates them all, so NO terms are omitted.
%
%   Ideal-gas note: the pinned R32 alpha0 uses the standard framework-fluid form
%   — IdealGasHelmholtzLead {a1,a2}, LogTau {a}, and Planck-Einstein terms (like
%   Propane/Isobutane, unlike R134a's IdealGasHelmholtzPower form).  The
%   ideal-gas alpha0 reconstruction was verified against CoolProp's low-level
%   alpha0() to ~1e-16 before transcription.
%
%   Reducing state = critical point: unlike R134a (whose EOS reduces on a state
%   offset from its own critical point), the Tillner-Roth-Yokozeki R32 EOS
%   reduces on the critical point itself (Tc = 351.255 K, rhoc = 8150.0846
%   mol/m^3, pc = 5.782 MPa), so the native EOS-consistent Maxwell construction
%   separates the two saturated-density roots up to essentially the true critical
%   — there is NO wider near-critical saturation exclusion (contrast R134a §4m).
%
%   Reference state: IIR — a genuine ASSIGNED datum (like CO2/Propane/Isobutane/
%   R134a, unlike the Nitrogen/Ammonia reported datums).  The IIR reference
%   assigns h = 200 kJ/kg and s = 1 kJ/(kg*K) to the saturated liquid at
%   273.15 K.  In the pinned alpha0 this datum is already carried by the
%   IdealGasHelmholtzLead constants {a1 = -8.258096, a2 = 6.353098} (there is no
%   separate EnthalpyEntropyOffset term), so a1,a2 are taken verbatim and native
%   output and fixtures agree with no boundary offset (the model reports exactly
%   h = 200000 J/kg, s = 1000 J/(kg*K) at the saturated liquid at 273.15 K).
%
%   Melting line: CoolProp 7.2.0 "HEOS::R32" declares NO melting line in its
%   fluid JSON, so no melting/solid-region guard is applied (matching the
%   backend); the validity envelope still bounds the box.
%
%   See also thermoprops.fluids.R32, thermoprops.fluids.frameworkFluid,
%            thermoprops.helmholtz.propsTRho, thermoprops.helmholtz.alphaRDerivs

    persistent cached
    if ~isempty(cached)
        data = cached;
        return
    end

    data.name = "R32";

    % --- Constants ----------------------------------------------------------
    data.R_JmolK = 8.314471;         % gas constant used by the EOS (CoolProp)
    data.M_kgmol = 0.052024;         % molar mass, kg/mol (CoolProp HEOS::R32)

    % Reducing parameters = critical point (pure fluid; the EOS reduces on the
    % critical point itself, so the reducing density equals the critical
    % density -- contrast R134a).
    data.T_reducing_K       = 351.255;        % Tc, K
    data.rho_reducing_molm3 = 8150.0846;      % rhoc, mol/m^3
    data.p_reducing_Pa      = 5782000.0;      % pc, Pa (EOS reducing state)
    data.Tc_K  = 351.255;            % critical temperature
    data.pc_Pa = 5782000.0;          % critical pressure (EOS reducing value)
    data.rhoc_molm3 = 8150.0846;     % critical density

    % --- Ideal-gas Helmholtz energy alpha^0 ---------------------------------
    %   alpha^0 = ln(delta) + a1 + a2*tau + a*ln(tau)
    %            + sum_k n_k * ln(1 - exp(-theta_k*tau))   (Planck-Einstein)
    % CoolProp IdealGasHelmholtzLead {a1=-8.258096, a2=6.353098} (carries the IIR
    % datum, no separate offset term); LogTau {a=3.004486}; PlanckEinstein
    % {n,theta=t}.  No EnthalpyEntropyOffset term -> a1,a2 verbatim.
    ideal.polyN = [-8.258096, 6.353098];   % a1 (tau^0), a2 (tau^1)
    ideal.polyT = [0, 1];
    ideal.logTauN   = 3.004486;                            % LogTau a
    ideal.peN       = [1.160761, 2.645151, 5.794987, 1.129475];
    ideal.peTheta   = [2.2718538, 11.914421, 5.1415638, 32.768217];
    ideal.pe23N     = 0;                                   % no "2/3" term
    ideal.pe23Theta = 0;
    data.ideal = ideal;

    % --- Residual Helmholtz energy alpha^r ----------------------------------
    % Power / exponential terms (ResidualHelmholtzPower):
    %   sum_k N_k*delta^{d_k}*tau^{t_k}*exp(-delta^{l_k})  (exp factor = 1 when l=0)
    residual.N = [1.046634, -0.5451165, -0.002448595, -0.04877002, ...
                  0.03520158, 0.00162275, 2.377225e-05, 0.029149, ...
                  0.003386203, -0.004202444, 0.0004782025, -0.005504323, ...
                  -0.02418396, 0.4209034, -0.4616537, -1.200513, ...
                  -2.59155, -1.400145, 0.8263017];
    residual.d = [1, 2, 5, 1, 1, 3, 8, 4, 4, 4, 8, 3, 5, 1, 1, 3, 1, 2, 3];
    residual.t = [0.25, 1, -0.25, -1, 2, 2, 0.75, 0.25, 18, 26, -1, ...
                  25, 1.75, 4, 5, 1, 1.5, 1, 0.5];
    residual.l = [0, 0, 0, 0, 0, 0, 0, 0, 4, 3, 1, 4, 1, 2, 2, 1, 1, 1, 1];

    % No Gaussian / GaoB / nonanalytic terms (residual.gauss and residual.gaoB
    % are intentionally absent; the engine skips those guarded loops).

    data.residual = residual;

    % --- Saturation ancillary equations (seeds for the EOS Maxwell solve) ---
    % CoolProp "HEOS::R32" ancillaries.  theta = 1 - T/Tc.  These are NOT
    % property output; they only seed and bracket thermoprops.helmholtz.
    % saturationT / densityTPsat.  CoolProp types: pS = pL (using_tau_r);
    % rhoL = rhoLnoexp; rhoV = rhoV (using_tau_r).
    sat.Tc_K       = 351.255;
    sat.pc_Pa      = 5782000.0;
    sat.rhoc_molm3 = 8150.0846;
    sat.pS_n  = [0.019194334673139708, -6.794802163795212, 9.276391392786632, ...
                 -12.327153852761946, 28.46579606476374, -28.570870718190093];
    sat.pS_t  = [0.531, 0.979, 2.203, 2.382, 3.421, 3.558];
    sat.rhoL_n = [3.0283368557227064, -13.30754793568124, 53.97035773548243, ...
                  -41.10515088784585, 0.6410010855629815, -18.757652443918627];
    sat.rhoL_t = [0.358, 0.676, 0.831, 0.88, 2.592, 16.556];
    sat.rhoV_n = [-0.06522522852577171, -3.3577643698607456, -2.746299718061842, ...
                  -64.77289013657663, 511.3349286855849, -1525.315265366156];
    sat.rhoV_t = [0.069, 0.425, 1.18, 8.115, 12.06, 16.085];
    data.satAncillary = sat;

    % --- Implemented validity envelope (Tillner-Roth-Yokozeki 1997 / CoolProp) -
    data.Tmin_K  = 136.34;       % triple-point temperature
    data.Tmax_K  = 435.0;        % CoolProp T_max
    data.Pmax_Pa = 70e6;         % CoolProp p_max
    data.pTriple_Pa = 47.999893876059375;     % triple-point pressure (CoolProp)

    % Density-solver bracket cap (numerical guard, not a physical claim).
    % Compressed-liquid molar density to 70 MPa peaks under the cap (rhoc ~8150
    % mol/m^3; the cold dense liquid at 137 K / 70 MPa is ~28313 mol/m^3,
    % measured against CoolProp).
    % Supercritical seed (TASK-033): thermoprops.helmholtz.densityTPsat brackets
    % rho(T,P) for T>=Tc by two-sided geometric expansion around the ideal-gas
    % seed P/(R*T) instead of a wide [1e-9, rhoMax] bracket -- same root, fewer
    % fzero iterations.
    data.rhoMax_molm3 = 35000;

    % No melting line (CoolProp HEOS::R32 declares none in its fluid JSON) and no
    % near-critical exclusion band (all residual terms are evaluated, so the EOS
    % is complete; reducing state = critical point, so the native dome reaches
    % the true critical).

    cached = data;
end
