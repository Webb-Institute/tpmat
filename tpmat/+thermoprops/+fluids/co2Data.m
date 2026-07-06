function data = co2Data()
% thermoprops.fluids.co2Data  Coefficient data for the Span-Wagner-1996 CO2 Helmholtz EOS.
%
%   data = thermoprops.fluids.co2Data()
%
%   Returns the data struct consumed by the thermoprops.helmholtz engine for
%   carbon dioxide (a pure fluid with a true saturation line).
%
%   Source basis
%   ------------
%     Span, R., and Wagner, W. (1996), "A New Equation of State for Carbon
%     Dioxide Covering the Fluid Region from the Triple-Point Temperature to
%     1100 K at Pressures up to 800 MPa", J. Phys. Chem. Ref. Data 25(6),
%     1509-1596.
%
%   Coefficient provenance (framework-fluid policy, owner-accepted 2026-06-16;
%   see docs/API_AND_UNITS.md §4h/§4i): the numeric
%   coefficients below are transcribed from the exact Span-Wagner CO2 EOS
%   encoded in CoolProp 7.2.0 (CP.get_fluid_param_string("CarbonDioxide",
%   "JSON"), backend "HEOS::CarbonDioxide"), the pinned validation backend.
%   Sourcing the coefficients from the pinned backend's own data guarantees the
%   native model and the reference fixtures use identical constants, so
%   agreement is to machine precision rather than table-rounding precision.
%
%   IMPORTANT — nonanalytic critical-region terms are intentionally OMITTED.
%   The Span-Wagner CO2 residual contains three nonanalytic (critical-region)
%   terms of the form
%       N * Delta^b * delta * exp(-C(delta-1)^2 - D(tau-1)^2),
%       Delta = (1-tau + A*((delta-1)^2)^(1/(2*beta)))^2 + B*((delta-1)^2)^a
%   which the current thermoprops.helmholtz engine does not implement (adding
%   that term family is a separate, owner-gated engine extension).  Dropping
%   them keeps D, H, S, U within <=1 % of
%   CoolProp over the whole surface, but degrades cp (C) in a neighborhood of
%   the critical point.  A conservative near-critical exclusion band
%   (data.criticalBand below) raises ThermoPropsMAT:OutOfRange for ALL queries
%   in that region so no value outside the validated 1 % envelope is returned.
%   The three omitted terms are recorded in data.nonAnalyticOmitted for
%   traceability.
%
%   Reference state: IIR (h = 200 kJ/kg, s = 1 kJ/(kg*K) for the saturated
%   liquid at 273.15 K), the CoolProp "HEOS::CarbonDioxide" default datum.  The
%   IIR enthalpy/entropy offset is folded into the ideal-gas lead constants
%   a1,a2 below, so native output sits on the CoolProp datum with no offset.
%
%   See also thermoprops.fluids.CarbonDioxide, thermoprops.helmholtz.propsTRho,
%            thermoprops.helmholtz.saturationT

    persistent cached
    if ~isempty(cached)
        data = cached;
        return
    end

    data.name = "CarbonDioxide";

    % --- Constants ----------------------------------------------------------
    data.R_JmolK = 8.31451;          % gas constant used by the EOS (CoolProp)
    data.M_kgmol = 0.0440098;        % molar mass, kg/mol (CoolProp HEOS::CarbonDioxide)

    % Reducing parameters = critical point (pure fluid).
    data.T_reducing_K       = 304.1282;       % Tc, K
    data.rho_reducing_molm3 = 10624.9063;     % rhoc, mol/m^3
    data.p_reducing_Pa      = 7377300;        % pc, Pa (info / ancillary)
    data.Tc_K  = 304.1282;           % critical temperature
    data.pc_Pa = 7377300;            % critical pressure
    data.rhoc_molm3 = 10624.9063;    % critical density

    % --- Ideal-gas Helmholtz energy alpha^0 ---------------------------------
    %   alpha^0 = ln(delta) + a1 + a2*tau + 2.5*ln(tau)
    %            + sum_k n_k * ln(1 - exp(-theta_k*tau))   (Planck-Einstein)
    % CoolProp IdealGasHelmholtzLead {a1=8.37304456, a2=-3.70454304};
    % LogTau a=2.5; PlanckEinstein {n,theta}; plus an EnthalpyEntropyOffset
    % {a1=-14.4979156224319, a2=8.82013935801453, reference="IIR"} which we fold
    % into the lead constants (a1+=offset.a1, a2+=offset.a2) so the datum is the
    % CoolProp IIR datum with no separate boundary offset.
    ideal.polyN = [8.37304456 - 14.4979156224319, ...   % a1 (tau^0): IIR-folded
                   -3.70454304 + 8.82013935801453];      % a2 (tau^1): IIR-folded
    ideal.polyT = [0, 1];
    ideal.logTauN   = 2.5;
    ideal.peN       = [1.99427042, 0.62105248, 0.41195293, 1.04028922, 0.08327678];
    ideal.peTheta   = [3.15163, 6.1119, 6.77708, 11.32384, 27.08792];
    ideal.pe23N     = 0;                              % no "2/3" term for CO2
    ideal.pe23Theta = 0;
    data.ideal = ideal;

    % --- Residual Helmholtz energy alpha^r ----------------------------------
    % Polynomial (l=0, terms 1-7) and exponential (l>=1, terms 8-34):
    %   sum_k N_k*delta^{d_k}*tau^{t_k}*exp(-delta^{l_k})  (exp factor = 1 when l=0)
    residual.N = [0.388568232032, 2.93854759427, -5.5867188535, ...
                  -0.767531995925, 0.317290055804, 0.548033158978, ...
                  0.122794112203, 2.16589615432, 1.58417351097, ...
                  -0.231327054055, 0.0581169164314, -0.553691372054, ...
                  0.489466159094, -0.0242757398435, 0.0624947905017, ...
                  -0.121758602252, -0.370556852701, -0.0167758797004, ...
                  -0.11960736638, -0.0456193625088, 0.0356127892703, ...
                  -0.00744277271321, -0.00173957049024, -0.0218101212895, ...
                  0.0243321665592, -0.0374401334235, 0.143387157569, ...
                  -0.134919690833, -0.0231512250535, 0.0123631254929, ...
                  0.00210583219729, -0.000339585190264, 0.00559936517716, ...
                  -0.000303351180556];
    residual.d = [1, 1, 1, 1, 2, 2, 3, 1, 2, 4, 5, 5, 5, 6, 6, 6, 1, 1, 4, 4, ...
                  4, 7, 8, 2, 3, 3, 5, 5, 6, 7, 8, 10, 4, 8];
    residual.t = [0, 0.75, 1, 2, 0.75, 2, 0.75, 1.5, 1.5, 2.5, 0, 1.5, 2, 0, 1, ...
                  2, 3, 6, 3, 6, 8, 6, 0, 7, 12, 16, 22, 24, 16, 24, 8, 2, 28, 14];
    residual.l = [0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2, 2, 2, 2, ...
                  2, 2, 2, 3, 3, 3, 4, 4, 4, 4, 4, 4, 5, 6];

    % Gaussian (bell-shaped) terms (5):
    %   N*delta^d*tau^t*exp(-eta*(delta-eps)^2 - beta*(tau-gamma)^2)
    gauss.N     = [-213.654886883, 26641.5691493, -24027.2122046, ...
                   -283.41603424, 212.472844002];
    gauss.d     = [2, 2, 2, 3, 3];
    gauss.t     = [1, 0, 1, 3, 3];
    gauss.eta   = [25, 25, 25, 15, 20];
    gauss.eps   = [1, 1, 1, 1, 1];
    gauss.beta  = [325, 300, 300, 275, 275];
    gauss.gamma = [1.16, 1.19, 1.19, 1.25, 1.22];
    residual.gauss = gauss;
    data.residual = residual;

    % --- Omitted nonanalytic critical-region terms (NOT evaluated) ----------
    % Recorded for traceability only.  See the header note and data.criticalBand.
    na.n    = [-0.666422765408, 0.726086323499, 0.0550686686128];
    na.a    = [3.5, 3.5, 3];
    na.b    = [0.875, 0.925, 0.875];
    na.beta = [0.3, 0.3, 0.3];
    na.A    = [0.7, 0.7, 0.7];
    na.B    = [0.3, 0.3, 1];
    na.C    = [10, 10, 12.5];
    na.D    = [275, 275, 275];
    data.nonAnalyticOmitted = na;

    % --- Saturation ancillary equations (seeds for the EOS Maxwell solve) ---
    % CoolProp "HEOS::CarbonDioxide" ancillaries.  theta = 1 - T/Tc.  NOT
    % property output; they only seed/bracket thermoprops.helmholtz.saturationT
    % / densityTPsat.  Forms (CoolProp pS / rhoLnoexp / rhoV types):
    %   psat   = pc  * exp( (Tc/T) * sum n_i*theta^{t_i} )
    %   rhoLiq = rhoc* ( 1 + sum n_i*theta^{t_i} )
    %   rhoVap = rhoc* exp( (Tc/T) * sum n_i*theta^{t_i} )
    sat.Tc_K       = 304.1282;
    sat.pc_Pa      = 7377300;
    sat.rhoc_molm3 = 10624.9063;
    sat.pS_n  = [-5.867399337600407, -7.10969550015274, 11.022781986239265, ...
                 4.8260764050219995, -6.240803382557819, -6.7009642572439];
    sat.pS_t  = [0.983, 1.322, 1.488, 2.807, 3.571, 1.941];
    sat.rhoL_n = [0.861951794789174, 5.535795098719573, -21.766373764605415, ...
                  20.01416999278327, -2.2218647220786862, 888.2387848519858];
    sat.rhoL_t = [0.264, 0.672, 0.986, 1.092, 1.714, 9.902];
    sat.rhoV_n = [-1.1635587811569494, -3.64216164754343, 2.7773118075713237, ...
                  -3.2573848494624533, -1.9739104682508852, -16.057319994659142];
    sat.rhoV_t = [0.306, 0.569, 0.677, 0.891, 3.206, 6.093];
    data.satAncillary = sat;

    % --- Melting (solid-liquid) boundary, Span-Wagner 1996 ------------------
    %   p_melt = p0 * ( 1 + sum a_i*(T/T0 - 1)^{t_i} )   (CoolProp
    %   polynomial_in_Theta; Theta = T/T0 - 1).  States above this line are
    %   solid and out of scope.  Sublimation (T < T0) is out of scope.
    melt.type  = "polynomial_in_Theta";   % consumed by thermoprops.fluids.frameworkFluid
    melt.T0_K  = 216.592;
    melt.p0_Pa = 517950;
    melt.a     = [1955.539, 2055.4593];
    melt.t     = [1, 2];
    data.melt = melt;

    % --- Implemented validity envelope (Span-Wagner publication / CoolProp) --
    data.Tmin_K  = 216.592;      % triple-point temperature
    data.Tmax_K  = 2000.0;       % CoolProp T_max (publication covers to 1100 K)
    data.Pmax_Pa = 800e6;        % publication / CoolProp pressure ceiling
    data.pTriple_Pa = 517964.34344772575;  % triple-point pressure (CoolProp)

    % Density-solver bracket cap (numerical guard, not a physical claim).
    % Liquid molar density stays below ~36420 mol/m^3 within the 800 MPa
    % envelope; cap is set generously above that.
    % Supercritical seed (TASK-033): thermoprops.helmholtz.densityTPsat brackets
    % rho(T,P) for T>=Tc by two-sided geometric expansion around the ideal-gas
    % seed P/(R*T) instead of a wide [1e-9, rhoMax] bracket -- same root.  Dense
    % profiling point 350 K / 50 MPa: iterations 10 -> 11 (bracket is tighter;
    % the Brent interpolation path happens to add one step for this state).
    data.rhoMax_molm3 = 45000;

    % --- Near-critical exclusion band (nonanalytic terms omitted) -----------
    % Conservative rectangle in (T,P).  Within it ALL queries raise
    % ThermoPropsMAT:OutOfRange (CarbonDioxide.m), because the omitted
    % nonanalytic terms push cp (and, to a lesser extent, density) outside the
    % 1 % validation envelope here.  Band sized from the measured deviation of
    % the truncated EOS vs CoolProp "HEOS::CarbonDioxide" (TASK-013): the worst
    % cp deviation along the critical/Widom ridge (up to ~1.5 %) is contained by
    % 296 K <= T <= 316 K and 6.6 MPa <= P <= 10.0 MPa; D/H/S/U stay <=0.6 %
    % there but the band is applied to all outputs as a conservative guard.
    band.T_K_lo  = 296.0;
    band.T_K_hi  = 316.0;
    band.P_Pa_lo = 6.6e6;
    band.P_Pa_hi = 10.0e6;
    data.criticalBand = band;

    cached = data;
end
