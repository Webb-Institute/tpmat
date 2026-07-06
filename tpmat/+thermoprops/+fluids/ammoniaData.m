function data = ammoniaData()
% thermoprops.fluids.ammoniaData  Coefficient data for the Gao-2020 Ammonia Helmholtz EOS.
%
%   data = thermoprops.fluids.ammoniaData()
%
%   Returns the data struct consumed by the thermoprops.helmholtz engine for
%   ammonia (R-717), a pure fluid with a true saturation line.  Ammonia is the
%   first fluid to exercise the Gao "type-B" residual term family added to the
%   engine in TASK-020 (its pinned CoolProp EOS carries two ResidualHelmholtzGaoB
%   terms in addition to the power/exponential and Gaussian families).
%
%   Source basis
%   ------------
%     Gao, K., Wu, J., Bell, I. H., Harvey, A. H., and Lemmon, E. W. (2020),
%     "A Reference Equation of State with an Analytic Representation of the
%     Third Virial Coefficient for Ammonia", J. Phys. Chem. Ref. Data (BibTeX
%     Gao-JPCRD-2020 in CoolProp 7.2.0).  This is the EOS pinned by the
%     validation backend "HEOS::Ammonia".
%
%   Coefficient provenance (framework-fluid policy, owner-accepted 2026-06-16;
%   see docs/API_AND_UNITS.md §4h): the numeric coefficients below are
%   transcribed VERBATIM from the Gao Ammonia EOS encoded in CoolProp 7.2.0
%   (CP.get_fluid_param_string("Ammonia","JSON"), backend "HEOS::Ammonia"), the
%   pinned validation backend.  Sourcing the coefficients and the ideal-gas
%   datum from the pinned backend guarantees the native model and the reference
%   fixtures use identical constants, so agreement is ~1e-5 with no datum
%   offset.  The residual contains power+exponential, Gaussian, AND two GaoB
%   terms; ALL three families are now evaluated by the engine, so NO terms are
%   omitted and no near-critical exclusion band is required (contrast CO2).
%
%   Reference state: the CoolProp "HEOS::Ammonia" default datum, fixed by the
%   ideal-gas lead constants a1,a2 (no EnthalpyEntropyOffset term in the pinned
%   alpha0, so a1,a2 are taken verbatim and no folding is applied).  The datum
%   is characterized (REPORTED, not assigned) by the saturated-liquid state at
%   273.15 K in the registry/fixture metadata.
%
%   Melting line: CoolProp 7.2.0 "HEOS::Ammonia" declares NO melting line, so no
%   melting/solid-region guard is applied (matching the backend); the validity
%   envelope still bounds the box.
%
%   See also thermoprops.fluids.Ammonia, thermoprops.fluids.frameworkFluid,
%            thermoprops.helmholtz.propsTRho, thermoprops.helmholtz.alphaRDerivs

    persistent cached
    if ~isempty(cached)
        data = cached;
        return
    end

    data.name = "Ammonia";

    % --- Constants ----------------------------------------------------------
    data.R_JmolK = 8.3144598;        % gas constant used by the EOS (CoolProp)
    data.M_kgmol = 0.01703052;       % molar mass, kg/mol (CoolProp HEOS::Ammonia)

    % Reducing parameters = critical point (pure fluid).
    data.T_reducing_K       = 405.56;         % Tc, K
    data.rho_reducing_molm3 = 13696;          % rhoc, mol/m^3
    data.p_reducing_Pa      = 11363391.162815329;   % pc, Pa (info / ancillary)
    data.Tc_K  = 405.56;             % critical temperature
    data.pc_Pa = 11363391.162815329; % critical pressure
    data.rhoc_molm3 = 13696;         % critical density

    % --- Ideal-gas Helmholtz energy alpha^0 ---------------------------------
    %   alpha^0 = ln(delta) + a1 + a2*tau + a*ln(tau)
    %            + sum_k n_k * ln(1 - exp(-theta_k*tau))   (Planck-Einstein)
    % CoolProp IdealGasHelmholtzLead {a1,a2}; LogTau {a=3};
    % PlanckEinstein {n,theta}.  No EnthalpyEntropyOffset term -> a1,a2 verbatim.
    ideal.polyN = [-6.59406093943886, 5.60101151987913];   % a1 (tau^0), a2 (tau^1)
    ideal.polyT = [0, 1];
    ideal.logTauN   = 3;                                   % LogTau a
    ideal.peN       = [2.224, 3.148, 0.9579];
    ideal.peTheta   = [4.0585856593352405, 9.776605187888352, 17.829667620080876];
    ideal.pe23N     = 0;                                   % no "2/3" term
    ideal.pe23Theta = 0;
    data.ideal = ideal;

    % --- Residual Helmholtz energy alpha^r ----------------------------------
    % Power / exponential terms (ResidualHelmholtzPower):
    %   sum_k N_k*delta^{d_k}*tau^{t_k}*exp(-delta^{l_k})  (exp factor = 1 when l=0)
    residual.N = [0.006132232, 1.7395866, -2.2261792, -0.30127553, ...
                  0.08967023, -0.076387037, -0.84063963, -0.27026327];
    residual.d = [4, 1, 1, 2, 3, 3, 2, 3];
    residual.t = [1.0, 0.382, 1.0, 1.0, 0.677, 2.915, 3.51, 1.063];
    residual.l = [0, 0, 0, 0, 0, 2, 2, 1];

    % Gaussian (bell-shaped) terms (ResidualHelmholtzGaussian):
    %   N*delta^d*tau^t*exp(-eta*(delta-eps)^2 - beta*(tau-gamma)^2)
    gauss.N     = [6.212578, -5.7844357, 2.4817542, -2.3739168, 0.01493697, ...
                   -3.7749264, 0.0006254348, -1.7359e-05, -0.13462033, 0.07749072839];
    gauss.d     = [1, 1, 1, 2, 2, 1, 3, 3, 1, 1];
    gauss.t     = [0.655, 1.3, 3.1, 1.4395, 1.623, 0.643, 1.13, 4.5, 1.0, 4.0];
    gauss.eta   = [0.42776, 0.6424, 0.8175, 0.7995, 0.91, 0.3574, 1.21, 4.14, 22.56, 22.68];
    gauss.eps   = [-0.0726, -0.1274, 0.7527, 0.57, 2.2, -0.243, 2.96, 3.02, 0.9574, 0.9576];
    gauss.beta  = [1.708, 1.4865, 2.0915, 2.43, 0.488, 1.1, 0.85, 1.14, 945.64, 993.85];
    gauss.gamma = [1.036, 1.2777, 1.083, 1.2906, 0.928, 0.934, 0.919, 1.852, 1.05897, 1.05277];
    residual.gauss = gauss;

    % Gao "type-B" terms (ResidualHelmholtzGaoB, TASK-020):
    %   N*delta^d*tau^t*exp( eta*(delta-eps)^2 + 1/(b + beta*(tau-gamma)^2) )
    gaoB.N     = [-1.6909858, 0.93739074];
    gaoB.d     = [1, 1];
    gaoB.t     = [4.3315, 4.015];
    gaoB.eta   = [-2.8452, -2.8342];
    gaoB.eps   = [0.4478, 0.44689];
    gaoB.beta  = [0.3696, 0.2962];
    gaoB.gamma = [1.108, 1.313];
    gaoB.b     = [1.244, 0.6826];
    residual.gaoB = gaoB;

    data.residual = residual;

    % --- Saturation ancillary equations (seeds for the EOS Maxwell solve) ---
    % CoolProp "HEOS::Ammonia" ancillaries.  theta = 1 - T/Tc.  NOT property
    % output; they only seed/bracket thermoprops.helmholtz.saturationT /
    % densityTPsat.  CoolProp types: pS = pV (using_tau_r); rhoL = rhoLnoexp;
    % rhoV = rhoV.  (The vapor seed is intentionally a coarse seed only; the
    % EOS-consistent Maxwell solve corrects it — verified across the dome.)
    sat.Tc_K       = 405.56;
    sat.pc_Pa      = 11365000;       % pS ancillary reducing value (CoolProp)
    sat.rhoc_molm3 = 13696;
    sat.pS_n  = [-7.2257, 1.4263, -0.59642, -2.798, -3.7869];
    sat.pS_t  = [1.0, 1.5, 2.0, 3.6, 15.5];
    sat.rhoL_n = [2.447, 5.8341, -25.944, 53.383, -54.411, 22.771];
    sat.rhoL_t = [0.384, 1.65, 2.2, 2.75, 3.35, 4.0];
    sat.rhoV_n = [-0.053296, -3.4589, -6.7572, -17.26, -43.12, -115.18];
    sat.rhoV_t = [0.14, 0.44, 1.314, 3.225, 6.4, 14.0];
    data.satAncillary = sat;

    % --- Implemented validity envelope (Gao 2020 / CoolProp range) ----------
    data.Tmin_K  = 195.495;      % triple-point temperature
    data.Tmax_K  = 725.0;        % CoolProp T_max
    data.Pmax_Pa = 1000e6;       % CoolProp p_max
    data.pTriple_Pa = 6055.81357453296;     % triple-point pressure (CoolProp)

    % Density-solver bracket cap (numerical guard, not a physical claim).
    % Saturated-liquid molar density peaks near ~53000 mol/m^3 (triple point);
    % compressed liquid to 1 GPa stays well under the cap.
    % Supercritical seed (TASK-033): thermoprops.helmholtz.densityTPsat brackets
    % rho(T,P) for T>=Tc by two-sided geometric expansion around the ideal-gas
    % seed P/(R*T) instead of a wide [1e-9, rhoMax] bracket -- same root, fewer
    % fzero iterations.  Dense profiling point 450 K / 50 MPa: iterations 10 -> 8.
    data.rhoMax_molm3 = 75000;

    % No melting line (CoolProp HEOS::Ammonia declares none) and no near-critical
    % exclusion band (the GaoB terms are evaluated, so the EOS is complete).

    cached = data;
end
