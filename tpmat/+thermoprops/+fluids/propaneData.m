function data = propaneData()
% thermoprops.fluids.propaneData  Coefficient data for the Lemmon-2009 Propane Helmholtz EOS.
%
%   data = thermoprops.fluids.propaneData()
%
%   Returns the data struct consumed by the thermoprops.helmholtz engine for
%   propane (R-290), a pure fluid with a true saturation line.  The residual
%   uses only power/exponential and Gaussian term families (no GaoB, no
%   nonanalytic critical-region terms), so the engine evaluates the COMPLETE
%   EOS — there is no omitted-term exclusion band (contrast CO2).
%
%   Source basis
%   ------------
%     Lemmon, E. W., McLinden, M. O., and Wagner, W. (2009), "Thermodynamic
%     Properties of Propane.  III.  A Reference Equation of State for
%     Temperatures from the Melting Line to 650 K and Pressures up to 1000 MPa",
%     J. Chem. Eng. Data 54(12), 3141-3180.  This is the EOS pinned by the
%     validation backend "HEOS::n-Propane".
%
%   Coefficient provenance (framework-fluid policy, owner-accepted 2026-06-16;
%   see docs/API_AND_UNITS.md §4h): the numeric coefficients below are
%   transcribed VERBATIM from the Lemmon-2009 propane EOS encoded in CoolProp
%   7.2.0 (CP.get_fluid_param_string("n-Propane","JSON"), backend
%   "HEOS::n-Propane"), the pinned validation backend.  Sourcing the
%   coefficients and the ideal-gas datum from the pinned backend guarantees the
%   native model and the reference fixtures use identical constants, so
%   agreement is ~1e-5 with no datum offset.  The residual contains
%   power+exponential and Gaussian terms only; both families are evaluated by
%   the engine, so NO terms are omitted.
%
%   Reference state: IIR — a genuine ASSIGNED datum (like CO2, unlike the
%   Nitrogen/Ammonia reported datums).  The IIR reference assigns h = 200 kJ/kg
%   and s = 1 kJ/(kg*K) to the saturated liquid at 273.15 K.  This is the
%   CoolProp "HEOS::n-Propane" default datum, folded into the ideal-gas lead
%   constants a1,a2 (no separate EnthalpyEntropyOffset term in the pinned
%   alpha0, so a1,a2 are taken verbatim), so native output and fixtures agree
%   with no offset.
%
%   Melting line: CoolProp 7.2.0 "HEOS::n-Propane" declares NO melting line in
%   its fluid JSON, so no melting/solid-region guard is applied (matching the
%   backend); the validity envelope still bounds the box.
%
%   See also thermoprops.fluids.Propane, thermoprops.fluids.frameworkFluid,
%            thermoprops.helmholtz.propsTRho, thermoprops.helmholtz.alphaRDerivs

    persistent cached
    if ~isempty(cached)
        data = cached;
        return
    end

    data.name = "Propane";

    % --- Constants ----------------------------------------------------------
    data.R_JmolK = 8.314472;         % gas constant used by the EOS (CoolProp)
    data.M_kgmol = 0.04409562;       % molar mass, kg/mol (CoolProp HEOS::n-Propane)

    % Reducing parameters = critical point (pure fluid).
    data.T_reducing_K       = 369.89;         % Tc, K
    data.rho_reducing_molm3 = 5000.0;         % rhoc, mol/m^3
    data.p_reducing_Pa      = 4251200.0;      % pc, Pa (EOS reducing state)
    data.Tc_K  = 369.89;             % critical temperature
    data.pc_Pa = 4251200.0;          % critical pressure (EOS reducing value)
    data.rhoc_molm3 = 5000.0;        % critical density

    % --- Ideal-gas Helmholtz energy alpha^0 ---------------------------------
    %   alpha^0 = ln(delta) + a1 + a2*tau + a*ln(tau)
    %            + sum_k n_k * ln(1 - exp(-theta_k*tau))   (Planck-Einstein)
    % CoolProp IdealGasHelmholtzLead {a1,a2}; LogTau {a=3};
    % PlanckEinstein {n,theta=t}.  No EnthalpyEntropyOffset term -> a1,a2 verbatim
    % (the IIR datum is already folded into a1,a2).
    ideal.polyN = [-4.970583, 4.29352];   % a1 (tau^0), a2 (tau^1)
    ideal.polyT = [0, 1];
    ideal.logTauN   = 3;                                   % LogTau a
    ideal.peN       = [3.043, 5.874, 9.337, 7.922];
    ideal.peTheta   = [1.062478, 3.344237, 5.363757, 11.762957];
    ideal.pe23N     = 0;                                   % no "2/3" term
    ideal.pe23Theta = 0;
    data.ideal = ideal;

    % --- Residual Helmholtz energy alpha^r ----------------------------------
    % Power / exponential terms (ResidualHelmholtzPower):
    %   sum_k N_k*delta^{d_k}*tau^{t_k}*exp(-delta^{l_k})  (exp factor = 1 when l=0)
    residual.N = [0.042910051, 1.7313671, -2.4516524, 0.34157466, -0.46047898, ...
                  -0.66847295, 0.20889705, 0.19421381, -0.22917851, ...
                  -0.60405866, 0.066680654];
    residual.d = [4, 1, 1, 2, 2, 1, 3, 6, 6, 2, 3];
    residual.t = [1, 0.33, 0.8, 0.43, 0.9, 2.46, 2.09, 0.88, 1.09, 3.25, 4.62];
    residual.l = [0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2];

    % Gaussian (bell-shaped) terms (ResidualHelmholtzGaussian):
    %   N*delta^d*tau^t*exp(-eta*(delta-eps)^2 - beta*(tau-gamma)^2)
    gauss.N     = [0.017534618, 0.33874242, 0.22228777, -0.23219062, ...
                   -0.09220694, -0.47575718, -0.017486824];
    gauss.d     = [1, 1, 1, 2, 2, 4, 1];
    gauss.t     = [0.76, 2.5, 2.75, 3.05, 2.55, 8.4, 6.75];
    gauss.eta   = [0.963, 1.977, 1.917, 2.307, 2.546, 3.28, 14.6];
    gauss.eps   = [1.283, 0.6936, 0.788, 0.473, 0.8577, 0.271, 0.948];
    gauss.beta  = [2.33, 3.47, 3.15, 3.19, 0.92, 18.8, 547.8];
    gauss.gamma = [0.684, 0.829, 1.419, 0.817, 1.5, 1.426, 1.093];
    residual.gauss = gauss;

    data.residual = residual;

    % --- Saturation ancillary equations (seeds for the EOS Maxwell solve) ---
    % CoolProp "HEOS::n-Propane" ancillaries.  theta = 1 - T/Tc.  These are NOT
    % property output; they only seed and bracket thermoprops.helmholtz.
    % saturationT / densityTPsat.  CoolProp types: pS = pV (using_tau_r);
    % rhoL = rhoLnoexp; rhoV = rhoV (using_tau_r).
    sat.Tc_K       = 369.89;
    sat.pc_Pa      = 4251200.0;
    sat.rhoc_molm3 = 5000.0;
    sat.pS_n  = [-23.998635747391152, 18.31301760523324, -0.42240851966839504, ...
                 -2.737829881379896, 0.257888414168987, -1.3113462226130783];
    sat.pS_t  = [1.05, 1.084, 2.259, 4.287, 7.66, 18.584];
    sat.rhoL_n = [2.104068052280433, 0.3371892411622086, 0.4401223810964251, ...
                  -3.5679018989260567, 59.93889697061387, -70.9402469085883];
    sat.rhoL_t = [0.368, 0.875, 3.009, 9.51, 15.381, 17.001];
    sat.rhoV_n = [-3.401360845132903, -1.9443653795380451, -0.4101211459709529, ...
                  -15.598374206544214, 15.844867806184942, -15.298907422332046];
    sat.rhoV_t = [0.431, 1.339, 2.091, 6.822, 8.214, 19.706];
    data.satAncillary = sat;

    % --- Implemented validity envelope (Lemmon 2009 / CoolProp range) -------
    data.Tmin_K  = 85.525;       % triple-point temperature
    data.Tmax_K  = 650.0;        % CoolProp T_max
    data.Pmax_Pa = 1000e6;       % CoolProp p_max
    data.pTriple_Pa = 0.00017184840809308612;   % triple-point pressure (CoolProp)

    % Density-solver bracket cap (numerical guard, not a physical claim).
    % Compressed-liquid molar density to 1 GPa peaks near ~20000 mol/m^3
    % (measured against CoolProp), well under the cap.
    % Supercritical seed (TASK-033): thermoprops.helmholtz.densityTPsat brackets
    % rho(T,P) for T>=Tc by two-sided geometric expansion around the ideal-gas
    % seed P/(R*T) instead of a wide [1e-9, rhoMax] bracket -- same root, fewer
    % fzero iterations.  Dense profiling point 400 K / 30 MPa: iterations 12 -> 8.
    data.rhoMax_molm3 = 30000;

    % No melting line (CoolProp HEOS::n-Propane declares none in its fluid JSON)
    % and no near-critical exclusion band (all residual terms are evaluated, so
    % the EOS is complete).

    cached = data;
end
