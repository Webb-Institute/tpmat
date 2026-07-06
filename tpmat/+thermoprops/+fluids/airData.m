function data = airData()
% thermoprops.fluids.airData  Coefficient data for the Lemmon-2000 air Helmholtz EOS.
%
%   data = thermoprops.fluids.airData()
%
%   Returns the data struct consumed by the thermoprops.helmholtz engine for
%   dry air treated as a pseudo-pure fluid.
%
%   Source basis — every number below is transcribed from the journal
%   publication itself (not from CoolProp source):
%     Lemmon, E.W., Jacobsen, R.T., Penoncello, S.G., and Friend, D.G. (2000),
%     "Thermodynamic Properties of Air and Mixtures of Nitrogen, Argon, and
%     Oxygen from 60 to 2000 K at Pressures to 2000 MPa",
%     J. Phys. Chem. Ref. Data 29(3), 331-385.
%       Reducing parameters (maxcondentherm)  : Table 9
%       Ancillary bubble/dew curves           : Eqs. (1)-(3), Table 10
%       Freezing (solid) boundary             : Eq. (8)
%       Ideal-gas Helmholtz energy alpha^0    : Eq. (24), Table 12 (air column)
%       Residual Helmholtz energy alpha^r     : Eq. (26), Table 13
%       Fixed points, M, reference values     : "Fixed Points for Air" table
%   The paper's own gas constant R = 8.314510 J/(mol*K) (List of Symbols) and
%   molar mass M = 28.9586 g/mol are used exactly as published — even though
%   they differ from current CODATA — so that results reproduce the
%   publication and the pinned CoolProp "HEOS::Air" backend.
%
%   Reference state (per-fluid convention, docs/API_AND_UNITS.md sec. 6a):
%   CoolProp "HEOS::Air" uses the NBP (normal-boiling-point) datum — h=0,
%   s=0 at the saturated liquid at 101.325 kPa (Tnbp=78.903 K).  This differs
%   from the publication's tabulated ideal-gas reference values (h0=8649.34
%   J/mol, s0=194.0 J/(mol*K) at 298.15 K, 101.325 kPa).  To make native
%   output agree with CoolProp fixtures with no offset, a datum shift is
%   applied in propsTRho — see the datumShift block below for the derived
%   constants and the recovery formula.
%
%   See also thermoprops.fluids.Air, thermoprops.helmholtz.propsTRho

    persistent cached
    if ~isempty(cached)
        data = cached;
        return
    end

    data.name = "Air";

    % --- Constants (List of Symbols; Fixed Points for Air) -----------------
    data.R_JmolK = 8.314510;          % universal gas constant used by the paper
    % Molar mass: owner directive 2026-06-11 (TASK-009 review) — use the
    % CoolProp 7.2.0 "HEOS::Air" value so mass-basis output aligns with the
    % validation backend (removes the uniform 2.4e-4 fixture deviation).
    % The publication's own value, 28.9586 g/mol, is recorded below for
    % traceability; the EOS itself is molar, so M only scales the mass-basis
    % boundary conversion.
    data.M_kgmol             = 28.96546e-3;   % CoolProp 7.2.0 HEOS::Air
    data.M_publication_kgmol = 28.9586e-3;    % Lemmon 2000 "Fixed Points for Air"

    % Reducing parameters = maxcondentherm point (Table 9, values used for
    % the reducing parameters in the equation of state).
    data.T_reducing_K       = 132.6312;     % Tj, K
    data.p_reducing_Pa      = 3.78502e6;    % pj, Pa   (3.78502 MPa)
    data.rho_reducing_molm3 = 10447.7;      % rhoj, mol/m^3 (10.4477 mol/dm^3)

    data.Tc_K = 132.5306;             % critical temperature (Table 9; info only)

    % --- Ideal-gas Helmholtz energy, Eq. (24), coefficients Table 12 -------
    %   alpha0 = ln(delta) + sum_{i=1..5} N_i*tau^(i-4) + N6*tau^1.5
    %            + N7*ln(tau) + N8*ln(1-exp(-N11*tau)) + N9*ln(1-exp(-N12*tau))
    %            + N10*ln(2/3 + exp(N13*tau))
    ideal.polyN = [ 0.605719400e-7, ...    % N1   tau^-3
                   -0.210274769e-4, ...    % N2   tau^-2
                   -0.158860716e-3, ...    % N3   tau^-1
                   -13.841928076, ...      % N4   tau^0   (datum)
                    17.275266575, ...      % N5   tau^1   (datum)
                   -0.195363420e-3];       % N6   tau^1.5
    ideal.polyT = [-3, -2, -1, 0, 1, 1.5];
    ideal.logTauN   = 2.490888032;                  % N7
    ideal.peN       = [0.791309509, 0.212236768];   % N8, N9
    ideal.peTheta   = [25.36365, 16.90741];         % N11, N12
    ideal.pe23N     = -0.197938904;                 % N10
    ideal.pe23Theta = 87.31279;                     % N13
    data.ideal = ideal;

    % --- Residual Helmholtz energy, Eq. (26), coefficients Table 13 --------
    %   alpha^r = sum_{k=1..10} N_k*delta^i_k*tau^j_k
    %           + sum_{k=11..19} N_k*delta^i_k*tau^j_k*exp(-delta^l_k)
    %   (columns k, N_k, i_k, j_k, l_k transcribed verbatim)
    residual.N = [ 0.118160747229, ...        %  1
                   0.713116392079, ...        %  2
                  -0.161824192067e1, ...      %  3
                   0.714140178971e-1, ...     %  4
                  -0.865421396646e-1, ...     %  5
                   0.134211176704, ...        %  6
                   0.112626704218e-1, ...     %  7
                  -0.420533228842e-1, ...     %  8
                   0.349008431982e-1, ...     %  9
                   0.164957183186e-3, ...     % 10
                  -0.101365037912, ...        % 11
                  -0.173813690970, ...        % 12
                  -0.472103183731e-1, ...     % 13
                  -0.122523554253e-1, ...     % 14
                  -0.146629609713, ...        % 15
                  -0.316055879821e-1, ...     % 16
                   0.233594806142e-3, ...     % 17
                   0.148287891978e-1, ...     % 18
                  -0.938782884667e-2];        % 19
    residual.d = [1, 1, 1, 2, 3, 3, 4, 4, 4, 6, 1, 3, 5, 6, 1, 3, 11, 1, 3];
    residual.t = [0, 0.33, 1.01, 0, 0, 0.15, 0, 0.2, 0.35, 1.35, ...
                  1.6, 0.8, 0.95, 1.25, 3.6, 6, 3.25, 3.5, 15];
    residual.l = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 3, 3];
    data.residual = residual;

    % --- Ancillary bubble/dew curves, Eqs. (1)-(3), Table 10 ---------------
    % Eq. (1) pressure coefficients are indexed i = 1..8 with theta^(i/2);
    % unlisted positions are zero (paper: "Values of N_i are zero for the
    % coefficients not listed in the table").
    anc.bubbleP_N = [0.2260724, -7.080499, 5.700283, -12.44017, ...
                     17.81926, -10.81364, 0, 0];
    anc.dewP_N    = [-0.1567266, -5.539635, 0, 0, 0.7567212, 0, 0, -3.514322];
    % Eq. (2) bubble density (exponents 0.65, 0.85, 0.95, 1.1 + ln(T/Tj) term)
    anc.bubbleD_N = [44.3413, -240.073, 285.139, -88.3366, -0.892181];
    % Eq. (3) dew density (exponents 0.41, 1.0, 2.8, 6.5)
    anc.dewD_N    = [-2.0466, -4.7520, -13.259, -47.652];
    data.ancillary = anc;

    % --- Reference-state datum shift (TASK-009 owner decision 3) ------------
    % CoolProp "HEOS::Air" default datum is the normal-boiling-point (NBP)
    % convention: h = 0 and s = 0 for the SATURATED LIQUID at p = 101.325 kPa
    % (Tnbp = 78.903 K, Lemmon 2000 "Fixed Points for Air") — NOT the paper's
    % tabulated h0/s0 fixed-point values.  Decision 3 requires native output
    % and fixtures to agree with no offset, so the published ideal-gas datum
    % is shifted to the NBP convention here.  The constants below are the
    % negated native molar h and s of the NBP saturated-liquid state,
    % computed from THIS transcription (liquid density root at T = 78.903 K,
    % P = 101325 Pa: rho = 30.21547 mol/dm^3, vs 30.216 published):
    %     h_nbp,liq = -3651.38495225 J/mol      s_nbp,liq = 86.26561116 J/(mol*K)
    % Paper-datum values (Table A2/A1 of the publication) are recovered as
    % h_paper = h_native - deltaH_Jmol, s_paper = s_native - deltaS_JmolK.
    datumShift.deltaH_Jmol  =  3651.38495225;
    datumShift.deltaS_JmolK = -86.26561116;
    data.datumShift = datumShift;

    % --- Freezing (solid-region) boundary, Eq. (8) --------------------------
    %   p/ps - 1 = 35493.5*[(T/Ts)^1.78963 - 1]
    % with the solidification point Ts = 59.75 K, ps = 0.005265 MPa (Fixed
    % Points for Air).  States with P above this line are solid.
    freeze.Ts_K     = 59.75;
    freeze.ps_Pa    = 0.005265e6;
    freeze.coeff    = 35493.5;
    freeze.exponent = 1.78963;
    data.freeze = freeze;

    % --- Implemented validity envelope (owner decision 2026-06-11: full
    % publication range) ------------------------------------------------------
    data.Tmin_K  = 60.0;        % publication range lower bound
    data.Tmax_K  = 2000.0;      % publication range upper bound
    data.Pmax_Pa = 2000e6;      % publication range pressure ceiling

    % Density-solver bracket cap (numerical guard, not a physical claim).
    % The paper's Hugoniot discussion (Fig. 7) reaches ~75 mol/dm^3 at 30 GPa;
    % within the 2000 MPa envelope densities stay well below this cap.
    % Supercritical seed (TASK-033): thermoprops.helmholtz.densityTP brackets
    % rho(T,P) above the maxcondentherm by two-sided geometric expansion around
    % the ideal-gas seed P/(R*T) instead of a wide [1e-9, rhoMax] bracket --
    % same root, fewer fzero iterations.  Dense profiling point 200 K / 50 MPa:
    % iterations 10 -> 6.
    data.rhoMax_molm3 = 75000;

    cached = data;
end
