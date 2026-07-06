function data = r152aData()
% thermoprops.fluids.r152aData  Coefficient data for the Outcalt-McLinden-1996 R152a Helmholtz EOS.
%
%   data = thermoprops.fluids.r152aData()
%
%   Returns the data struct consumed by the thermoprops.helmholtz engine for
%   R152a (1,1-difluoroethane, CHF2CH3 / HFC-152a), a pure fluid with a true
%   saturation line.  The residual uses only power/exponential term families
%   (40 terms; no Gaussian, no GaoB, no nonanalytic critical-region terms), so
%   the engine evaluates the COMPLETE EOS — there is no omitted-term exclusion
%   band (contrast CO2).
%
%   Source basis
%   ------------
%     Outcalt, S.L. and McLinden, M.O. (1996), "A modified Benedict-Webb-Rubin
%     equation of state for the thermodynamic properties of R152a
%     (1,1-difluoroethane)", J. Phys. Chem. Ref. Data 25(2), 605-636 (CoolProp
%     BibTeX Outcalt-JPCRD-1996-R152A).  This is the EOS pinned by the
%     validation backend "HEOS::R152a".
%
%   Coefficient provenance (framework-fluid policy, owner-accepted 2026-06-16;
%   see docs/API_AND_UNITS.md §4h): the numeric coefficients below are
%   transcribed VERBATIM from the Outcalt-McLinden-1996 R152a EOS encoded in
%   CoolProp 7.2.0 (CP.get_fluid_param_string("R152a","JSON"), backend
%   "HEOS::R152a"), the pinned validation backend.  Sourcing the coefficients and
%   the ideal-gas datum from the pinned backend guarantees the native model and
%   the reference fixtures use identical constants, so agreement is ~1e-5 with no
%   datum offset.  The residual contains power/exponential terms only (40 terms;
%   d, t may be zero/fractional, l in {0,2}); the engine evaluates them all, so
%   NO terms are omitted.
%
%   Ideal-gas note: unlike the pure Planck-Einstein framework fluids
%   (R12/R32/R134a/Propane), the pinned R152a alpha0 carries an
%   IdealGasHelmholtzCP0PolyT heat-capacity polynomial (cp0/R = sum c_k T^{t_k},
%   c = [3.354951, 1.09864910678e-02, 2.50161504325e-05, -2.78744429549e-08],
%   t = [0,1,2,3], T0 = 298.15 K) in addition to IdealGasHelmholtzLead {a1,a2},
%   LogTau {a=-1}, and an IdealGasHelmholtzEnthalpyEntropyOffset (IIR).  There
%   are NO Planck-Einstein terms.  The CP0PolyT polynomial is converted
%   analytically to the engine's generic alpha0 power family:
%     * the constant term (t=0, c0) adds c0 to the ln(tau) coefficient, so the
%       net logTau coefficient is c0 + (LogTau a) = 3.354951 + (-1) = 2.354951;
%     * each non-constant term c_k T^{t_k} (t_k>0) contributes one power term
%       N*tau^{-t_k} with N = -c_k*Tc^{t_k}/(t_k*(t_k+1)) (because
%       cv0/R = -tau^2*alpha0_tautau and T = Tc/tau), giving the tau^-1/-2/-3
%       coefficients below.
%   The net tau^0 (constant) and tau^1 (linear) polyN coefficients are the NET of
%   IdealGasHelmholtzLead {a1,a2}, the EnthalpyEntropyOffset {a1,a2}, and the
%   CP0PolyT reference-integration constants (T0 = 298.15 K); rather than sum
%   those by hand they were recovered by matching CoolProp's low-level alpha0()
%   and dalpha0_dTau() at a reference state.  The full reconstructed alpha0,
%   dalpha0_dTau, and d2alpha0_dTau2 were verified against CoolProp's low-level
%   values across a (T,rho) grid to ~5e-15 before transcription, so NO engine
%   change is required.
%
%   Reducing state = critical point: the Outcalt-McLinden R152a EOS reduces on
%   the critical point itself (Tc = 386.411 K, rhoc = 5571.45 mol/m^3, pc =
%   4.52 MPa), so the native EOS-consistent Maxwell construction separates the
%   two saturated-density roots up to essentially the true critical — there is NO
%   wider near-critical saturation exclusion (like R32, contrast R134a §4m).
%
%   Reference state: IIR — a genuine ASSIGNED datum (like CO2/Propane/Isobutane/
%   R134a/R32/R22/R12/R143a).  The IIR reference assigns h = 200 kJ/kg and s =
%   1 kJ/(kg*K) to the saturated liquid at 273.15 K, carried by the pinned alpha0
%   IdealGasHelmholtzEnthalpyEntropyOffset {a1,a2} folded into the net polyN
%   constant/linear terms above, so native output and fixtures agree with no
%   boundary offset (the model reports exactly h = 200000 J/kg, s = 1000 J/(kg*K)
%   at the saturated liquid at 273.15 K).
%
%   Melting line: CoolProp 7.2.0 "HEOS::R152a" declares NO melting line in its
%   fluid JSON, so no melting/solid-region guard is applied (matching the
%   backend); the validity envelope still bounds the box.
%
%   See also thermoprops.fluids.R152a, thermoprops.fluids.frameworkFluid,
%            thermoprops.helmholtz.propsTRho, thermoprops.helmholtz.alphaRDerivs,
%            thermoprops.helmholtz.alpha0Derivs

    persistent cached
    if ~isempty(cached)
        data = cached;
        return
    end

    data.name = "R152a";

    % --- Constants ----------------------------------------------------------
    data.R_JmolK = 8.314471;         % gas constant used by the EOS (CoolProp)
    data.M_kgmol = 0.066051;         % molar mass, kg/mol (CoolProp HEOS::R152a)

    % Reducing parameters = critical point (pure fluid; the EOS reduces on the
    % critical point itself, so the reducing density equals the critical
    % density -- like R32, contrast R134a).
    data.T_reducing_K       = 386.411;        % Tc, K
    data.rho_reducing_molm3 = 5571.45;        % rhoc, mol/m^3
    data.p_reducing_Pa      = 4520000.0;      % pc, Pa (EOS reducing state)
    data.Tc_K  = 386.411;            % critical temperature
    data.pc_Pa = 4520000.0;          % critical pressure (EOS reducing value)
    data.rhoc_molm3 = 5571.45;       % critical density

    % --- Ideal-gas Helmholtz energy alpha^0 ---------------------------------
    %   alpha^0 = ln(delta) + a1 + a2*tau + A1*tau^-1 + A2*tau^-2 + A3*tau^-3
    %            + a*ln(tau)
    % See the header "Ideal-gas note" for the conversion of CoolProp's CP0PolyT
    % heat-capacity polynomial (c,t above) into the tau^-1/-2/-3 power terms and
    % the net logTau coefficient (2.354951), and for the recovery of the net
    % tau^0 / tau^1 constants (verified against CoolProp alpha0() to ~5e-15).
    % There are NO Planck-Einstein terms for R152a.
    %   polyN(1) = net tau^0 constant   polyN(2) = net tau^1 linear
    %   polyN(3) = A1 tau^-1   polyN(4) = A2 tau^-2   polyN(5) = A3 tau^-3
    ideal.polyN = [-7.95050677162796, 6.8700786565407235, ...
                   -2.122650499999833, -0.6225413333328242, 0.13402116666643668];
    ideal.polyT = [0, 1, -1, -2, -3];
    ideal.logTauN   = 2.354951;                           % net ln(tau): c0 + LogTau a
    ideal.peN       = [];                                 % no Planck-Einstein terms
    ideal.peTheta   = [];
    ideal.pe23N     = 0;                                  % no "2/3" term
    ideal.pe23Theta = 0;
    data.ideal = ideal;

    % --- Residual Helmholtz energy alpha^r ----------------------------------
    % Power / exponential terms (ResidualHelmholtzPower):
    %   sum_k N_k*delta^{d_k}*tau^{t_k}*exp(-delta^{l_k})  (exp factor = 1 when l=0)
    residual.N = [-3.546579500185174, -0.3646312799563631, 0.03332333306112814, ...
                  -0.6809684338301859, 7.352126481028035, -11.247306378057129, ...
                  5.499167142976577, -2.401863270213656, -0.07090364464394744, ...
                  -0.2132008868213696, 0.19783973673284624, 1.824947698265976, ...
                  -0.08605464767044602, 0.8881373668542004, -0.9661273471407772, ...
                  -0.09852234785295554, 0.018341936863418316, -0.03385502040688226, ...
                  0.012492110085780536, -0.002210567071037713, 0.002168791332779416, ...
                  -0.0002335976904702689, 3.546579500185174, 0.3646312799563631, ...
                  -0.03332333306112814, 2.7613383040168675, -0.06911857102367282, ...
                  -0.03332333306112814, 0.7827613268561544, -0.03455928551183641, ...
                  0.13781353206688696, 0.1861731258152156, -0.03411193928992716, ...
                  0.04593784402229564, 0.021647001270605894, -0.00852798482248179, ...
                  0.006203940397171849, 0.0018521029114874565, 0.00101674662708817, ...
                  0.0012407880794343695];
    residual.d = [0, 0, 0, 1, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 4, 5, 5, 6, 7, 7, ...
                  8, 0, 0, 0, 2, 2, 2, 4, 4, 4, 6, 6, 6, 8, 8, 8, 10, 10, 10];
    residual.t = [3, 4, 5, 0, 0.5, 1, 2, 3, 0, 1, 2, 3, 0, 1, 2, 1, 2, 3, 2, 2, 3, ...
                  3, 3, 4, 5, 3, 4, 5, 3, 4, 5, 3, 4, 5, 3, 4, 5, 3, 4, 5];
    residual.l = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, ...
                  0, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2];

    % No Gaussian / GaoB / nonanalytic terms (residual.gauss and residual.gaoB
    % are intentionally absent; the engine skips those guarded loops).

    data.residual = residual;

    % --- Saturation ancillary equations (seeds for the EOS Maxwell solve) ---
    % CoolProp "HEOS::R152a" ancillaries.  These are NOT property output; they
    % only seed and bracket thermoprops.helmholtz.saturationT / densityTPsat.
    % CoolProp types: pS = pL (using_tau_r); rhoL = rhoLnoexp; rhoV = rhoV
    % (using_tau_r).  pS reducing_value = p_reducing (4.52 MPa); rhoL/rhoV
    % reducing_value = rho_reducing (5571.45 mol/m^3).
    sat.Tc_K       = 386.411;
    sat.pc_Pa      = 4520000.0;
    sat.rhoc_molm3 = 5571.45;
    sat.pS_n  = [-0.002091012267118934, -6.995494450649338, 0.9348417755500018, ...
                 -3.706406451221934, -66.08072669965013, 122.73360925177803];
    sat.pS_t  = [0.049, 0.993, 1.692, 3.445, 15.803, 17.838];
    sat.rhoL_n = [0.27636163699950356, 2.512764633534828, 162.8086512811143, ...
                  345.16760517849104, -475.5953680253087, -1773.7454734026196];
    sat.rhoL_t = [0.091, 0.499, 16.122, 16.122, 19.05, 19.528];
    sat.rhoV_n = [-24.05629942535681, 24.599913141549887, -10.746520376686876, ...
                  5.86362610412505, -3.7063275045589696, -4.904962359487088];
    sat.rhoV_t = [0.162, 0.168, 0.621, 0.787, 2.442, 7.345];
    data.satAncillary = sat;

    % --- Implemented validity envelope (Outcalt-McLinden 1996 / CoolProp) ------
    data.Tmin_K  = 154.56;       % triple-point temperature
    data.Tmax_K  = 500.0;        % CoolProp T_max
    data.Pmax_Pa = 58e6;         % CoolProp p_max
    data.pTriple_Pa = 64.13864973694703;      % triple-point pressure (CoolProp)

    % Density-solver bracket cap (numerical guard, not a physical claim).
    % Compressed-liquid molar density to 58 MPa peaks under the cap: the cold
    % dense liquid at 154.56 K / 58 MPa is ~18640 mol/m^3 (measured against
    % CoolProp; rhoc ~ 5571 mol/m^3).
    % Supercritical seed (TASK-033): thermoprops.helmholtz.densityTPsat brackets
    % rho(T,P) for T>=Tc by two-sided geometric expansion around the ideal-gas
    % seed P/(R*T) instead of a wide [1e-9, rhoMax] bracket -- same root, fewer
    % fzero iterations.
    data.rhoMax_molm3 = 22000;

    % No melting line (CoolProp HEOS::R152a declares none in its fluid JSON) and
    % no near-critical exclusion band (all residual terms are evaluated, so the
    % EOS is complete; reducing state = critical point, so the native dome
    % reaches the true critical).

    cached = data;
end
