function data = r134aData()
% thermoprops.fluids.r134aData  Coefficient data for the Tillner-Roth-Baehr-1994 R134a Helmholtz EOS.
%
%   data = thermoprops.fluids.r134aData()
%
%   Returns the data struct consumed by the thermoprops.helmholtz engine for
%   R134a (1,1,1,2-tetrafluoroethane), a pure fluid with a true saturation
%   line.  The residual uses only power/exponential term families (no Gaussian,
%   no GaoB, no nonanalytic critical-region terms), so the engine evaluates the
%   COMPLETE EOS — there is no omitted-term exclusion band (contrast CO2).
%
%   Source basis
%   ------------
%     Tillner-Roth, R. and Baehr, H. D. (1994), "An International Standard
%     Formulation for the Thermodynamic Properties of 1,1,1,2-Tetrafluoroethane
%     (HFC-134a) for Temperatures from 170 K to 455 K and Pressures up to
%     70 MPa", J. Phys. Chem. Ref. Data 23(5), 657-729.  This is the EOS pinned
%     by the validation backend "HEOS::R134a".
%
%   Coefficient provenance (framework-fluid policy, owner-accepted 2026-06-16;
%   see docs/API_AND_UNITS.md §4h): the numeric coefficients below are
%   transcribed VERBATIM from the Tillner-Roth-Baehr-1994 R134a EOS encoded in
%   CoolProp 7.2.0 (CP.get_fluid_param_string("R134a","JSON"), backend
%   "HEOS::R134a"), the pinned validation backend.  Sourcing the coefficients
%   and the ideal-gas datum from the pinned backend guarantees the native model
%   and the reference fixtures use identical constants, so agreement is ~1e-5
%   with no datum offset.  The residual contains power/exponential terms only
%   (21 terms); the engine evaluates them all, so NO terms are omitted.
%
%   Ideal-gas note: unlike the other framework fluids (which use
%   Planck-Einstein ideal-gas terms), the pinned R134a alpha0 uses
%   IdealGasHelmholtzPower terms (N*tau^t with fractional t = -0.5, -0.75) in
%   addition to the Lead and LogTau terms.  Those power terms are folded into
%   the engine's generic alpha0 power family (ideal.polyN / ideal.polyT), so no
%   engine change is required; the ideal-gas alpha0 reconstruction was verified
%   against CoolProp's low-level alpha0() to ~1e-16.  There are NO
%   Planck-Einstein terms, so ideal.peN / ideal.peTheta are empty.
%
%   Reference state: IIR — a genuine ASSIGNED datum (like CO2/Propane/Isobutane,
%   unlike the Nitrogen/Ammonia reported datums).  The IIR reference assigns
%   h = 200 kJ/kg and s = 1 kJ/(kg*K) to the saturated liquid at 273.15 K.  In
%   the pinned alpha0 this datum is already carried by the
%   IdealGasHelmholtzLead constants {a1 = -1.019535, a2 = 9.047135} (there is no
%   separate EnthalpyEntropyOffset term), so a1,a2 are taken verbatim and native
%   output and fixtures agree with no boundary offset.
%
%   Melting line: CoolProp 7.2.0 "HEOS::R134a" declares NO melting line in its
%   fluid JSON, so no melting/solid-region guard is applied (matching the
%   backend); the validity envelope still bounds the box.
%
%   See also thermoprops.fluids.R134a, thermoprops.fluids.frameworkFluid,
%            thermoprops.helmholtz.propsTRho, thermoprops.helmholtz.alphaRDerivs

    persistent cached
    if ~isempty(cached)
        data = cached;
        return
    end

    data.name = "R134a";

    % --- Constants ----------------------------------------------------------
    data.R_JmolK = 8.314471;         % gas constant used by the EOS (CoolProp)
    data.M_kgmol = 0.102032;         % molar mass, kg/mol (CoolProp HEOS::R134a)

    % Reducing parameters.  The residual reduces on the EOS reducing state
    % (Tr = 374.18 K, rhor = 4978.830171 mol/m^3).  The TRUE critical point is
    % Tc = 374.21197 K, pc = 4.05928 MPa, rhoc = 5017.5 mol/m^3 -- distinct from
    % the reducing state (this is the published Tillner-Roth-Baehr convention:
    % the reducing density 4978.8 differs from the critical density 5017.5).
    data.T_reducing_K       = 374.18;                 % EOS reducing temperature, K
    data.rho_reducing_molm3 = 4978.830171;            % EOS reducing density, mol/m^3
    data.p_reducing_Pa      = 4059280.0;              % EOS reducing pressure, Pa

    % Operational saturation-dome guard (NOT the thermodynamic critical point).
    % Because the EOS reduces on a state offset from its own critical point, the
    % native EOS-consistent Maxwell construction (thermoprops.helmholtz.
    % saturationT) cleanly separates the two density roots only up to ~373.91 K;
    % it collapses to the trivial rhoLiq = rhoVap branch at 373.92 K (~0.3 K
    % below the true critical 374.212 K).  The dome guard is therefore set at a
    % conservative 373.8 K (with pc = psat(373.8 K)); saturation/two-phase
    % queries above this raise ThermoPropsMAT:OutOfRange (a slightly wider
    % near-critical exclusion than the other framework fluids).  Single-phase
    % forward (T,P) is unaffected: states above 373.8 K route through the
    % (robust, monotonic) supercritical density branch of densityTPsat.  The
    % true critical point (374.212 K / 4.059 MPa) is recorded in the comment
    % above and in docs/API_AND_UNITS.md §4m.  See OWNER REVIEW note in the
    % TASK-017 report.
    data.Tc_K  = 373.8;              % operational saturation/dome guard, K
    data.pc_Pa = 4025170.1;          % psat(373.8 K) -- operational (P,Q) guard pressure
    data.rhoc_molm3 = 4978.830171;   % EOS reducing density (documentary)

    % --- Ideal-gas Helmholtz energy alpha^0 ---------------------------------
    %   alpha^0 = ln(delta) + a1 + a2*tau + a*ln(tau) + sum_k n_k*tau^{t_k}
    % CoolProp IdealGasHelmholtzLead {a1=-1.019535, a2=9.047135} (carries the IIR
    % datum, no separate offset term); LogTau {a=-1.629789}; IdealGasHelmholtz
    % Power {n=[-9.723916,-3.92717], t=[-0.5,-0.75]}.  The lead a1,a2 and the
    % two power terms are all N*tau^t power terms, so they are folded into the
    % engine's generic power family.  No Planck-Einstein terms.
    ideal.polyN = [-1.019535, 9.047135, -9.723916, -3.92717];   % a1, a2, then IG power n
    ideal.polyT = [0, 1, -0.5, -0.75];                          % tau exponents
    ideal.logTauN   = -1.629789;                                % LogTau a
    ideal.peN       = [];                                       % no Planck-Einstein terms
    ideal.peTheta   = [];
    ideal.pe23N     = 0;                                        % no "2/3" term
    ideal.pe23Theta = 0;
    data.ideal = ideal;

    % --- Residual Helmholtz energy alpha^r ----------------------------------
    % Power / exponential terms (ResidualHelmholtzPower):
    %   sum_k N_k*delta^{d_k}*tau^{t_k}*exp(-delta^{l_k})  (exp factor = 1 when l=0)
    residual.N = [0.05586817, 0.498223, 0.02458698, 0.0008570145, ...
                  0.0004788584, -1.800808, 0.2671641, -0.04781652, ...
                  0.01423987, 0.3324062, -0.007485907, 0.0001017263, ...
                  -0.5184567, -0.08692288, 0.2057144, -0.005000457, ...
                  0.0004603262, -0.003497836, 0.006995038, -0.01452184, ...
                  -0.0001285458];
    residual.d = [2, 1, 3, 6, 6, 1, 1, 2, 5, 2, 2, 4, 1, 4, 1, 2, 4, 1, 5, 3, 10];
    residual.t = [-0.5, 0, 0, 0, 1.5, 1.5, 2, 2, 1, 3, 5, 1, 5, 5, 6, ...
                  10, 10, 10, 18, 22, 50];
    residual.l = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 2, 2, 2, 2, 2, 2, 3, 3, 3, 4];

    % No Gaussian / GaoB / nonanalytic terms (residual.gauss and residual.gaoB
    % are intentionally absent; the engine skips those guarded loops).

    data.residual = residual;

    % --- Saturation ancillary equations (seeds for the EOS Maxwell solve) ---
    % CoolProp "HEOS::R134a" ancillaries.  theta = 1 - T/Tc.  These are NOT
    % property output; they only seed and bracket thermoprops.helmholtz.
    % saturationT / densityTPsat.  CoolProp types: pS = pV (using_tau_r);
    % rhoL = rhoLnoexp; rhoV = rhoV (using_tau_r).  The ancillary reducing
    % values (T_r = 374.21 K, pc = 4059280 Pa, rhoc = 5017.053 mol/m^3) are the
    % ancillary fit's own reducing constants; note rhoc here (5017.053) differs
    % from the EOS reducing density (4978.830 mol/m^3) -- harmless because these
    % values only generate seeds.
    sat.Tc_K       = 374.21;
    sat.pc_Pa      = 4059280.0;
    sat.rhoc_molm3 = 5017.053;
    sat.pS_n  = [0.4331478287291047, -9.090302559074352, 2.1476074125217703, ...
                 -1.557687007603464, -3.5020328972698604, 14.958442337201044];
    sat.pS_t  = [0.845, 0.99, 1.14, 2.651, 4.507, 17.235];
    sat.rhoL_n = [18.772731940930015, -51.49939472178225, 40.793536440596085, ...
                  -1481.6500471538966, 1600.534434298925, -67338.52423732559];
    sat.rhoL_t = [0.673, 0.994, 1.257, 5.783, 5.943, 19.94];
    sat.rhoV_n = [-5.147386240766544, 5.34618043286371, -7.611015272838434, ...
                  -28.85436432788653, -9.079306067130748, 64.0];
    sat.rhoV_t = [0.476, 0.966, 1.321, 8.491, 13.463, 13.463];
    data.satAncillary = sat;

    % --- Implemented validity envelope (Tillner-Roth-Baehr 1994 / CoolProp) --
    data.Tmin_K  = 169.85;       % triple-point temperature
    data.Tmax_K  = 455.0;        % CoolProp T_max
    data.Pmax_Pa = 70e6;         % CoolProp p_max
    data.pTriple_Pa = 389.5637885619895;      % triple-point pressure (CoolProp)

    % Density-solver bracket cap (numerical guard, not a physical claim).
    % Compressed-liquid molar density to 70 MPa peaks well under the cap
    % (rhoc ~4979 mol/m^3; the cold dense liquid at 170 K / 70 MPa is
    % ~16256 mol/m^3, measured against CoolProp).
    % Supercritical seed (TASK-033): thermoprops.helmholtz.densityTPsat brackets
    % rho(T,P) for T>=Tc by two-sided geometric expansion around the ideal-gas
    % seed P/(R*T) instead of a wide [1e-9, rhoMax] bracket -- same root, fewer
    % fzero iterations.
    data.rhoMax_molm3 = 25000;

    % No melting line (CoolProp HEOS::R134a declares none in its fluid JSON)
    % and no near-critical exclusion band (all residual terms are evaluated, so
    % the EOS is complete).

    cached = data;
end
