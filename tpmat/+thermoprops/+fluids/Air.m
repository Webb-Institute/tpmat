function value = Air(outputKey, inputKey1, inputValue1, inputKey2, inputValue2)
% thermoprops.fluids.Air  Native dry-air property model (Lemmon 2000, SI in/out).
%
%   value = thermoprops.fluids.Air(outputKey, inputKey1, inputValue1, ...
%                                  inputKey2, inputValue2)
%
%   Self-contained SI-in / SI-out pseudo-pure-fluid model for standard dry
%   air, evaluated through the data-driven thermoprops.helmholtz engine.  All
%   numeric inputs and the returned value are SI (T in K, P in Pa, D in
%   kg/m^3, H/U in J/kg, S/C in J/(kg*K)).  No unit-system logic lives here;
%   the public boundary (PropsSI) performs all USCS<->SI conversion.
%
%   Supported input pairs (either key order; single-phase states only)
%     (T, P)                  forward evaluation
%     (P, X), (T, X)          anchored 1-D inversion, X in {D,H,S,U}
%     (X1, X2)                two-unknown inversion, both in {D,H,S,U}
%   Inversion pairs are solved by the fluid-agnostic layer
%   thermoprops.inversion.solvePair over this model's verified
%   forward (T,P) evaluator; the bubble/dew ancillaries split the search into
%   liquid/vapor branches.  (H,U) is accepted but near-collinear (degenerate);
%   prefer a pair that includes D or S.
%
%   Supported output keys (canonical, after alias resolution)
%     D, H, S, U, C   (T and P are returned as trivial pass-through)
%
%   Pseudo-pure scope: air is a mixture treated as a pseudo-pure fluid with
%   distinct bubble and dew curves (temperature glide); a single saturation
%   line and a vapor quality are NOT defined.  States between the bubble and
%   dew ancillary curves raise ThermoPropsMAT:OutOfRange (including inversion
%   constraints that resolve there); any query involving Q raises
%   ThermoPropsMAT:UnsupportedInputPair.
%
%   Source basis
%   ------------
%   Lemmon, Jacobsen, Penoncello & Friend (2000), "Thermodynamic Properties
%   of Air and Mixtures of Nitrogen, Argon, and Oxygen from 60 to 2000 K at
%   Pressures to 2000 MPa", J. Phys. Chem. Ref. Data 29(3), 331-385.
%   See thermoprops.fluids.airData for the per-table transcription record.
%   Reference state: NBP convention — h = 0 and s = 0 for the saturated
%   liquid at the normal boiling point (101.325 kPa, 78.903 K).  This is the
%   CoolProp "HEOS::Air" default datum; the published ideal-gas datum is
%   shifted by the recorded constants in airData (datumShift) so native
%   output and fixtures agree with no offset.
%
%   Validity (full publication range, owner-approved 2026-06-11)
%     60 K <= T <= 2000 K and 0 < P <= 2000 MPa, single phase, fluid side of
%     the freezing line (Eq. (8)).  Outside -> ThermoPropsMAT:OutOfRange.
%
%   Errors thrown
%     ThermoPropsMAT:UnsupportedInputPair  – unsupported pair, or any Q query
%     ThermoPropsMAT:OutOfRange            – outside envelope, solid region,
%                                            inside the two-phase wedge, or no
%                                            single-phase state matches the
%                                            inversion inputs
%
%   See also PropsSI, thermoprops.inversion.solvePair,
%            thermoprops.helmholtz.densityTP, thermoprops.fluids.airData

    out = canonicalKey(outputKey);
    k1  = canonicalKey(inputKey1);
    k2  = canonicalKey(inputKey2);

    if out == "Q" || k1 == "Q" || k2 == "Q"
        error("ThermoPropsMAT:UnsupportedInputPair", ...
            "Air does not support vapor quality (Q) as an input or output.\n" + ...
            "  Air is a pseudo-pure fluid with distinct bubble and dew curves;\n" + ...
            "  a vapor quality is not defined.  Supported: single-phase (T,P),\n" + ...
            "  anchored (T or P plus one of D,H,S,U), and two-unknown pairs\n" + ...
            "  from {D,H,S,U}, for outputs D, H, S, U, C.");
    end

    data   = thermoprops.fluids.airData();
    keys   = sort([k1, k2]);
    consts = ["D", "H", "S", "U"];

    if isequal(keys, sort(["T", "P"]))
        if k1 == "T"
            T = inputValue1;  P = inputValue2;
        else
            T = inputValue2;  P = inputValue1;
        end
        props = forwardTP(data, T, P);
        if ~isfield(props, char(out))
            error("ThermoPropsMAT:InvalidPropertyKey", ...
                "Air: output key ""%s"" is not available from a (T,P) query.\n" + ...
                "  Supported outputs: D, H, S, U, C (plus T and P pass-through).", out);
        end
        value = props.(char(out));

    elseif (any(keys == "T") || any(keys == "P")) && any(ismember(keys, consts)) ...
            || (all(ismember(keys, consts)) && keys(1) ~= keys(2))
        % Anchored 1-D and two-unknown pairs: fluid-agnostic layer.
        spec  = inversionSpec(data);
        value = thermoprops.inversion.solvePair(spec, out, ...
                    k1, inputValue1, k2, inputValue2);

    else
        error("ThermoPropsMAT:UnsupportedInputPair", ...
            "Air does not support the input pair (%s, %s).\n" + ...
            "  Supported: (T,P); one anchor (T or P) plus a constraint in\n" + ...
            "  {D,H,S,U}; and two distinct constraints drawn from {D,H,S,U}.\n" + ...
            "  Provide one of the supported pairs.", k1, k2);
    end
end

% =========================================================================
% Forward single-phase evaluation at (T,P), with envelope/solid guards.
% This is the single source of truth the inversion layer inverts.
% =========================================================================
function props = forwardTP(data, T, P)
    % --- Validity envelope (full publication range) -------------------------
    if T < data.Tmin_K || T > data.Tmax_K
        error("ThermoPropsMAT:OutOfRange", ...
            "Air: T = %.6g K is outside the implemented range %.6g K <= T <= %.6g K\n" + ...
            "  (Lemmon 2000 publication range).  Provide a temperature inside the range.", ...
            T, data.Tmin_K, data.Tmax_K);
    end
    if P <= 0 || P > data.Pmax_Pa
        error("ThermoPropsMAT:OutOfRange", ...
            "Air: P = %.6g Pa is outside the implemented range 0 < P <= %.6g Pa\n" + ...
            "  (Lemmon 2000 publication range).  Provide a pressure inside the range.", ...
            P, data.Pmax_Pa);
    end

    % --- Freezing-line guard, Eq. (8): solid region is out of scope ---------
    fz = data.freeze;
    pFreeze = fz.ps_Pa * (1 + fz.coeff * ((T / fz.Ts_K)^fz.exponent - 1));
    if P > pFreeze
        error("ThermoPropsMAT:OutOfRange", ...
            "Air: T = %.6g K, P = %.6g Pa lies above the freezing liquid line\n" + ...
            "  (p_freeze = %.6g Pa at this temperature; Lemmon 2000 Eq. (8)).\n" + ...
            "  Solid-region states are not supported.", T, P, pFreeze);
    end

    % --- Single-phase solve (raises OutOfRange inside the two-phase wedge) --
    rhoMol = thermoprops.helmholtz.densityTP(data, T, P);
    props  = thermoprops.helmholtz.propsTRho(data, T, rhoMol);
    props.P = P;   % report the requested pressure (solver residual is ~1e-12)
end

% =========================================================================
% Inversion-layer spec (see thermoprops.inversion.solvePair)
% =========================================================================
function spec = inversionSpec(data)
    spec.name      = "Air";
    spec.forwardTP = @(T, P) forwardTP(data, T, P);
    spec.TBounds   = [data.Tmin_K, data.Tmax_K];
    % Pressure searches are logarithmic; the envelope's exclusive P > 0 lower
    % bound is represented by a small positive floor (states resolving below
    % 0.01 Pa are outside any engineering use of the model).
    spec.PBounds    = [1e-2, data.Pmax_Pa];
    spec.phaseSplit = @(fixedKey, fixedVal) phaseSplit(data, fixedKey, fixedVal);
    spec.isochore   = @(D) isochore(data, D);
    spec.DGrid      = @() densityGrid(data, spec.PBounds(1));
end

function iso = isochore(data, D)
% States at fixed density D for thermoprops.inversion.solvePair.  D is single
% phase from the temperature where its pressure crosses the bubble curve
% (dense side) or the dew curve (light side) upward.
    rho = D / data.M_kgmol;
    iso = [];
    if rho > data.rhoMax_molm3, return, end
    Tmc = data.T_reducing_K;
    iso.evalT = @(T) thermoprops.helmholtz.propsTRho(data, T, rho);
    iso.TLo   = data.Tmin_K;
    iso.PLo   = 0;
    % margin >= 0 where (T, D) is single phase.  It is only meaningful near the
    % curve, because the isotherm loops inside the two-phase region, so locate
    % the curve from its density first.
    anc0 = thermoprops.helmholtz.ancillaries(data, data.Tmin_K);
    if rho >= data.rho_reducing_molm3
        if rho >= anc0.rhoBubble_molm3, return, end
        rhoOf  = @(T) thermoprops.helmholtz.ancillaries(data, T).rhoBubble_molm3;
        margin = @(T) iso.evalT(T).P - bubbleP(data, T);
    else
        if rho <= anc0.rhoDew_molm3, return, end
        rhoOf  = @(T) thermoprops.helmholtz.ancillaries(data, T).rhoDew_molm3;
        margin = @(T) dewP(data, T) - iso.evalT(T).P;
    end
    if (rhoOf(Tmc) - rho) * (rhoOf(data.Tmin_K) - rho) >= 0
        iso.TLo = Tmc;                        % at the top of the two-phase region
        return
    end
    T0 = fzero(@(T) log(rhoOf(T) / rho), [data.Tmin_K, Tmc]);
    iso.TLo = T0;
    for w = [0.05, 0.2, 1]
        lo = max(T0 - w, data.Tmin_K);  hi = min(T0 + w, Tmc);
        if margin(lo) >= 0
            iso.TLo = lo;
        elseif margin(hi) >= 0
            iso.TLo = fzero(margin, [lo, hi]);
            return
        end
    end
end

function grid = densityGrid(data, Pmin)
% Densities to scan: the whole range, plus the bubble and dew densities, so that
% narrow single-phase ranges beside the two-phase region are not stepped over.
    rhoLo = Pmin / (data.R_JmolK * data.Tmax_K);
    rhoHi = data.rhoMax_molm3;
    grid  = [logspace(log10(rhoLo), log10(rhoHi), 40), ...
             linspace(0.05 * rhoHi, rhoHi, 30)];
    for T = linspace(data.Tmin_K, data.T_reducing_K, 30)
        anc  = thermoprops.helmholtz.ancillaries(data, T);
        grid = [grid, anc.rhoBubble_molm3, anc.rhoDew_molm3]; %#ok<AGROW>
    end
    grid = unique(grid) * data.M_kgmol;
end

function s = phaseSplit(data, fixedKey, fixedVal)
% Two-phase (bubble/dew wedge) exclusion interval in the solved variable,
% from the publication's ancillary curves (Eqs. (1)-(3); classification only,
% never property output).  fixedKey=="T": interval in P (dew..bubble).
% fixedKey=="P": interval in T (bubble-curve crossing .. dew-curve crossing),
% found by inverting the monotonic ancillary pressure curves.
    s = struct("has", false, "lo", NaN, "hi", NaN);
    Tmc = data.T_reducing_K;             % maxcondentherm temperature

    if fixedKey == "T"
        T = fixedVal;
        if T >= data.Tmin_K && T < Tmc
            anc  = thermoprops.helmholtz.ancillaries(data, T);
            s.lo = min(anc.pDew_Pa, anc.pBubble_Pa);
            s.hi = max(anc.pDew_Pa, anc.pBubble_Pa);
            s.has = true;
        end
        return
    end

    % fixedKey == "P": wedge exists only for pressures below the ancillary
    % curves' common value at the maxcondentherm (theta = 0 in Eq. (1)).
    P = fixedVal;
    ancMin = thermoprops.helmholtz.ancillaries(data, data.Tmin_K);
    pTop   = data.p_reducing_Pa;          % pBubble(Tmc) = pDew(Tmc) = pj
    if P >= pTop || P <= ancMin.pDew_Pa
        return                            % wedge above/below the solve box
    end

    % Dew-curve crossing always exists in (Tmin, Tmc) here; both ancillary
    % pressures are monotonically increasing in T.
    fDew = @(T) dewP(data, T) - P;
    Tdew = fzero(fDew, [data.Tmin_K, Tmc]);

    if P >= ancMin.pBubble_Pa
        fBub = @(T) bubbleP(data, T) - P;
        Tbub = fzero(fBub, [data.Tmin_K, Tmc]);
    else
        Tbub = data.Tmin_K;               % liquid branch starts below the box
    end

    s.lo  = Tbub;
    s.hi  = Tdew;
    s.has = true;
end

function p = dewP(data, T)
    anc = thermoprops.helmholtz.ancillaries(data, T);
    p   = anc.pDew_Pa;
end

function p = bubbleP(data, T)
    anc = thermoprops.helmholtz.ancillaries(data, T);
    p   = anc.pBubble_Pa;
end

% =========================================================================
function key = canonicalKey(userKey)
    defs = thermoprops.unitDefinitions();
    u = upper(userKey);
    if ~isfield(defs.canonical, u)
        % validateQuery already guards this for PropsSI callers; included so
        % the model is safe when called directly.
        error("ThermoPropsMAT:InvalidPropertyKey", ...
            "Unrecognized property key ""%s"".", userKey);
    end
    key = defs.canonical.(u);
end
