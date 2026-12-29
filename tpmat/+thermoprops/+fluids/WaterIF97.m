function value = WaterIF97(outputKey, inputKey1, inputValue1, inputKey2, inputValue2)
% thermoprops.fluids.WaterIF97  Native IAPWS-IF97 Water property model (SI in/out).
%
%   value = thermoprops.fluids.WaterIF97(outputKey, inputKey1, inputValue1, ...
%                                        inputKey2, inputValue2)
%
%   Self-contained SI-in / SI-out implementation of the IAPWS Industrial
%   Formulation 1997 (IF97) for ordinary water and steam.  All numeric inputs
%   and the returned value are in SI units (T in K, P in Pa, D in kg/m^3,
%   H/U in J/kg, S/C in J/(kg*K), Q dimensionless).  No unit-system logic lives
%   here; the public boundary (PropsSI) performs all USCS<->SI conversion.
%
%   Supported input pairs
%     (T, P)        single-phase: liquid (R1), vapor (R2), supercritical (R3)
%     (P, Q),(T, Q) saturation / two-phase over the FULL saturation line:
%                   triple point to critical point (R1/R2 endpoints below
%                   623.15 K, Region 3 phase equilibrium above).
%     1-D inversions: one anchor (T or P) plus one constraint in {D,H,S,U}:
%       (P, H) (P, S) (P, U) (P, D)  solve T at fixed P  (dome-first)
%       (T, D) (T, H) (T, S) (T, U)  solve P at fixed T  (single-phase-first)
%     2-unknown inversions (both in {D,H,S,U}): (H,S) (D,H) (D,S) (D,U) (U,S)
%       via a nested 1-D solve.  (H,U) is accepted but degenerate (not unique).
%     Inversions auto-detect two-phase states and hand off to the saturated-
%     mixture path (Q output supported there; cp undefined on the dome).
%     Single-phase Q output is NaN.  Out-of-domain inputs raise OutOfRange.
%   Either key order is accepted.
%
%   Supported output keys (canonical, after alias resolution)
%     T, P, D, H, S, U, C
%
%   Source basis (every equation traces to the release document)
%   ------------------------------------------------------------
%   IAPWS R7-97(2012), "Revised Release on the IAPWS Industrial Formulation
%   1997 for the Thermodynamic Properties of Water and Steam".
%     Region 1  : Eq.(7),  coefficients Table 2,  properties Table 3, derivs Table 4
%     Region 2  : Eqs.(15)-(17), coefficients Tables 10/11, props Table 12, derivs 13/14
%     Region 3  : Eq.(28), coefficients Table 30, properties Table 31, derivs Table 32
%     Region 4  : Eqs.(29)-(31), coefficients Table 34 (psat and Tsat)
%     B23       : Eqs.(5)-(6),   coefficients Table 1 (region 2/3 boundary)
%   Reference constants Eqs.(1)-(4): R=461.526 J/(kg*K), Tc=647.096 K,
%   pc=22.064 MPa, rhoc=322 kg/m^3.  Reference state (Eq.(8)): u'=s'=0 for the
%   saturated liquid at the triple point (matches CoolProp "IF97::Water").
%
%   Validity (IF97 basic-equation ranges)
%     Single phase: 273.15 K <= T <= 1073.15 K, 0 < P <= 100 MPa.
%     Saturation/two-phase: full saturation line, triple point to critical
%     point — 273.16 K <= Tsat <= 647.096 K, 611.657 Pa <= Psat <= 22.064 MPa.
%     Below 623.15 K the saturated endpoints come from Regions 1 and 2; above
%     623.15 K they are the two density roots of the Region 3 EOS at psat(T)
%     (van der Waals loop).  The immediate near-critical region where those two
%     roots cannot be separated raises ThermoPropsMAT:OutOfRange.
%
%   Errors thrown
%     ThermoPropsMAT:UnsupportedInputPair  – input pair other than (T,P)/(P,Q)
%     ThermoPropsMAT:OutOfRange            – state outside implemented validity
%     ThermoPropsMAT:NoImplementedModel    – output not supported on this path
%
%   See also PropsSI, thermoprops.dispatch, thermoprops.fluidRegistry

    out = canonicalKey(outputKey);
    k1  = canonicalKey(inputKey1);
    k2  = canonicalKey(inputKey2);

    keys = sort([k1, k2]);

    if isequal(keys, sort(["T","P"]))
        [T, P] = pickTP(k1, inputValue1, k2, inputValue2);
        props  = singlePhaseTP(T, P);
        value  = extractOutput(out, props, "single-phase (T,P)");

    elseif isequal(keys, sort(["P","Q"]))
        [P, Q] = pickPQ(k1, inputValue1, k2, inputValue2);
        props  = saturationPQ(P, Q, out);
        value  = extractOutput(out, props, "saturation/two-phase (P,Q)");

    elseif isequal(keys, sort(["T","Q"]))
        [T, Q] = pickTQ(k1, inputValue1, k2, inputValue2);
        props  = saturationTQ(T, Q, out);
        value  = extractOutput(out, props, "saturation/two-phase (T,Q)");

    elseif any(keys == "P") && constraintMember(keys, "P")
        % Pressure-anchored 1-D inversion: (P,H) (P,S) (P,U) (P,D)  [TASK-006].
        % Also subsumes (H,P)->Q from TASK-005 (two-phase quality).
        [P, consKey, consVal] = pickAnchor(k1, inputValue1, k2, inputValue2, "P");
        value = invertPair1D(out, "P", P, consKey, consVal);

    elseif any(keys == "T") && constraintMember(keys, "T")
        % Temperature-anchored 1-D inversion: (T,D) (T,H) (T,S) (T,U)  [TASK-006].
        [T, consKey, consVal] = pickAnchor(k1, inputValue1, k2, inputValue2, "T");
        value = invertPair1D(out, "T", T, consKey, consVal);

    elseif bothConstraints(keys)
        % Two-unknown inversion (Phase 2): both inputs in {D,H,S,U} —
        % (H,S) (D,H) (D,S) (D,U) (H,U) (S,U).  [TASK-006 modification]
        value = invertPair2D(out, k1, inputValue1, k2, inputValue2);

    else
        error("ThermoPropsMAT:UnsupportedInputPair", ...
            "Water/IF97 does not support the input pair (%s, %s).\n" + ...
            "  Supported: (T,P); (P,Q); one anchor (T or P) plus a constraint in\n" + ...
            "  {D,H,S,U}; and two-unknown pairs drawn from {D,H,S,U} (e.g. H,S\n" + ...
            "  or D,H).  Pairs that include Q with a non-pressure key are not\n" + ...
            "  implemented.\n  Provide one of the supported pairs.", k1, k2);
    end
end

% =========================================================================
% Key handling
% =========================================================================
function key = canonicalKey(userKey)
    defs = thermoprops.unitDefinitions();
    u = upper(userKey);
    if ~isfield(defs.canonical, u)
        % validateQuery already guards this for PropsSI callers; included so the
        % model is safe when called directly.
        error("ThermoPropsMAT:InvalidPropertyKey", ...
            "Unrecognized property key ""%s"".", userKey);
    end
    key = defs.canonical.(u);
end

function [T, P] = pickTP(k1, v1, k2, v2)
    if k1 == "T", T = v1; P = v2; else, T = v2; P = v1; end
end

function [P, Q] = pickPQ(k1, v1, k2, v2)
    if k1 == "P", P = v1; Q = v2; else, P = v2; Q = v1; end
end

function [T, Q] = pickTQ(k1, v1, k2, v2)
    if k1 == "T", T = v1; Q = v2; else, T = v2; Q = v1; end
end

function [anchorVal, otherKey, otherVal] = pickAnchor(k1, v1, k2, v2, anchorKey)
    if k1 == anchorKey
        anchorVal = v1; otherKey = k2; otherVal = v2;
    else
        anchorVal = v2; otherKey = k1; otherVal = v1;
    end
end

function tf = constraintMember(keys, anchorKey)
    % True when the non-anchor key is a 1-D-invertible constraint {D,H,S,U}.
    cons  = ["D", "H", "S", "U"];
    other = keys(keys ~= anchorKey);
    tf = ~isempty(other) && any(other(1) == cons);
end

function tf = bothConstraints(keys)
    % True when both keys are constraints in {D,H,S,U} (Phase-2 two-unknown).
    cons = ["D", "H", "S", "U"];
    tf = all(ismember(keys, cons));
end

function value = extractOutput(out, props, context)
    if ~isfield(props, out)
        error("ThermoPropsMAT:NoImplementedModel", ...
            "Output ""%s"" is not available on the %s path for Water/IF97.\n" + ...
            "  Available outputs here: %s.", ...
            out, context, strjoin(fieldnames(props), ", "));
    end
    value = props.(out);
end

% =========================================================================
% Single-phase dispatch by (T, P): pick region then evaluate
% =========================================================================
function props = singlePhaseTP(T, P)
    Tmin = 273.15; Tmax = 1073.15; Pmax = 100e6;
    if ~(T >= Tmin && T <= Tmax)
        error("ThermoPropsMAT:OutOfRange", ...
            "Temperature %.6g K is outside the implemented IF97 range " + ...
            "[%.2f, %.2f] K.\n  Provide T within range.", T, Tmin, Tmax);
    end
    if ~(P > 0 && P <= Pmax)
        error("ThermoPropsMAT:OutOfRange", ...
            "Pressure %.6g Pa is outside the implemented IF97 range " + ...
            "(0, %.6g] Pa.\n  Provide P within range.", P, Pmax);
    end

    T_R1MAX = 623.15;   % upper T of regions 1/2 saturation split
    T_B23MAX = 863.15;  % upper T of the B23 boundary curve

    if T <= T_R1MAX
        ps = pSat(T);
        if P >= ps
            props = region1(P, T);   % compressed liquid
        else
            props = region2(P, T);   % superheated vapor
        end
    elseif T <= T_B23MAX
        p23 = pB23(T);
        if P > p23
            props = region3TP(P, T); % supercritical / dense
        else
            props = region2(P, T);   % vapor
        end
    else
        props = region2(P, T);       % 863.15 < T <= 1073.15 K
    end
end

% =========================================================================
% Saturation / two-phase by (P, Q) or (T, Q)
% =========================================================================
function props = saturationPQ(P, Q, out)
    checkQuality(Q);
    pc = 22.064e6;
    if ~(P > 0 && P < pc)
        error("ThermoPropsMAT:OutOfRange", ...
            "Saturation pressure %.6g Pa is outside (0, pc) with " + ...
            "pc=%.6g Pa.\n  Two-phase states require P below the critical " + ...
            "pressure.", P, pc);
    end
    props = saturationMix(Tsat(P), P, Q, out);
end

function props = saturationTQ(T, Q, out)
    checkQuality(Q);
    Tc = 647.096;
    if ~(T >= 273.16 && T < Tc)
        error("ThermoPropsMAT:OutOfRange", ...
            "Saturation temperature %.6g K is outside [273.16, %.4f) K.\n" + ...
            "  Two-phase states require T below the critical temperature.", T, Tc);
    end
    props = saturationMix(T, pSat(T), Q, out);
end

function checkQuality(Q)
    if ~(Q >= 0 && Q <= 1)
        error("ThermoPropsMAT:OutOfRange", ...
            "Vapor quality Q=%.6g is outside [0, 1].\n" + ...
            "  Provide Q within [0,1] for a two-phase state.", Q);
    end
end

% Saturated-mixture properties at (Tsat, Psat, Q).  Endpoints span the full
% saturation line: Region 1/2 below 623.15 K, Region 3 phase equilibrium above
% (up to the critical point).
function props = saturationMix(Ts, P, Q, out)
    if out == "Q"
        error("ThermoPropsMAT:NoImplementedModel", ...
            "Q as an OUTPUT is not implemented on the (P,Q)/(T,Q) path (it is " + ...
            "an input here).\n  Compute Q from a state point via (H,P), (S,P), etc.");
    end

    [liq, vap] = saturationEnds(Ts);

    % Specific volume mixes linearly with quality; density is its reciprocal.
    vf = 1 / liq.D;  vg = 1 / vap.D;
    v  = vf + Q * (vg - vf);

    props = struct();
    props.T = Ts;
    props.P = P;
    props.D = 1 / v;
    props.H = liq.H + Q * (vap.H - liq.H);
    props.S = liq.S + Q * (vap.S - liq.S);
    props.U = liq.U + Q * (vap.U - liq.U);
    % C (cp) is not defined on the two-phase dome; intentionally omitted so a
    % request raises NoImplementedModel via extractOutput.
end

% =========================================================================
% Input-pair inversion — TASK-006 (Phase 1 anchored + Phase 2 two-unknown)
%                         and TASK-005 (H,P)->Q
% =========================================================================
function value = invertPair1D(out, fixedKey, fixedVal, consKey, consVal)
% Anchored 1-D inversion.  One independent variable (fixedKey, "T" or "P") is
% given; the second input is a constraint property in {D,H,S,U}.  The state is
% recovered by reusing the verified forward (T,P) -> property evaluator, then
% the requested output is returned.  See docs/API_AND_UNITS.md §4c.
    st    = solveAnchored(fixedKey, fixedVal, consKey, consVal);
    value = propFromState(out, st);
end

function value = invertPair2D(out, k1, v1, k2, v2)
% Two-unknown inversion (Phase 2): both inputs are constraints in {D,H,S,U},
% neither T nor P is given.  Solved as a nested 1-D problem on the verified
% forward model: choose P as the outer variable, recover the full state from
% the inner anchored solve (P, k1)->state, and drive the second constraint k2
% to its target by adjusting P.  Reuses the robust 1-D machinery (including the
% two-phase handoff), so no separate 2-D Newton / backward equations are
% needed.  See docs/API_AND_UNITS.md §4d.
    if k1 == k2
        error("ThermoPropsMAT:UnsupportedInputPair", ...
            "Input pair must use two distinct properties; received (%s,%s).", ...
            k1, k2);
    end
    % Try (inner=k1, match=k2); if that ordering fails to bracket, swap roles.
    % Steam below the triple-point pressure is searched last.
    pMain = logspace(log10(611.657), log10(100e6), 32);   % triple .. 100 MPa
    pMain([1, end]) = [611.657, 100e6];    % exact: round-off can pass the limit
    pLow  = logspace(0, log10(611.657), 8);
    tries = {k1, v1, k2, v2, pMain; k2, v2, k1, v1, pMain; k1, v1, k2, v2, pLow};
    for i = 1:size(tries, 1)
        try
            st = solve2D(tries{i, :});
            break
        catch err
            if err.identifier ~= "ThermoPropsMAT:OutOfRange" || i == size(tries, 1)
                rethrow(err)
            end
        end
    end
    value = propFromState(out, st);
end

function st = solve2D(innerKey, innerVal, matchKey, matchVal, grid)
% Outer 1-D solve in P: for each trial P, solve the inner anchored state from
% (P, innerKey) and form the residual matchProp - matchVal.
    r    = @(P) residual2D(P, innerKey, innerVal, matchKey, matchVal);
    Pstar = scanForRoot(r, grid, innerKey, matchKey, matchVal);
    st    = solveAnchored("P", Pstar, innerKey, innerVal);
end

function rval = residual2D(P, innerKey, innerVal, matchKey, matchVal)
    try
        st = solveAnchored("P", P, innerKey, innerVal);
        x  = propFromState(matchKey, st);
        if isfinite(x), rval = x - matchVal; else, rval = NaN; end
    catch
        rval = NaN;
    end
end

function Pstar = scanForRoot(r, grid, innerKey, matchKey, matchVal)
% First sign change of r over the P grid that holds a root.  None -> OutOfRange.
    vals = arrayfun(r, grid);
    for i = 1:numel(grid) - 1
        a = vals(i);  b = vals(i+1);
        if isfinite(a) && a == 0, Pstar = grid(i); return, end
        if isfinite(a) && isfinite(b) && a * b < 0
            [ok, Pstar] = bracketedRoot(r, [grid(i), grid(i+1)], matchKey, matchVal);
            if ok, return, end
        elseif isfinite(a) ~= isfinite(b)
            [ok, Pstar] = edgeRoot(r, [grid(i), grid(i+1)], [a, b], matchKey, matchVal);
            if ok, return, end
        end
    end
    if abs(vals(end)) <= 1e-9 * abs(matchVal)   % state on the 100 MPa limit
        Pstar = grid(end);
        return
    end
    error("ThermoPropsMAT:OutOfRange", ...
        "No unique state found for the two-unknown pair (%s,%s) in the " + ...
        "implemented Water/IF97 domain.\n" + ...
        "  The inputs may be inconsistent, degenerate (near-collinear), or " + ...
        "near the critical point.", innerKey, matchKey);
end

function [ok, x] = edgeRoot(r, xs, rs, key, target)
% Root between a grid point with a state (finite r) and one without (NaN), such
% as cold liquid whose inner solve leaves the 273.15 K limit.  Bisects toward
% the edge of the valid range until r changes sign.
    ok = false;  x = NaN;
    iFin = find(isfinite(rs));
    good = xs(iFin);  rGood = rs(iFin);  bad = xs(3 - iFin);
    for k = 1:25
        m = 0.5 * (good + bad);  rm = r(m);
        if ~isfinite(rm)
            bad = m;
        elseif rm * rGood <= 0
            [ok, x] = bracketedRoot(r, sort([good, m]), key, target);
            return
        else
            good = m;  rGood = rm;
        end
    end
    if abs(rGood) <= 1e-6 * abs(target)    % the state sits on the edge itself
        ok = true;  x = good;
    end
end

% -------------------------------------------------------------------------
% Shared anchored solve returning a full state struct.
% -------------------------------------------------------------------------
function st = solveAnchored(fixedKey, fixedVal, consKey, consVal)
% Recover the full thermodynamic state from one anchor (T or P) plus one
% constraint property.  Fixed-P and fixed-T use different orderings because the
% saturation dome behaves differently in each:
%   * Fixed P: at a given pressure the dome is a clean GAP in the constraint
%     (compressed liquid and superheated vapor lie strictly outside it), so the
%     state is classified against the saturated endpoints FIRST.  This also
%     avoids the metastable Region-3 continuation that singlePhaseTP returns for
%     (T,P) points inside the dome.
%   * Fixed T: compressed liquid OVERLAPS the dome in H (liquid H rises above
%     h_f with pressure), so the single-phase liquid branch is tried FIRST,
%     resolving (T,H)->P toward the compressed-liquid pressure rather than the
%     saturation pressure.  Two-phase is the fallback.
    [hasSat, Psat, Tsat_] = satBoundary(fixedKey, fixedVal);
    if fixedKey == "P"
        st = solveAtFixedP(fixedVal, consKey, consVal, hasSat, Psat, Tsat_);
    else
        st = solveAtFixedT(fixedVal, consKey, consVal, hasSat, Psat, Tsat_);
    end
end

function st = solveAtFixedP(P, consKey, consVal, hasSat, Psat, Tsat_)
    if hasSat
        [okE, liq, vap] = satEndpointProps("P", P);
        if okE
            [lo, hi] = domeBounds(consKey, liq, vap);
            band = 1e-9 * abs(hi - lo);
            if consVal >= lo - band && consVal <= hi + band
                Q  = min(max(qualityFromConstraint(consKey, consVal, liq, vap), 0), 1);
                st = twoPhaseState(Q, liq, vap, Psat, Tsat_);
                return
            end
            % Outside the dome: search the correct single-phase branch only.
            d = 1e-7;
            if isLiquidSide(consKey, consVal, lo, hi)
                brackets = {[273.15, Tsat_ - d]};
            else
                brackets = {[Tsat_ + d, 1073.15]};
            end
        else
            brackets = {[273.15, 1073.15]};   % near-critical: unresolved dome
        end
    else
        brackets = {[273.15, 1073.15]};
    end
    g = @(Tt) safeProp(consKey, Tt, P) - consVal;
    [ok, T] = tryBracket(g, brackets, consKey, consVal);
    if ~ok
        [ok, T] = tryBracket(g, {[273.15, 1073.15]}, consKey, consVal);   % last-resort full range
    end
    if ~ok && consKey == "D"
        % Cold water is densest near 277 K, so a density above its 273.15 K value
        % matches on both sides of the peak.  Take the warmer state, which is the
        % branch that every lower density resolves to.
        [ok, T] = tryPastExtremum(g, [273.15, 280], brackets{1}(2), consKey, consVal);
    end
    if ok
        st = singleState(singlePhaseTP(T, P));
        return
    end
    raiseNoState("P", P, consKey, consVal);
end

function st = solveAtFixedT(T, consKey, consVal, hasSat, Psat, Tsat_)
    g = @(Pp) safeProp(consKey, T, Pp) - consVal;
    if hasSat
        d = Psat * 1e-7;
        % Liquid branch (high P) first to resolve the compressed-liquid overlap,
        % then vapor branch (low P).
        brackets = {[Psat + d, 100e6], [1, Psat - d]};
    else
        brackets = {[1, 100e6]};
    end
    [ok, P] = tryBracket(g, brackets, consKey, consVal);
    if ok
        st = singleState(singlePhaseTP(T, P));
        return
    end
    % Two-phase fallback.
    if hasSat
        [okE, liq, vap] = satEndpointProps("T", T);
        if okE
            [lo, hi] = domeBounds(consKey, liq, vap);
            band = 1e-9 * abs(hi - lo);
            if consVal >= lo - band && consVal <= hi + band
                Q  = min(max(qualityFromConstraint(consKey, consVal, liq, vap), 0), 1);
                st = twoPhaseState(Q, liq, vap, Psat, Tsat_);
                return
            end
        end
    end
    % Liquid H, S and U can turn over with pressure, so a value past the turning
    % point matches at two pressures.  Take the lower one, nearest saturation.
    [ok, P] = tryPastExtremum(g, brackets{1}, brackets{1}(1), consKey, consVal);
    if ok
        st = singleState(singlePhaseTP(T, P));
        return
    end
    raiseNoState("T", T, consKey, consVal);
end

function tf = isLiquidSide(consKey, consVal, lo, hi)
% Which single-phase branch the constraint sits on, outside the dome.
%   H,S,U: lo=Xf (liquid), hi=Xg (vapor) -> below dome is liquid.
%   D:     lo=Dg (vapor),  hi=Df (liquid) -> above dome is liquid.
    below = consVal < 0.5 * (lo + hi);
    if consKey == "D"
        tf = ~below;
    else
        tf = below;
    end
end

function raiseNoState(fixedKey, fixedVal, consKey, consVal)
    error("ThermoPropsMAT:OutOfRange", ...
        "No state found for (%s=%.6g, %s=%.6g) in the implemented Water/IF97 " + ...
        "domain.\n  The inputs may be inconsistent, two-phase outside the " + ...
        "resolved near-critical region, or otherwise out of range.", ...
        fixedKey, fixedVal, consKey, consVal);
end

function [hasSat, Psat, Tsat_] = satBoundary(fixedKey, fixedVal)
% Cheap saturation boundary at the anchor: just the saturation temperature and
% pressure (Eqs.30/31), used to split the single-phase search into liquid/vapor
% branches.  Does NOT compute saturated-endpoint densities.
    hasSat = false; Psat = NaN; Tsat_ = NaN;
    if fixedKey == "P"
        P = fixedVal;
        if P >= 611.657 && P <= 22.064e6      % triple point .. critical pressure
            Tsat_ = Tsat(P); Psat = P; hasSat = true;
        end
    else  % fixedKey == "T"
        T = fixedVal;
        if T >= 273.15 && T <= 647.096        % Eq.30 holds down to 273.15 K
            Tsat_ = T; Psat = pSat(T); hasSat = true;
        end
    end
end

function [ok, liq, vap] = satEndpointProps(fixedKey, fixedVal)
% Saturated-liquid/vapor property structs at the anchor (Region 1/2 below
% 623.15 K, Region 3 phase equilibrium above).  Returns ok=false when the
% near-critical densities cannot be separated.  Called only on the two-phase
% fallback, so its cost stays off the single-phase hot path.
    ok = false; liq = struct(); vap = struct();
    try
        if fixedKey == "P", Ts = Tsat(fixedVal); else, Ts = fixedVal; end
        [liq, vap] = saturationEnds(Ts);
        ok = true;
    catch
        ok = false;
    end
end

function [lo, hi] = domeBounds(consKey, liq, vap)
% Saturated value range of the constraint property (lo < hi).
    if consKey == "D"
        lo = vap.D;  hi = liq.D;     % vapor density < liquid density
    else
        lo = liq.(consKey);  hi = vap.(consKey);   % Xf < Xg for H,S,U
    end
end

function Q = qualityFromConstraint(consKey, consVal, liq, vap)
% Quality implied by the constraint property at the saturated endpoints.
    if consKey == "D"
        vf = 1 / liq.D;  vg = 1 / vap.D;
        v  = 1 / consVal;
        Q  = (v - vf) / (vg - vf);          % specific volume mixes linearly
    else
        Xf = liq.(consKey);  Xg = vap.(consKey);
        Q  = (consVal - Xf) / (Xg - Xf);
    end
end

function st = twoPhaseState(Q, liq, vap, Psat, Tsat_)
% Saturated-mixture state struct at quality Q (no C field: cp undefined here).
    vf = 1 / liq.D;  vg = 1 / vap.D;
    st = struct();
    st.T = Tsat_;
    st.P = Psat;
    st.D = 1 / (vf + Q * (vg - vf));
    st.H = liq.H + Q * (vap.H - liq.H);
    st.S = liq.S + Q * (vap.S - liq.S);
    st.U = liq.U + Q * (vap.U - liq.U);
    st.Q = Q;
end

function st = singleState(props)
% Single-phase state struct (quality undefined -> NaN).
    st   = props;
    st.Q = NaN;
end

function value = propFromState(out, st)
% Extract one output from a recovered state struct.
    if out == "Q"
        value = st.Q;
        return
    end
    if out == "C" && ~isfield(st, "C")
        error("ThermoPropsMAT:NoImplementedModel", ...
            "Output ""C"" (cp) is not defined for a two-phase state.\n" + ...
            "  Available two-phase outputs: T, P, D, H, S, U, Q.");
    end
    if ~isfield(st, out)
        error("ThermoPropsMAT:NoImplementedModel", ...
            "Output ""%s"" is not available for Water/IF97.\n" + ...
            "  Available outputs: %s.", out, strjoin(fieldnames(st), ", "));
    end
    value = st.(out);
end

function [ok, x] = tryBracket(g, brackets, consKey, consVal)
% Return the root of the first interval whose sign change holds one (fzero,
% base MATLAB, stays within the interval).  ok=false when none does.
    ok = false; x = NaN;
    for i = 1:numel(brackets)
        a = brackets{i}(1);  b = brackets{i}(2);
        if ~(a < b), continue, end
        ga = g(a);  gb = g(b);
        if ~isfinite(ga) || ~isfinite(gb), continue, end
        if ga == 0, ok = true; x = a; return, end
        if gb == 0, ok = true; x = b; return, end
        if ga * gb < 0
            [ok, x] = bracketedRoot(g, [a, b], consKey, consVal);
            if ok, return, end
        end
    end
end

function [ok, x] = tryPastExtremum(g, range, xEnd, consKey, consVal)
% Root of a g that has the same sign at both ends of its interval but reaches
% zero in between.  Locates the turning point of g inside range (fminbnd, base
% MATLAB), then solves between that point and xEnd.
    ok = false; x = NaN;
    ga = g(range(1));
    if ~(range(1) < range(2)) || ~isfinite(ga) || ga == 0, return, end
    s = sign(ga);
    [xm, gm] = fminbnd(@(xx) s * g(xx), range(1), range(2));
    if abs(gm) <= 1e-9 * abs(consVal)      % the target is the extreme value
        ok = true; x = xm;
    elseif gm < 0
        [ok, x] = tryBracket(g, {sort([xm, xEnd])}, consKey, consVal);
    end
end

function [ok, x] = bracketedRoot(g, bracket, key, target)
% fzero on a sign-changing bracket, accepted only if g really vanishes there.
% fzero also converges on a jump, such as density across the saturation line,
% and returns a point where the property does not match the target.
%
% IF97 properties also step slightly where two regions meet.  A target inside
% such a step has no exact root, so a step is accepted when both of its sides
% are within the mismatch IF97 allows at a region boundary (0.05 % in v,
% 0.2 kJ/kg in h, 0.2 J/(kg*K) in s).  Checking both sides rules out the
% saturation line even when the target is close to one side of it.
    [x, gx] = fzero(g, bracket);
    if abs(gx) <= 1e-9 * abs(target), ok = true; return, end
    switch key
        case "D",  tol = 5e-4 * abs(target);
        case "S",  tol = 0.2;
        otherwise, tol = 200;              % H, U
    end
    sides = [max(bracket(1), x * (1 - 1e-8)), min(bracket(2), x * (1 + 1e-8))];
    ok = all(abs([gx, g(sides(1)), g(sides(2))]) <= tol);   % false for NaN
end

function x = safeProp(key, T, P)
% Forward property at (T,P); returns NaN instead of throwing so bracket
% endpoints just outside the valid surface are skipped rather than aborting.
    try
        props = singlePhaseTP(T, P);
        x = props.(key);
    catch
        x = NaN;
    end
end

% =========================================================================
% Region 1 — Eq.(7), Tables 2/3/4
% =========================================================================
function props = region1(P, T)
    R = 461.526;            % J/(kg*K), Eq.(1)
    pStar = 16.53e6;        % Pa
    TStar = 1386;           % K
    [I, J, n] = region1Coeffs();

    pi  = P / pStar;
    tau = TStar / T;

    a = 7.1 - pi;
    b = tau - 1.222;

    g    = sum( n .* a.^I            .* b.^J );
    gp   = sum(-n .* I .* a.^(I-1)   .* b.^J );
    gt   = sum( n .* a.^I            .* J .* b.^(J-1) );
    gtt  = sum( n .* a.^I            .* J .* (J-1) .* b.^(J-2) );

    v  = R*T/P * pi * gp;
    props = struct();
    props.T = T;
    props.P = P;
    props.D = 1 / v;
    props.H = R*T * tau * gt;
    props.U = R*T * (tau*gt - pi*gp);
    props.S = R   * (tau*gt - g);
    props.C = R   * (-tau^2 * gtt);
end

% =========================================================================
% Region 2 — Eqs.(15)-(17), Tables 10/11/12/13/14
% =========================================================================
function props = region2(P, T)
    R = 461.526;
    pStar = 1e6;            % Pa
    TStar = 540;           % K
    [J0, n0]       = region2IdealCoeffs();
    [I, J, n]      = region2ResidualCoeffs();

    pi  = P / pStar;
    tau = TStar / T;
    b   = tau - 0.5;

    % ideal-gas part gamma^o and derivatives (Table 13)
    g0   = log(pi) + sum( n0 .* tau.^J0 );
    g0p  = 1/pi;
    g0t  = sum( n0 .* J0 .* tau.^(J0-1) );
    g0tt = sum( n0 .* J0 .* (J0-1) .* tau.^(J0-2) );

    % residual part gamma^r and derivatives (Table 14)
    gr   = sum( n .* pi.^I .* b.^J );
    grp  = sum( n .* I .* pi.^(I-1) .* b.^J );
    grt  = sum( n .* pi.^I .* J .* b.^(J-1) );
    grtt = sum( n .* pi.^I .* J .* (J-1) .* b.^(J-2) );

    gp  = g0p  + grp;
    gt  = g0t  + grt;
    gtt = g0tt + grtt;
    g   = g0   + gr;

    v = R*T/P * pi * gp;
    props = struct();
    props.T = T;
    props.P = P;
    props.D = 1 / v;
    props.H = R*T * tau * gt;
    props.U = R*T * (tau*gt - pi*gp);
    props.S = R   * (tau*gt - g);
    props.C = R   * (-tau^2 * gtt);
end

% =========================================================================
% Region 3 — Eq.(28), Tables 30/31/32.  Input is (P,T): solve for density.
% =========================================================================
function props = region3TP(P, T)
    rho   = region3SolveRho(P, T);
    props = region3Props(rho, T);
    props.P = P;            % use the exact input pressure for the P field
end

% Region 3 properties from (rho, T) directly — Eq.(28), Tables 31/32.
function props = region3Props(rho, T)
    R    = 461.526;
    rhoc = 322;            % kg/m^3, Eq.(4)
    Tc   = 647.096;        % K,      Eq.(2)
    tau  = Tc / T;
    delta = rho / rhoc;

    [phi, pd, pdd, pt, ptt, pdt] = region3Phi(delta, tau);

    props = struct();
    props.T = T;
    props.P = rhoc * R * T * delta^2 * pd;   % p(rho,T) from the EOS
    props.D = rho;
    props.H = R*T * (tau*pt + delta*pd);
    props.U = R*T * (tau*pt);
    props.S = R   * (tau*pt - phi);
    num = (delta*pd - delta*tau*pdt)^2;
    den = (2*delta*pd + delta^2*pdd);
    props.C = R * (-tau^2*ptt + num/den);
end

% =========================================================================
% Region 3 saturated densities — phase equilibrium at Tsat (623.15 K..Tc).
%
% IF97 gives psat(T) (Eq.30) but no explicit saturated densities in Region 3.
% At fixed T < Tc the Region-3 isotherm p(rho) has a van der Waals loop, so
% p(rho)=psat has three roots.  The smallest density root is saturated vapor,
% the largest is saturated liquid (the middle root is mechanically unstable).
% A coarse delta scan brackets every sign change; the extreme roots are the
% physical endpoints.  Densities separate cleanly until very near Tc.
% =========================================================================
function [rhoL, rhoV] = region3SatRho(T)
    rhoc = 322;
    Tc   = 647.096;
    tau  = Tc / T;
    ps   = pSat(T);

    pf   = @(d) region3Pressure(d, tau, T) - ps;
    grid = 0.10:0.03:2.60;                 % delta scan (rho up to ~837 kg/m^3)
    roots = [];
    fPrev = pf(grid(1));
    for i = 2:numel(grid)
        fCur = pf(grid(i));
        if isfinite(fPrev) && isfinite(fCur) && fPrev * fCur < 0
            roots(end+1) = fzero(pf, [grid(i-1), grid(i)]); %#ok<AGROW>
        end
        fPrev = fCur;
    end
    if numel(roots) < 2
        error("ThermoPropsMAT:OutOfRange", ...
            "Saturated densities could not be resolved at T=%.6g K " + ...
            "(too close to the critical point).\n" + ...
            "  Restrict T below the near-critical limit.", T);
    end
    rhoV = rhoc * min(roots);
    rhoL = rhoc * max(roots);
end

function p = region3Pressure(delta, tau, T)
    R    = 461.526;
    rhoc = 322;
    [~, pd] = region3Phi(delta, tau);
    p = rhoc * R * T * delta^2 * pd;
end

% Saturated-liquid and saturated-vapor property structs at Tsat, for the full
% saturation line 273.16 K <= Tsat <= Tc (Region 1/2 below 623.15 K, Region 3
% phase equilibrium above).  Psat is the Eq.(30) saturation pressure.
function [liq, vap, Psat] = saturationEnds(T)
    Tc = 647.096;
    if T < 273.16 || T > Tc
        error("ThermoPropsMAT:OutOfRange", ...
            "Saturation temperature %.6g K is outside [273.16, %.4f] K " + ...
            "(triple point .. critical point).", T, Tc);
    end
    Psat = pSat(T);
    if T <= 623.15
        liq = region1(Psat, T);
        vap = region2(Psat, T);
    else
        [rhoL, rhoV] = region3SatRho(T);
        liq = region3Props(rhoL, T);
        vap = region3Props(rhoV, T);
        liq.P = Psat;   % report the Eq.(30) saturation pressure
        vap.P = Psat;
    end
end

function rho = region3SolveRho(P, T)
% Solve the Region-3 EOS p(rho,T)=P for density.
%
% For T >= Tc the isotherm p(rho) is monotonic in rho, so the root is unique.
% For 623.15 K < T < Tc the sub-critical isotherm has a van der Waals loop and
% p(rho)=P can have THREE roots (a stable saturated-vapor branch, an unstable
% middle branch, and a stable saturated-liquid branch).  A single full-range
% bracket then converges to whichever root bisection happens to land on,
% returning the wrong density near the saturation line (e.g. the liquid root
% when the state is vapor).  The physical root is selected by side of the
% saturation pressure: liquid (largest root) when P >= psat(T), vapor (smallest
% root) when P < psat(T).  Restricting the bracket to the stable branch with the
% saturated densities makes p(rho) monotonic over the search interval, so the
% root is unique again.  (TASK-007: fixes near-saturation Region-3 root choice.)
%
% The bracket ends at deltaMax.  In Region 3, p(deltaMax) is above 100 MPa at
% every T and p still rises with density there.  At higher density the EOS turns
% over (at 623.15 K, p < 0 at delta = 3), so a wider bracket can miss the root.
    Tc   = 647.096;
    rhoc = 322;
    deltaMax = 2.4;
    if T < Tc
        ps = pSat(T);
        [rhoL, rhoV, resolved] = trySatRho(T);
        if resolved
            if P >= ps
                if region3Pressure(rhoL/rhoc, Tc/T, T) >= P
                    rho = rhoL;            % P equals psat to round-off
                else
                    rho = region3RhoBracket(P, T, rhoL/rhoc, deltaMax);  % liquid
                end
            elseif region3Pressure(rhoV/rhoc, Tc/T, T) <= P
                rho = rhoV;                % P equals psat to round-off
            else
                rho = region3RhoBracket(P, T, 1e-6, rhoV/rhoc);  % vapor branch
            end
            return
        end
        % Near-critical: the two density roots have merged and cannot be
        % separated; the loop is negligibly shallow there, so the full-range
        % solve is accurate enough.  Fall through to it.
    end
    rho = region3RhoBracket(P, T, 1e-6, deltaMax);   % supercritical / unresolved
end

function [rhoL, rhoV, resolved] = trySatRho(T)
% Saturated liquid/vapor densities at T from the Region-3 phase-equilibrium
% construction; resolved=false when the roots cannot be separated near Tc.
    rhoL = NaN; rhoV = NaN; resolved = false;
    try
        [rhoL, rhoV] = region3SatRho(T);
        resolved = isfinite(rhoL) && isfinite(rhoV) && rhoL > rhoV;
    catch
        resolved = false;
    end
end

function rho = region3RhoBracket(P, T, lo, hi)
% Safeguarded Newton/bisection for p(rho,T)=P over a delta bracket [lo,hi] on
% which p(delta) is monotonic (a single stable branch), so the root is unique.
    R    = 461.526;
    rhoc = 322;
    Tc   = 647.096;
    tau  = Tc / T;

    pressFromDelta = @(delta) deal_p(delta, tau, T, R, rhoc);

    % Bracket the sign change first, then run a Newton iteration safeguarded by
    % the bracket: any Newton step that leaves the bracket or fails to reduce
    % |f| is replaced by a bisection step.
    flo = pressFromDelta(lo) - P;
    fhi = pressFromDelta(hi) - P;
    if flo * fhi > 0
        error("ThermoPropsMAT:OutOfRange", ...
            "Region 3 density solve failed to bracket a root for " + ...
            "P=%.6g Pa, T=%.6g K.\n  State may be outside the " + ...
            "implemented IF97 Region 3 range.", P, T);
    end

    delta = 0.5*(lo + hi);
    ptol  = 1e-9 * max(P, 1);
    for it = 1:100
        [pCalc, dpddelta] = pressFromDelta(delta);
        f = pCalc - P;
        if abs(f) <= ptol
            break
        end
        % Maintain the bracket around the sign change.
        if flo * f <= 0
            hi = delta; fhi = f;
        else
            lo = delta; flo = f;
        end
        % Newton candidate; accept only if finite, in-bracket, and progressing.
        useBisect = true;
        if dpddelta ~= 0 && isfinite(dpddelta)
            cand = delta - f / dpddelta;
            if isfinite(cand) && cand > lo && cand < hi
                delta = cand; useBisect = false;
            end
        end
        if useBisect
            delta = 0.5*(lo + hi);
        end
        if (hi - lo) <= 1e-14 * delta
            break
        end
    end

    rho = delta * rhoc;
end

function [pCalc, dpddelta] = deal_p(delta, tau, T, R, rhoc)
    [~, pd, pdd] = region3Phi(delta, tau);
    pCalc    = rhoc * R * T * delta^2 * pd;
    dpddelta = rhoc * R * T * (2*delta*pd + delta^2*pdd);
end

function [phi, pd, pdd, pt, ptt, pdt] = region3Phi(delta, tau)
    [n1, I, J, n] = region3Coeffs();

    phi = n1*log(delta)         + sum( n .* delta.^I       .* tau.^J );
    pd  = n1/delta              + sum( n .* I .* delta.^(I-1) .* tau.^J );
    pdd = -n1/delta^2           + sum( n .* I .* (I-1) .* delta.^(I-2) .* tau.^J );
    pt  =                          sum( n .* delta.^I .* J .* tau.^(J-1) );
    ptt =                          sum( n .* delta.^I .* J .* (J-1) .* tau.^(J-2) );
    pdt =                          sum( n .* I .* delta.^(I-1) .* J .* tau.^(J-1) );
end

% =========================================================================
% Region 4 — saturation line, Eqs.(29)-(31), Table 34
% =========================================================================
function ps = pSat(T)
    % Saturation pressure ps(T), Eq.(30). Returns Pa.
    n = region4Coeffs();
    th = T + n(9) / (T - n(10));        % theta, Eq.(29b) with T*=1 K
    A =      th^2 + n(1)*th + n(2);
    B = n(3)*th^2 + n(4)*th + n(5);
    C = n(6)*th^2 + n(7)*th + n(8);
    ps = (2*C / (-B + sqrt(B^2 - 4*A*C)))^4;   % MPa (p* = 1 MPa)
    ps = ps * 1e6;                              % Pa
end

function Ts = Tsat(P)
    % Saturation temperature Ts(P), Eq.(31). P in Pa, returns K.
    n = region4Coeffs();
    beta = (P/1e6)^(0.25);              % beta, Eq.(29a) with p* = 1 MPa
    E =      beta^2 + n(3)*beta + n(6);
    F = n(1)*beta^2 + n(4)*beta + n(7);
    G = n(2)*beta^2 + n(5)*beta + n(8);
    D = 2*G / (-F - sqrt(F^2 - 4*E*G));
    Ts = (n(10) + D - sqrt((n(10)+D)^2 - 4*(n(9) + n(10)*D))) / 2;
end

% =========================================================================
% B23 boundary — Eq.(5), Table 1
% =========================================================================
function p = pB23(T)
    % Region 2/3 boundary pressure pB23(T). T in K, returns Pa.
    n = b23Coeffs();
    pi = n(1) + n(2)*T + n(3)*T^2;     % theta = T (T* = 1 K), p* = 1 MPa
    p = pi * 1e6;                       % Pa
end

% =========================================================================
% Coefficient tables (transcribed verbatim from IAPWS R7-97(2012))
% =========================================================================
function [I, J, n] = region1Coeffs()
    % Table 2 (34 terms)
    persistent PI PJ PN
    if isempty(PN)
        PI = [0 0 0 0 0 0 0 0 1 1 1 1 1 1 2 2 2 2 2 3 3 3 4 4 4 5 8 8 21 23 29 30 31 32];
        PJ = [-2 -1 0 1 2 3 4 5 -9 -7 -1 0 1 3 -3 0 1 3 17 -4 0 6 -5 -2 10 -8 -11 -6 -29 -31 -38 -39 -40 -41];
        PN = [ 0.14632971213167,  -0.84548187169114,  -0.37563603672040e1, ...
               0.33855169168385e1,-0.95791963387872,   0.15772038513228, ...
              -0.16616417199501e-1,0.81214629983568e-3, 0.28319080123804e-3, ...
              -0.60706301565874e-3,-0.18990068218419e-1,-0.32529748770505e-1, ...
              -0.21841717175414e-1,-0.52838357969930e-4,-0.47184321073267e-3, ...
              -0.30001780793026e-3, 0.47661393906987e-4,-0.44141845330846e-5, ...
              -0.72694996297594e-15,-0.31679644845054e-4,-0.28270797985312e-5, ...
              -0.85205128120103e-9,-0.22425281908000e-5,-0.65171222895601e-6, ...
              -0.14341729937924e-12,-0.40516996860117e-6,-0.12734301741641e-8, ...
              -0.17424871230634e-9,-0.68762131295531e-18, 0.14478307828521e-19, ...
               0.26335781662795e-22,-0.11947622640071e-22, 0.18228094581404e-23, ...
              -0.93537087292458e-25];
    end
    I = PI; J = PJ; n = PN;
end

function [J0, n0] = region2IdealCoeffs()
    % Table 10 (9 terms)
    persistent PJ0 PN0
    if isempty(PN0)
        PJ0 = [0 1 -5 -4 -3 -2 -1 2 3];
        PN0 = [-0.96927686500217e1, 0.10086655968018e2,-0.56087911283020e-2, ...
                0.71452738081455e-1,-0.40710498223928,   0.14240819171444e1, ...
               -0.43839511319450e1, -0.28408632460772,   0.21268463753307e-1];
    end
    J0 = PJ0; n0 = PN0;
end

function [I, J, n] = region2ResidualCoeffs()
    % Table 11 (43 terms)
    persistent PI PJ PN
    if isempty(PN)
        PI = [1 1 1 1 1 2 2 2 2 2 3 3 3 3 3 4 4 4 5 6 6 6 7 7 7 8 8 9 10 10 10 16 16 18 20 20 20 21 22 23 24 24 24];
        PJ = [0 1 2 3 6 1 2 4 7 36 0 1 3 6 35 1 2 3 7 3 16 35 0 11 25 8 36 13 4 10 14 29 50 57 20 35 48 21 53 39 26 40 58];
        PN = [-0.17731742473213e-2,-0.17834862292358e-1,-0.45996013696365e-1, ...
              -0.57581259083432e-1,-0.50325278727930e-1,-0.33032641670203e-4, ...
              -0.18948987516315e-3,-0.39392777243355e-2,-0.43797295650573e-1, ...
              -0.26674547914087e-4, 0.20481737692309e-7, 0.43870667284435e-6, ...
              -0.32277677238570e-4,-0.15033924542148e-2,-0.40668253562649e-1, ...
              -0.78847309559367e-9, 0.12790717852285e-7, 0.48225372718507e-6, ...
               0.22922076337661e-5,-0.16714766451061e-10,-0.21171472321355e-2, ...
              -0.23895741934104e2, -0.59059564324270e-17,-0.12621808899101e-5, ...
              -0.38946842435739e-1, 0.11256211360459e-10,-0.82311340897998e1, ...
               0.19809712802088e-7, 0.10406965210174e-18,-0.10234747095929e-12, ...
              -0.10018179379511e-8,-0.80882908646985e-10, 0.10693031879409, ...
              -0.33662250574171,    0.89185845355421e-24, 0.30629316876232e-12, ...
              -0.42002467698208e-5,-0.59056029685639e-25, 0.37826947613457e-5, ...
              -0.12768608934681e-14, 0.73087610595061e-28, 0.55414715350778e-16, ...
              -0.94369707241210e-6];
    end
    I = PI; J = PJ; n = PN;
end

function [n1, I, J, n] = region3Coeffs()
    % Table 30: n1 is the ln(delta) coefficient; remaining 39 terms i=2..40.
    persistent PN1 PI PJ PN
    if isempty(PN)
        PN1 = 0.10658070028513e1;
        PI = [0 0 0 0 0 0 0 1 1 1 1 2 2 2 2 2 2 3 3 3 3 3 4 4 4 4 5 5 5 6 6 6 7 8 9 9 10 10 11];
        PJ = [0 1 2 7 10 12 23 2 6 15 17 0 2 6 7 22 26 0 2 4 16 26 0 2 4 26 1 3 26 0 2 26 2 26 2 26 0 1 26];
        PN = [-0.15732845290239e2, 0.20944396974307e2,-0.76867707878716e1, ...
               0.26185947787954e1,-0.28080781148620e1, 0.12053369696517e1, ...
              -0.84566812812502e-2,-0.12654315477714e1,-0.11524407806681e1, ...
               0.88521043984318,   -0.64207765181607,   0.38493460186671, ...
              -0.85214708824206,    0.48972281541877e1,-0.30502617256965e1, ...
               0.39420536879154e-1, 0.12558408424308,  -0.27999329698710, ...
               0.13899799569460e1,-0.20189915023570e1,-0.82147637173963e-2, ...
              -0.47596035734923,    0.43984074473500e-1,-0.44476435428739, ...
               0.90572070719733,    0.70522450087967,   0.10770512626332, ...
              -0.32913623258954,   -0.50871062041158,  -0.22175400873096e-1, ...
               0.94260751665092e-1, 0.16436278447961,  -0.13503372241348e-1, ...
              -0.14834345352472e-1, 0.57922953628084e-3, 0.32308904703711e-2, ...
               0.80964802996215e-4,-0.16557679795037e-3,-0.44923899061815e-4];
    end
    n1 = PN1; I = PI; J = PJ; n = PN;
end

function n = region4Coeffs()
    % Table 34 (n1..n10)
    persistent PN
    if isempty(PN)
        PN = [ 0.11670521452767e4,-0.72421316703206e6,-0.17073846940092e2, ...
               0.12020824702470e5,-0.32325550323333e7, 0.14915108613530e2, ...
              -0.48232657361591e4, 0.40511340542057e6,-0.23855557567849, ...
               0.65017534844798e3];
    end
    n = PN;
end

function n = b23Coeffs()
    % Table 1 (n1..n5)
    persistent PN
    if isempty(PN)
        PN = [ 0.34805185628969e3,-0.11671859879975e1, 0.10192970039326e-2, ...
               0.57254459862746e3, 0.13918839778870e2];
    end
    n = PN;
end
