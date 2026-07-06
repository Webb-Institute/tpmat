function data = isobutaneData()
% thermoprops.fluids.isobutaneData  Coefficient data for the Bucker-Wagner-2006 Isobutane Helmholtz EOS.
%
%   data = thermoprops.fluids.isobutaneData()
%
%   Returns the data struct consumed by the thermoprops.helmholtz engine for
%   isobutane (R-600a), a pure fluid with a true saturation line.  The residual
%   uses only power/exponential and Gaussian term families (no GaoB, no
%   nonanalytic critical-region terms), so the engine evaluates the COMPLETE
%   EOS — there is no omitted-term exclusion band (contrast CO2).
%
%   Source basis
%   ------------
%     Bucker, D. and Wagner, W. (2006), "Reference Equations of State for the
%     Thermodynamic Properties of Fluid Phase n-Butane and Isobutane",
%     J. Phys. Chem. Ref. Data 35(2), 929-1019.  This is the EOS pinned by the
%     validation backend "HEOS::IsoButane".
%
%   Coefficient provenance (framework-fluid policy, owner-accepted 2026-06-16;
%   see docs/API_AND_UNITS.md §4h): the numeric coefficients below are
%   transcribed VERBATIM from the Bucker-Wagner-2006 isobutane EOS encoded in
%   CoolProp 7.2.0 (CP.get_fluid_param_string("IsoButane","JSON"), backend
%   "HEOS::IsoButane"), the pinned validation backend.  Sourcing the
%   coefficients and the ideal-gas datum from the pinned backend guarantees the
%   native model and the reference fixtures use identical constants, so
%   agreement is ~1e-5 with no datum offset.  The residual contains
%   power+exponential (23 terms) and Gaussian (2 terms) families only; both are
%   evaluated by the engine, so NO terms are omitted.
%
%   Reference state: IIR — a genuine ASSIGNED datum (like CO2/Propane, unlike
%   the Nitrogen/Ammonia reported datums).  The IIR reference assigns
%   h = 200 kJ/kg and s = 1 kJ/(kg*K) to the saturated liquid at 273.15 K.  In
%   the pinned alpha0 this datum is carried by an IdealGasHelmholtzEnthalpyEntropy
%   Offset term {a1 = -17.6081648486994, a2 = 10.3134499204439, reference="IIR"}
%   added to the IdealGasHelmholtzLead {a1 = 11.60865546, a2 = -5.29450411}.  As
%   for CO2, that offset is FOLDED into the lead constants (a1 += offset.a1,
%   a2 += offset.a2), so native output and fixtures agree with no boundary
%   offset.
%
%   Melting line: CoolProp 7.2.0 "HEOS::IsoButane" declares NO melting line in
%   its fluid JSON, so no melting/solid-region guard is applied (matching the
%   backend); the validity envelope still bounds the box.
%
%   See also thermoprops.fluids.Isobutane, thermoprops.fluids.frameworkFluid,
%            thermoprops.helmholtz.propsTRho, thermoprops.helmholtz.alphaRDerivs

    persistent cached
    if ~isempty(cached)
        data = cached;
        return
    end

    data.name = "Isobutane";

    % --- Constants ----------------------------------------------------------
    data.R_JmolK = 8.314472;         % gas constant used by the EOS (CoolProp)
    data.M_kgmol = 0.0581222;        % molar mass, kg/mol (CoolProp HEOS::IsoButane)

    % Reducing parameters.  The residual reduces on the EOS reducing state
    % (Tr = 407.81 K, rhor = 3879.756788... mol/m^3); the true critical point is
    % Tc = 407.817 K (used for the saturation-dome guard).  Both round to the
    % same point for engineering purposes (~17 ppm in T).
    data.T_reducing_K       = 407.81;                 % EOS reducing temperature, K
    data.rho_reducing_molm3 = 3879.756788283995;      % EOS reducing density, mol/m^3
    data.p_reducing_Pa      = 3629000.0;              % reducing pressure (= pc), Pa
    data.Tc_K  = 407.817;            % critical temperature (dome guard)
    data.pc_Pa = 3629000.0;          % critical pressure
    data.rhoc_molm3 = 3879.756788283995;   % critical density

    % --- Ideal-gas Helmholtz energy alpha^0 ---------------------------------
    %   alpha^0 = ln(delta) + a1 + a2*tau + a*ln(tau)
    %            + sum_k n_k * ln(1 - exp(-theta_k*tau))   (Planck-Einstein)
    % CoolProp IdealGasHelmholtzLead {a1,a2}; LogTau {a=3.05956619};
    % PlanckEinstein {n,theta=t}; plus an EnthalpyEntropyOffset
    % {a1=-17.6081648486994, a2=10.3134499204439, reference="IIR"} which we fold
    % into the lead constants (a1+=offset.a1, a2+=offset.a2) so the datum is the
    % CoolProp IIR datum with no separate boundary offset.
    ideal.polyN = [11.60865546 - 17.6081648486994, ...   % a1 (tau^0): IIR-folded
                   -5.29450411 + 10.3134499204439];       % a2 (tau^1): IIR-folded
    ideal.polyT = [0, 1];
    ideal.logTauN   = 3.05956619;                          % LogTau a
    ideal.peN       = [4.94641014, 4.09475197, 15.6632824, 9.73918122];
    ideal.peTheta   = [0.951277902, 2.387895885, 4.346904269, 10.36885864];
    ideal.pe23N     = 0;                                   % no "2/3" term
    ideal.pe23Theta = 0;
    data.ideal = ideal;

    % --- Residual Helmholtz energy alpha^r ----------------------------------
    % Power / exponential terms (ResidualHelmholtzPower):
    %   sum_k N_k*delta^{d_k}*tau^{t_k}*exp(-delta^{l_k})  (exp factor = 1 when l=0)
    residual.N = [2.0686820727966, -3.6400098615204, 0.51968754427244, ...
                  0.17745845870123, -0.12361807851599, 0.045145314010528, ...
                  0.03047647996598, 0.75508387706302, -0.85885381015629, ...
                  0.036324009830684, -0.01954879945055, -0.004445239290496, ...
                  0.004641076366646, -0.071444097992825, -0.080765060030713, ...
                  0.15560460945053, 0.0020318752160332, -0.10624883571689, ...
                  0.039807690546305, 0.016371431292386, 0.00053212200682628, ...
                  -0.0078681561156387, -0.0030981191888963];
    residual.d = [1, 1, 1, 2, 3, 4, 4, 1, 1, 2, 7, 8, 8, 1, 2, 3, 3, 4, 5, 5, 10, 2, 6];
    residual.t = [0.5, 1, 1.5, 0, 0.5, 0.5, 0.75, 2, 2.5, 2.5, 1.5, 1, 1.5, ...
                  4, 7, 3, 7, 3, 1, 6, 0, 6, 13];
    residual.l = [0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 2, 2, 2, 2, 2, 2, 2, 2, 3, 3];

    % Gaussian (bell-shaped) terms (ResidualHelmholtzGaussian):
    %   N*delta^d*tau^t*exp(-eta*(delta-eps)^2 - beta*(tau-gamma)^2)
    gauss.N     = [-0.042276036810382, -0.0053001044558079];
    gauss.d     = [1, 2];
    gauss.t     = [2, 0];
    gauss.eta   = [10, 10];
    gauss.eps   = [0.85, 1];
    gauss.beta  = [150, 200];
    gauss.gamma = [1.16, 1.13];
    residual.gauss = gauss;

    data.residual = residual;

    % --- Saturation ancillary equations (seeds for the EOS Maxwell solve) ---
    % CoolProp "HEOS::IsoButane" ancillaries.  theta = 1 - T/Tc.  These are NOT
    % property output; they only seed and bracket thermoprops.helmholtz.
    % saturationT / densityTPsat.  CoolProp types: pS = pV (using_tau_r);
    % rhoL = rhoLnoexp; rhoV = rhoV (using_tau_r).  Ancillary reducing values
    % (Tc=407.817 K, pc=3.629 MPa, rhoc=3879.756... mol/m^3) match CoolProp.
    sat.Tc_K       = 407.817;
    sat.pc_Pa      = 3629000.0;
    sat.rhoc_molm3 = 3879.756788283995;
    sat.pS_n  = [-48.02915589537987, 43.34653680580028, -1.4421317283854331, ...
                 -3.1322275225078413, 5.203481182010376, -6.173022897817098];
    sat.pS_t  = [1.082, 1.108, 1.463, 4.045, 13.157, 14.042];
    sat.rhoL_n = [2.0418147224188545, 0.4363922893974425, 1.915261424521202, ...
                  -2.1807762762122045, 1.068664850362356, -6.816247938174933];
    sat.rhoL_t = [0.356, 0.824, 3.142, 3.696, 6.863, 18.441];
    sat.rhoV_n = [-2.8656855559386294, 0.7330458189287201, -4.254613288675131, ...
                  2.9956235180226516, -5.671641417558254, 0.14361022568133902];
    sat.rhoV_t = [0.37, 0.502, 1.021, 2.003, 3.403, 10.717];
    data.satAncillary = sat;

    % --- Implemented validity envelope (Bucker-Wagner 2006 / CoolProp range) -
    data.Tmin_K  = 113.73;       % triple-point temperature
    data.Tmax_K  = 575.0;        % CoolProp T_max
    data.Pmax_Pa = 35e6;         % CoolProp p_max
    data.pTriple_Pa = 0.022890839011893836;   % triple-point pressure (CoolProp)

    % Density-solver bracket cap (numerical guard, not a physical claim).
    % Compressed-liquid molar density to 35 MPa peaks well under the cap
    % (rhoc ~3880 mol/m^3; the dense liquid stays below ~16000 mol/m^3).
    % Supercritical seed (TASK-033): thermoprops.helmholtz.densityTPsat brackets
    % rho(T,P) for T>=Tc by two-sided geometric expansion around the ideal-gas
    % seed P/(R*T) instead of a wide [1e-9, rhoMax] bracket -- same root, fewer
    % fzero iterations.  Dense profiling point 450 K / 20 MPa: iterations 8 -> 7.
    data.rhoMax_molm3 = 25000;

    % No melting line (CoolProp HEOS::IsoButane declares none in its fluid JSON)
    % and no near-critical exclusion band (all residual terms are evaluated, so
    % the EOS is complete).

    cached = data;
end
