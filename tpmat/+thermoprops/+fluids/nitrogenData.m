function data = nitrogenData()
% thermoprops.fluids.nitrogenData  Coefficient data for the Span-2000 nitrogen Helmholtz EOS.
%
%   data = thermoprops.fluids.nitrogenData()
%
%   Returns the data struct consumed by the thermoprops.helmholtz engine for
%   nitrogen (a pure fluid with a true saturation line).
%
%   Source basis
%   ------------
%     Span, R., Lemmon, E.W., Jacobsen, R.T., Wagner, W., and Yokozeki, A.
%     (2000), "A Reference Equation of State for the Thermodynamic Properties
%     of Nitrogen for Temperatures from 63.151 to 1000 K and Pressures to
%     2200 MPa", J. Phys. Chem. Ref. Data 29(6), 1361-1433.
%
%   Coefficient provenance (OWNER-ACCEPTED 2026-06-16; see docs/API_AND_UNITS.md
%   §4h): the numeric coefficients below are transcribed
%   from the exact Span-2000 nitrogen EOS encoded in CoolProp 7.2.0
%   (CP.get_fluid_param_string("Nitrogen","JSON"), backend "HEOS::Nitrogen"),
%   which is the validation backend pinned for this fluid.  Sourcing the
%   coefficients from the pinned backend's own data (rather than re-keying the
%   journal tables) guarantees the native model and the reference fixtures use
%   identical constants, so agreement is to machine precision rather than
%   table-rounding precision.  The ideal-gas lead constants a1, a2 also fix the
%   reference-state datum to the CoolProp "HEOS::Nitrogen" default with no
%   offset (see referenceState below).  This intentionally differs from the Air
%   precedent (TASK-009 transcribed the journal PDF and reconciled M / datum
%   separately); the owner accepted the CoolProp-derived source for the
%   multiparameter framework fluids.
%
%   See also thermoprops.fluids.Nitrogen, thermoprops.helmholtz.propsTRho,
%            thermoprops.helmholtz.saturationT

    persistent cached
    if ~isempty(cached)
        data = cached;
        return
    end

    data.name = "Nitrogen";

    % --- Constants ----------------------------------------------------------
    data.R_JmolK = 8.31451;          % gas constant used by the EOS (CoolProp)
    data.M_kgmol = 0.02801348;       % molar mass, kg/mol (CoolProp HEOS::Nitrogen)

    % Reducing parameters = critical point (pure fluid).
    data.T_reducing_K       = 126.192;                % Tc, K
    data.rho_reducing_molm3 = 11183.901464580624;     % rhoc, mol/m^3
    data.p_reducing_Pa      = 3395800;                % pc, Pa (info / ancillary)
    data.Tc_K = 126.192;             % critical temperature
    data.pc_Pa = 3395800;            % critical pressure

    % --- Ideal-gas Helmholtz energy alpha^0 ---------------------------------
    %   alpha^0 = ln(delta) + a1 + a2*tau + 2.5*ln(tau)
    %            + sum_k n_k*tau^{t_k}            (power terms, t = -1,-2,-3)
    %            + 1.012941*ln(1 - exp(-theta*tau)),  theta = 3364.011/Tc
    % Lead (a1,a2): CoolProp IdealGasHelmholtzLead {a1,a2}; LogTau a = 2.5;
    % Power: IdealGasHelmholtzPower; Planck-Einstein-FunctionT {n, v=3364.011}.
    ideal.polyN = [-12.76952708, -0.00784163, ...     % a1 (tau^0), a2 (tau^1)
                   -0.0001934819, -1.247742e-05, 6.678326e-08];  % t = -1,-2,-3
    ideal.polyT = [0, 1, -1, -2, -3];
    ideal.logTauN   = 2.5;
    ideal.peN       = 1.012941;
    ideal.peTheta   = 3364.011 / 126.192;             % v / Tcrit
    ideal.pe23N     = 0;                              % no "2/3" term for N2
    ideal.pe23Theta = 0;
    data.ideal = ideal;

    % --- Residual Helmholtz energy alpha^r ----------------------------------
    % Polynomial (l=0, terms 1-6) and exponential (l>=1, terms 7-32):
    %   sum_k N_k*delta^{d_k}*tau^{t_k}*exp(-delta^{l_k})  (exp factor = 1 when l=0)
    residual.N = [ 0.924803575275, -0.492448489428, 0.661883336938, ...
                  -1.92902649201, -0.0622469309629, 0.349943957581, ...
                   0.564857472498, -1.61720005987, -0.481395031883, ...
                   0.421150636384, -0.0161962230825, 0.172100994165, ...
                   0.00735448924933, 0.0168077305479, -0.00107626664179, ...
                  -0.0137318088513, 0.000635466899859, 0.00304432279419, ...
                  -0.0435762336045, -0.0723174889316, 0.0389644315272, ...
                  -0.021220136391, 0.00408822981509, -5.51990017984e-05, ...
                  -0.0462016716479, -0.00300311716011, 0.0368825891208, ...
                  -0.0025585684622, 0.00896915264558, -0.0044151337035, ...
                   0.00133722924858, 0.000264832491957];
    residual.d = [1, 1, 2, 2, 3, 3, 1, 1, 1, 3, 3, 4, 6, 6, 7, 7, 8, 8, ...
                  1, 2, 3, 4, 5, 8, 4, 5, 5, 8, 3, 5, 6, 9];
    residual.t = [0.25, 0.875, 0.5, 0.875, 0.375, 0.75, 0.5, 0.75, 2, 1.25, ...
                  3.5, 1, 0.5, 3, 0, 2.75, 0.75, 2.5, 4, 6, 6, 3, 3, 6, 16, ...
                  11, 15, 12, 12, 7, 4, 16];
    residual.l = [0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, ...
                  2, 2, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4];

    % Gaussian (bell-shaped) terms (4):
    %   N*delta^d*tau^t*exp(-eta*(delta-eps)^2 - beta*(tau-gamma)^2)
    gauss.N     = [19.6688194015, -20.911560073, 0.0167788306989, 2627.67566274];
    gauss.d     = [1, 1, 3, 2];
    gauss.t     = [0, 1, 2, 3];
    gauss.eta   = [20, 20, 15, 25];
    gauss.eps   = [1, 1, 1, 1];
    gauss.beta  = [325, 325, 300, 275];
    gauss.gamma = [1.16, 1.16, 1.13, 1.25];
    residual.gauss = gauss;
    data.residual = residual;

    % --- Saturation ancillary equations (seeds for the EOS Maxwell solve) ---
    % CoolProp "HEOS::Nitrogen" ancillaries.  theta = 1 - T/Tc.  These are NOT
    % property output; they only seed and bracket thermoprops.helmholtz.
    % saturationT / densityTPsat.
    %   psat   = pc  * exp( (Tc/T) * sum n_i*theta^{t_i} )
    %   rhoLiq = rhoc* ( 1 + sum n_i*theta^{t_i} )
    %   rhoVap = rhoc* exp( (Tc/T) * sum n_i*theta^{t_i} )
    sat.Tc_K        = 126.192;
    sat.pc_Pa       = 3395800;
    sat.rhoc_molm3  = 11183.901464580624;
    sat.pS_n  = [7.557523110967278, -15.31423072093374, 2.530452363947435, ...
                 -3.5464937257192077, 2.4443140451500853, -1.089727092432518];
    sat.pS_t  = [0.945, 0.976, 1.134, 4.43, 4.942, 6.222];
    sat.rhoL_n = [3.423788275604014, -2.9664673074957677, 12.095926119341373, ...
                  -13.681823050784574, 4.19110684294756, -0.6241396008655289];
    sat.rhoL_t = [0.396, 0.549, 1.037, 1.209, 1.682, 2.819];
    sat.rhoV_n = [-2.412387653165135, 1.2535963572601478, -6.375300212535008, ...
                  3.257106728291224, -3.263645679265735, 1.2673447905058262];
    sat.rhoV_t = [0.369, 0.556, 0.878, 1.049, 4.174, 6.303];
    data.satAncillary = sat;

    % --- Melting (solid-liquid) boundary, Span-2000 ------------------------
    %   p_melt = p_0 * (1 + a*((T/T_0)^t - 1))
    % (CoolProp "melting_line" polynomial_in_Tr; verified to match the CoolProp
    % melting curve to <0.1% at 70/100/150/200 K.)  States above this line are
    % solid and out of scope.
    melt.type     = "polynomial_in_Tr";   % consumed by thermoprops.fluids.frameworkFluid
    melt.T0_K     = 63.151;
    melt.p0_Pa    = 12523;
    melt.coeff    = 12798.61;
    melt.exponent = 1.78963;
    data.melt = melt;

    % --- Implemented validity envelope (Span-2000 publication range) --------
    data.Tmin_K  = 63.151;       % triple-point temperature
    data.Tmax_K  = 2000.0;       % publication upper bound (CoolProp T_max)
    data.Pmax_Pa = 2200e6;       % publication pressure ceiling (CoolProp p_max)
    data.pTriple_Pa = 12519.78;  % triple-point pressure (info)

    % Density-solver bracket cap (numerical guard, not a physical claim).
    % Liquid molar density stays below this within the 2200 MPa envelope.
    % Supercritical seed (TASK-033): thermoprops.helmholtz.densityTPsat brackets
    % rho(T,P) for T>=Tc by two-sided geometric expansion around the ideal-gas
    % seed P/(R*T) instead of a wide [1e-9, rhoMax] bracket -- same root, fewer
    % fzero iterations.  Dense profiling point 200 K / 50 MPa: iterations 10 -> 7.
    data.rhoMax_molm3 = 90000;

    cached = data;
end
