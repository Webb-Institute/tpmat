function data = r1234yfData()
% thermoprops.fluids.r1234yfData  Coefficient data for the Richter-McLinden-Lemmon-2011 R1234yf Helmholtz EOS.
%
%   data = thermoprops.fluids.r1234yfData()
%
%   Returns the data struct consumed by the thermoprops.helmholtz engine for
%   R1234yf (2,3,3,3-tetrafluoropropene, CF3CF=CH2 / HFO-1234yf), a pure fluid
%   with a true saturation line.  The residual uses power/exponential (10 terms)
%   and Gaussian (5 terms) term families only — no GaoB, no nonanalytic
%   critical-region terms — both already supported by the engine, so the engine
%   evaluates the COMPLETE EOS: there is no omitted-term exclusion band
%   (contrast CO2).
%
%   Source basis
%   ------------
%     Richter, M., McLinden, M.O. and Lemmon, E.W. (2011), "Thermodynamic
%     Properties of 2,3,3,3-Tetrafluoroprop-1-ene (R1234yf): Vapor Pressure and
%     p-rho-T Measurements and an Equation of State", J. Chem. Eng. Data 56(7),
%     3254-3264.  This is the EOS pinned by the validation backend
%     "HEOS::R1234yf".
%
%   Coefficient provenance (framework-fluid policy, owner-accepted 2026-06-16;
%   see docs/API_AND_UNITS.md §4h): the numeric coefficients below are
%   transcribed VERBATIM from the Richter-McLinden-Lemmon-2011 R1234yf EOS
%   encoded in CoolProp 7.2.0 (CP.get_fluid_param_string("R1234yf","JSON"),
%   backend "HEOS::R1234yf"), the pinned validation backend.  Sourcing the
%   coefficients and the ideal-gas datum from the pinned backend guarantees the
%   native model and the reference fixtures use identical constants, so agreement
%   is ~1e-5 with no datum offset.  The residual contains power/exponential
%   (10 terms) and Gaussian (5 terms) families only; the engine evaluates them
%   all, so NO terms are omitted.
%
%   Ideal-gas note: the pinned R1234yf alpha0 uses the standard framework-fluid
%   form — IdealGasHelmholtzLead {a1,a2}, LogTau {a}, and Planck-Einstein terms
%   (like Propane/Isobutane/R32, unlike R134a's IdealGasHelmholtzPower form).
%   The ideal-gas alpha0 reconstruction was verified against CoolProp's low-level
%   alpha0() to ~4e-16 at three probe states before transcription; the residual
%   alphar reconstruction (power + Gaussian) likewise matched CoolProp's
%   alphar() to ~1e-15.
%
%   Reducing state = critical point: like R32 (and unlike R134a, whose EOS
%   reduces on a state offset from its own critical point), the
%   Richter-McLinden-Lemmon R1234yf EOS reduces on the critical point itself
%   (Tc = 367.85 K, rhoc = 4170 mol/m^3, pc = 3.3822 MPa), so the native
%   EOS-consistent Maxwell construction separates the two saturated-density roots
%   up to essentially the true critical — there is NO wider near-critical
%   saturation exclusion (contrast R134a §4m).
%
%   Reference state: IIR — a genuine ASSIGNED datum (like CO2/Propane/Isobutane/
%   R134a/R32, unlike the Nitrogen/Ammonia reported datums).  The IIR reference
%   assigns h = 200 kJ/kg and s = 1 kJ/(kg*K) to the saturated liquid at
%   273.15 K.  In the pinned alpha0 this datum is already carried by the
%   IdealGasHelmholtzLead constants {a1 = -12.837928, a2 = 8.042605} (there is no
%   separate EnthalpyEntropyOffset term), so a1,a2 are taken verbatim and native
%   output and fixtures agree with no boundary offset (the model reports exactly
%   h = 200000 J/kg, s = 1000 J/(kg*K) at the saturated liquid at 273.15 K).
%
%   Melting line: CoolProp 7.2.0 "HEOS::R1234yf" declares NO melting line in its
%   fluid JSON, so no melting/solid-region guard is applied (matching the
%   backend); the validity envelope still bounds the box.
%
%   See also thermoprops.fluids.R1234yf, thermoprops.fluids.frameworkFluid,
%            thermoprops.helmholtz.propsTRho, thermoprops.helmholtz.alphaRDerivs

    persistent cached
    if ~isempty(cached)
        data = cached;
        return
    end

    data.name = "R1234yf";

    % --- Constants ----------------------------------------------------------
    data.R_JmolK = 8.314472;         % gas constant used by the EOS (CoolProp)
    data.M_kgmol = 0.1140415928;     % molar mass, kg/mol (CoolProp HEOS::R1234yf)

    % Reducing parameters = critical point (pure fluid; the EOS reduces on the
    % critical point itself, so the reducing density equals the critical
    % density -- like R32, contrast R134a).
    data.T_reducing_K       = 367.85;         % Tc, K
    data.rho_reducing_molm3 = 4170.0;         % rhoc, mol/m^3
    data.p_reducing_Pa      = 3382200.0;      % pc, Pa (EOS reducing state)
    data.Tc_K  = 367.85;             % critical temperature
    data.pc_Pa = 3382200.0;          % critical pressure (EOS reducing value)
    data.rhoc_molm3 = 4170.0;        % critical density

    % --- Ideal-gas Helmholtz energy alpha^0 ---------------------------------
    %   alpha^0 = ln(delta) + a1 + a2*tau + a*ln(tau)
    %            + sum_k n_k * ln(1 - exp(-theta_k*tau))   (Planck-Einstein)
    % CoolProp IdealGasHelmholtzLead {a1=-12.837928, a2=8.042605} (carries the
    % IIR datum, no separate offset term); LogTau {a=4.944}; PlanckEinstein
    % {n,theta=t}.  No EnthalpyEntropyOffset term -> a1,a2 verbatim.
    ideal.polyN = [-12.837928, 8.042605];  % a1 (tau^0), a2 (tau^1)
    ideal.polyT = [0, 1];
    ideal.logTauN   = 4.944;                               % LogTau a
    ideal.peN       = [7.549, 1.537, 2.03, 7.455];
    ideal.peTheta   = [1.951882560826424, 2.384123963572108, ...
                       12.13809976892755, 4.770966426532554];
    ideal.pe23N     = 0;                                   % no "2/3" term
    ideal.pe23Theta = 0;
    data.ideal = ideal;

    % --- Residual Helmholtz energy alpha^r ----------------------------------
    % Power / exponential terms (ResidualHelmholtzPower):
    %   sum_k N_k*delta^{d_k}*tau^{t_k}*exp(-delta^{l_k})  (exp factor = 1 when l=0)
    residual.N = [0.04592563, 1.546958, -2.355237, -0.4827835, 0.1758022, ...
                  -1.210006, -0.6177084, 0.6805262, -0.6968555, -0.02695779];
    residual.d = [4, 1, 1, 2, 3, 1, 3, 2, 2, 7];
    residual.t = [1, 0.32, 0.929, 0.94, 0.38, 2.28, 1.76, 0.97, 2.44, 1.05];
    residual.l = [0, 0, 0, 0, 0, 2, 2, 1, 2, 1];

    % Gaussian terms (ResidualHelmholtzGaussian):
    %   G = N*delta^d*tau^t*exp(-eta*(delta-eps)^2 - beta*(tau-gamma)^2)
    gauss.N     = [1.389966, -0.4777136, -0.1975184, -1.147646, 0.0003428541];
    gauss.d     = [1, 1, 3, 3, 2];
    gauss.t     = [1.4, 3, 3.5, 1, 3.5];
    gauss.eta   = [1.02, 1.336, 1.055, 5.84, 16.2];
    gauss.eps   = [0.712, 0.91, 0.677, 0.718, 1.64];
    gauss.beta  = [1.42, 2.31, 0.89, 80, 108];
    gauss.gamma = [1.13, 0.67, 0.46, 1.28, 1.2];
    residual.gauss = gauss;

    % No GaoB / nonanalytic terms (residual.gaoB is intentionally absent; the
    % engine skips that guarded loop).

    data.residual = residual;

    % --- Saturation ancillary equations (seeds for the EOS Maxwell solve) ---
    % CoolProp "HEOS::R1234yf" ancillaries.  theta = 1 - T/Tc.  These are NOT
    % property output; they only seed and bracket thermoprops.helmholtz.
    % saturationT / densityTPsat.  CoolProp types: pS = pL (using_tau_r);
    % rhoL = rhoLnoexp; rhoV = rhoV (using_tau_r).
    sat.Tc_K       = 367.85;
    sat.pc_Pa      = 3382200.0;
    sat.rhoc_molm3 = 4170.0;
    sat.pS_n  = [0.21867168915151047, -6.7020534970313275, ...
                 -3.934488354412444, 39309.745547798695, ...
                 18.183182049398063, -3883.103380695622];
    sat.pS_t  = [0.728, 0.961, 3.78, 17.277, 7.967, 14.02];
    sat.rhoL_n = [2.321825326575359, -3.520638555089873, ...
                  20.18646332917161, -160.37050775728997, ...
                  147.68109685289284, -63578.64918999199];
    sat.rhoL_t = [0.365, 1.247, 1.765, 2.484, 2.593, 16.586];
    sat.rhoV_n = [-3.24158284550283, 2.612924555839616, ...
                  -26.216566273272992, 115.70400813769209, ...
                  -101.3078910128961, 9.031472717572315];
    sat.rhoV_t = [0.398, 0.952, 1.466, 2.053, 2.242, 4.989];
    data.satAncillary = sat;

    % --- Implemented validity envelope (Richter-McLinden-Lemmon 2011 / CoolProp) -
    data.Tmin_K  = 220.0;        % triple-point temperature
    data.Tmax_K  = 410.0;        % CoolProp T_max
    data.Pmax_Pa = 30e6;         % CoolProp p_max
    data.pTriple_Pa = 31507.558848475514;     % triple-point pressure (CoolProp)

    % Density-solver bracket cap (numerical guard, not a physical claim).
    % Compressed-liquid molar density to 30 MPa peaks near ~12130 mol/m^3
    % (220 K / 30 MPa, measured against CoolProp), well under the cap.
    % Supercritical seed (TASK-033): thermoprops.helmholtz.densityTPsat brackets
    % rho(T,P) for T>=Tc by two-sided geometric expansion around the ideal-gas
    % seed P/(R*T) instead of a wide [1e-9, rhoMax] bracket -- same root, fewer
    % fzero iterations.
    data.rhoMax_molm3 = 20000;

    % No melting line (CoolProp HEOS::R1234yf declares none in its fluid JSON)
    % and no near-critical exclusion band (all residual terms are evaluated, so
    % the EOS is complete; reducing state = critical point, so the native dome
    % reaches the true critical).

    cached = data;
end
