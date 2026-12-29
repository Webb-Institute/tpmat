function value = solvePair(spec, outputKey, key1, value1, key2, value2)
% thermoprops.inversion.solvePair  Fluid-agnostic input-pair inversion.
%
%   value = thermoprops.inversion.solvePair(spec, outputKey, ...
%                                           key1, value1, key2, value2)
%
%   Recovers a SINGLE-PHASE thermodynamic state from either
%     * an anchored pair  — one of T or P plus one constraint in {D,H,S,U}
%                           (1-D bracketed root find), or
%     * a two-unknown pair — both inputs constraints in {D,H,S,U}
%                           (nested 1-D solve, outer variable P),
%   by numerically inverting the fluid's verified forward (T,P) -> properties
%   evaluator, then returns the requested output.  This generalizes the
%   machinery proven inside Water/IF97 so that no per-fluid module
%   re-implements inversion.  Water keeps its own internal copy (its dome
%   handoff is IF97-specific); consolidation is a separate owner decision.
%
%   Keys must already be CANONICAL ("T","P","D","H","S","U","C","Q"); alias
%   resolution is the caller's job.
%
%   spec fields
%   -----------
%   name        string         Fluid display name for error messages.
%   forwardTP   function       @(T,P) -> props struct with SI mass-basis
%                              fields T, P, D, H, S, U, C.  Must THROW for
%                              states it does not support (two-phase region,
%                              solid region, outside its envelope); a throw is
%                              treated as "no state here", never as a failure.
%   TBounds     [Tmin Tmax]    Solve interval for the temperature variable, K.
%   PBounds     [Pmin Pmax]    Solve interval for the pressure variable, Pa
%                              (Pmin > 0; pressure searches are logarithmic).
%   phaseSplit  [] or function Optional.  @(fixedKey, fixedVal) -> struct with
%                              fields has (logical), lo, hi: the two-phase
%                              exclusion interval in the SOLVED variable
%                              (T when fixedKey=="P"; P when fixedKey=="T").
%                              Used to split the search into single-phase
%                              branches so each is monotonic in the constraint.
%   isochore    function       Optional.  @(D) -> struct describing the states
%                              at a fixed density D (kg/m^3), or [] when they
%                              cannot be determined.  Fields:
%                                TLo    lowest temperature at which D is single
%                                       phase (the saturation temperature of D,
%                                       or the lower temperature limit)
%                                PLo    pressure at TLo (0 if not needed)
%                                evalT  @(T) -> props struct at (T, D), no guards
%   DGrid       function       Required with isochore.  @() -> increasing
%                              densities (kg/m^3) to scan, close together near
%                              the saturation curve.
%
%   How the pair is solved
%   ----------------------
%   With an isochore interface, a pair that fixes the density is a 1-D solve in
%   T along that isochore, where H, S, U and P all rise with T, so there is one
%   root and nothing to step over.  The other two-unknown pairs scan DGrid the
%   same way.  Without the interface, the nested pressure solve is used.
%
%   Contract (mirrors docs/API_AND_UNITS.md sec. 4c/4d, single-phase scope)
%   ----------------------------------------------------------------------
%   * Single-phase only.  This layer never constructs two-phase mixture
%     states; a constraint value that falls inside the fluid's two-phase
%     region finds no single-phase root and raises ThermoPropsMAT:OutOfRange.
%     (The full-dome driver, thermoprops.fluids.frameworkFluid, handles
%     saturation and two-phase states.)
%   * At fixed T the liquid branch (above the bubble/saturation pressure) is
%     searched FIRST, so e.g. (T,H) resolves to the compressed-liquid pressure
%     where liquid and gas values could both match (the Water sec. 4c lesson).
%     Otherwise roots are taken at the first bracketed sign change scanning
%     the interval upward.
%   * Q output for a recovered single-phase state is NaN (sec. 4c); callers
%     that do not define quality at all (pseudo-pure fluids) must reject Q
%     before calling.
%   * No bracketed root anywhere -> ThermoPropsMAT:OutOfRange.  A degenerate
%     near-collinear pair such as (H,U) is accepted but not guaranteed unique.
%
%   See also thermoprops.fluids.Air, thermoprops.fluids.WaterIF97

    consts = ["D", "H", "S", "U"];
    k = sort([string(key1), string(key2)]);

    [done, st] = solveByDensity(spec, string(key1), value1, string(key2), value2);
    if done
        value = propFromState(spec, string(outputKey), st);
        return
    end

    if any(k == "P") && any(ismember(k, consts))
        [aVal, cKey, cVal] = pickAnchor(key1, value1, key2, value2, "P");
        st = solveAnchored(spec, "P", aVal, cKey, cVal);
    elseif any(k == "T") && any(ismember(k, consts))
        [aVal, cKey, cVal] = pickAnchor(key1, value1, key2, value2, "T");
        st = solveAnchored(spec, "T", aVal, cKey, cVal);
    elseif all(ismember(k, consts)) && k(1) ~= k(2)
        st = solveTwoUnknown(spec, string(key1), value1, string(key2), value2);
    else
        error("ThermoPropsMAT:UnsupportedInputPair", ...
            "%s: the inversion layer does not support the input pair (%s, %s).\n" + ...
            "  Supported: one anchor (T or P) plus a constraint in {D,H,S,U},\n" + ...
            "  or two distinct constraints drawn from {D,H,S,U}.", ...
            spec.name, string(key1), string(key2));
    end

    value = propFromState(spec, string(outputKey), st);
end

% =========================================================================
% Pair plumbing
% =========================================================================
function [anchorVal, consKey, consVal] = pickAnchor(k1, v1, k2, v2, anchorKey)
    if string(k1) == anchorKey
        anchorVal = v1;  consKey = string(k2);  consVal = v2;
    else
        anchorVal = v2;  consKey = string(k1);  consVal = v1;
    end
end

function value = propFromState(spec, out, st)
    if out == "Q"
        value = st.Q;     % single-phase quality contract: NaN (sec. 4c)
        return
    end
    if ~isfield(st, char(out))
        error("ThermoPropsMAT:NoImplementedModel", ...
            "%s: output ""%s"" is not available from an inverted state.\n" + ...
            "  Available outputs: %s.", ...
            spec.name, out, strjoin(string(fieldnames(st)), ", "));
    end
    value = st.(char(out));
end

function st = stateAt(spec, T, P)
    st   = spec.forwardTP(T, P);
    st.Q = NaN;                       % single-phase: quality undefined
end

function x = safeProp(spec, key, T, P)
% Forward property at (T,P); NaN instead of a throw so bracket/scan points in
% unsupported regions (two-phase, solid, outside envelope) are skipped.
    try
        props = spec.forwardTP(T, P);
        x = props.(char(key));
    catch
        x = NaN;
    end
end

% =========================================================================
% Anchored 1-D inversion
% =========================================================================
function st = solveAnchored(spec, fixedKey, fixedVal, consKey, consVal)
    if ~isfinite(fixedVal) || ~isfinite(consVal)
        raiseNoState(spec, fixedKey, fixedVal, consKey, consVal);
    end

    split = struct("has", false, "lo", NaN, "hi", NaN);
    if isfield(spec, "phaseSplit") && ~isempty(spec.phaseSplit)
        split = spec.phaseSplit(fixedKey, fixedVal);
    end

    if fixedKey == "P"
        checkBox(spec, "P", fixedVal, spec.PBounds);
        lo = spec.TBounds(1);  hi = spec.TBounds(2);
        g  = @(T) safeProp(spec, consKey, T, fixedVal) - consVal;
        if split.has
            d = max(1e-9 * (hi - lo), 1e-9);
            % Liquid branch (low T at fixed P) first, then vapor branch.
            ivals = {[lo, split.lo - d], [split.hi + d, hi]};
        else
            ivals = {[lo, hi]};
        end
        logScan = false;
    else  % fixedKey == "T"
        checkBox(spec, "T", fixedVal, spec.TBounds);
        lo = spec.PBounds(1);  hi = spec.PBounds(2);
        g  = @(P) safeProp(spec, consKey, fixedVal, P) - consVal;
        if split.has
            % Liquid branch (high P) FIRST: resolves the compressed-liquid
            % overlap in H (sec. 4c), then the vapor branch (low P).
            ivals = {[split.hi * (1 + 1e-9), hi], [lo, split.lo * (1 - 1e-9)]};
        else
            ivals = {[lo, hi]};
        end
        logScan = true;
    end

    [ok, x] = solveIntervals(g, ivals, logScan, consVal);
    if ~ok
        raiseNoState(spec, fixedKey, fixedVal, consKey, consVal);
    end
    if fixedKey == "P"
        st = stateAt(spec, x, fixedVal);
    else
        st = stateAt(spec, fixedVal, x);
    end
end

function checkBox(spec, key, val, bounds)
    if val < bounds(1) || val > bounds(2)
        error("ThermoPropsMAT:OutOfRange", ...
            "%s: %s = %.6g is outside the implemented inversion range " + ...
            "[%.6g, %.6g].\n  Provide an anchor value inside the range.", ...
            spec.name, key, val, bounds(1), bounds(2));
    end
end

function raiseNoState(spec, fixedKey, fixedVal, consKey, consVal)
    error("ThermoPropsMAT:OutOfRange", ...
        "%s: no single-phase state found for (%s=%.6g, %s=%.6g) in the " + ...
        "implemented domain.\n  The inputs may be inconsistent, lie in a " + ...
        "two-phase or solid region, or be otherwise out of range.", ...
        spec.name, fixedKey, fixedVal, consKey, consVal);
end

function [ok, x] = solveIntervals(g, ivals, logScan, target)
% Solve g(x)=0 over the first interval that yields a root.  Per interval:
% try the endpoints as a bracket (fast path, valid when the constraint is
% monotonic there); if that fails — non-monotonic constraint, or an endpoint
% in an unsupported region (NaN) — scan a fixed grid and take the FIRST
% adjacent finite sign change.  fzero (base MATLAB, Brent-type) stays within
% the handed bracket.  Each root is checked by bracketedRoot, because a sign
% change can also come from the liquid-vapor jump, which is not a root.
    nScan = 24;
    ok = false;  x = NaN;
    for i = 1:numel(ivals)
        a = ivals{i}(1);  b = ivals{i}(2);
        if ~(a < b), continue, end

        ga = g(a);  gb = g(b);
        if isfinite(ga) && ga == 0, ok = true; x = a; return, end
        if isfinite(gb) && gb == 0, ok = true; x = b; return, end
        if isfinite(ga) && isfinite(gb) && ga * gb < 0
            [ok, x] = bracketedRoot(g, [a, b], [ga, gb], target);
            if ok, return, end
        end

        % Grid-scan fallback (first sign change scanning upward).  A NaN
        % next to a finite value marks a validity boundary (freezing line,
        % envelope edge): refine into the gap, since the root may sit between
        % the boundary and the finite neighbour.
        if logScan
            grid = logspace(log10(a), log10(b), nScan);
        else
            grid = linspace(a, b, nScan);
        end
        grid([1, end]) = [a, b];              % logspace can overshoot b
        vals = arrayfun(g, grid);
        for j = 1:nScan - 1
            va = vals(j);  vb = vals(j + 1);
            if isfinite(va) && va == 0, ok = true; x = grid(j); return, end
            if isfinite(va) && isfinite(vb) && va * vb < 0
                [ok, x] = bracketedRoot(g, [grid(j), grid(j + 1)], [va, vb], target);
                if ok, return, end
            end
            if isfinite(vb) && ~isfinite(va)
                [ok, x] = nanEdgeBracket(g, grid(j), grid(j + 1), vb, target);
                if ok, return, end
            elseif isfinite(va) && ~isfinite(vb)
                [ok, x] = nanEdgeBracket(g, grid(j + 1), grid(j), va, target);
                if ok, return, end
            end
        end

        % At fixed T, the enthalpy of a dense fluid falls and then rises with
        % pressure.  Near the turning point both roots lie between two grid
        % points, so the scan sees no sign change.
        if logScan
            [ok, x] = turningPointRoot(g, grid, vals, target);
            if ok, return, end
        end
    end
end

function [ok, x] = turningPointRoot(g, grid, vals, target)
% Look for a root beside a local extremum of g that approaches zero without
% crossing it at the grid points.  Returns the lower of the two roots.
    ok = false;  x = NaN;
    for j = find(isfinite(vals))
        a = j;  b = j;
        if j > 1 && isfinite(vals(j - 1)),           a = j - 1; end
        if j < numel(grid) && isfinite(vals(j + 1)), b = j + 1; end
        if a == b || any(abs(vals([a, b])) < abs(vals(j))) || ...
                any(vals([a, b]) * vals(j) < 0)
            continue
        end
        s  = sign(vals(j));
        xm = exp(fminbnd(@(u) s * g(exp(u)), log(grid(a)), log(grid(b)), ...
                         optimset("TolX", 1e-7)));
        gm = g(xm);
        if s * gm < 0
            [ok, x] = bracketedRoot(g, [grid(a), xm], [vals(a), gm], target);
        elseif abs(gm) <= 1e-9 * max(abs(target), abs(vals(j)))
            ok = true;  x = xm;               % the turning point itself
        end
        if ok, return, end
    end
end

function [ok, x] = bracketedRoot(g, bracket, gEnds, target)
% fzero on a sign-changing bracket, accepted only if g really vanishes there.
% fzero also converges on a jump discontinuity (e.g. density across the
% saturation line), where the residual stays comparable to the jump.
    [x, gx] = fzero(g, bracket);
    ok = abs(gx) <= 1e-6 * max(sum(abs(gEnds)), abs(target));   % false for NaN
end

function [ok, x] = nanEdgeBracket(g, xNaN, xFin, gFin, target)
% Bisect the gap between an invalid point (xNaN) and a finite point (xFin,
% g(xFin)=gFin) toward the validity boundary; if g changes sign before the
% boundary, hand fzero the resulting finite bracket.
    ok = false;  x = NaN;
    lo = xNaN;  hi = xFin;  ghi = gFin;
    for it = 1:60
        m  = 0.5 * (lo + hi);
        gm = g(m);
        if ~isfinite(gm)
            lo = m;                          % still invalid: shrink the gap
        elseif gm == 0
            ok = true;  x = m;  return
        elseif gm * ghi < 0
            [ok, x] = bracketedRoot(g, sort([m, hi]), [gm, ghi], target);
            return
        else
            hi = m;  ghi = gm;               % same sign: move toward boundary
        end
        if abs(hi - lo) <= 1e-9 * abs(xFin), break, end
    end
    % The state can lie on the boundary itself (for example on the upper
    % temperature limit), where g reaches zero without changing sign.
    if abs(ghi) <= 1e-6 * max(abs(gFin), abs(target))
        ok = true;  x = hi;
    end
end

% =========================================================================
% Density-based inversion (fluids that provide spec.isochore)
% =========================================================================
function [done, st] = solveByDensity(spec, k1, v1, k2, v2)
% Solve the pair along lines of constant density.  done=false means that this
% method does not apply and the caller must use the pressure-based searches.
    done = false;  st = struct();
    keys = [k1, k2];
    if ~isfield(spec, "isochore") || isempty(spec.isochore) || k1 == k2 ...
            || ~all(ismember(keys, ["T", "P", "D", "H", "S", "U"])) ...
            || ~isfinite(v1) || ~isfinite(v2)
        return
    end

    if any(keys == "D")
        if k1 == "D", D = v1; key = k2; val = v2; else, D = v2; key = k1; val = v1; end
        if key == "P", checkBox(spec, "P", val, spec.PBounds); end
        if key == "T", checkBox(spec, "T", val, spec.TBounds); end
        if key == "P"
            return                      % the anchored (P,D) search is reliable
        end
        iso = [];
        if D > 0, iso = spec.isochore(D); end
        if isempty(iso) && D > 0
            return
        end
        if ~isempty(iso)
            T = isochoreT(spec, iso, key, val, 1e-6);
            [done, st] = guardedState(spec, iso, D, T);
        end
        if ~done
            % H, S and U rise with T along an isochore, so there is no other root.
            raiseNoState(spec, "D", D, key, val);
        end
        return
    end

    if any(ismember(keys, ["T", "P"]))
        return
    end

    % Two of {H,S,U}: follow the line of constant inner property over density.
    % S is the best inner key, because H and U both rise with D at constant S.
    if k2 == "S" || (k1 ~= "S" && k2 == "U")
        [k1, v1, k2, v2] = deal(k2, v2, k1, v1);
    end
    r = @(D) isochoreResidual(spec, D, k1, v1, k2, v2);
    grid = spec.DGrid();
    vals = arrayfun(r, grid);
    for pass = 1:2                      % sign changes first, then dome edges
        for i = 1:numel(grid) - 1
            a = vals(i);  b = vals(i + 1);
            ok = false;
            if pass == 1 && isfinite(a) && isfinite(b) && a * b <= 0
                [ok, D] = splitBracket(r, grid(i), a, grid(i + 1), b, v2);
            elseif pass == 2 && isfinite(b) && ~isfinite(a)
                [ok, D] = nanEdgeBracket(r, grid(i), grid(i + 1), b, v2);
            elseif pass == 2 && isfinite(a) && ~isfinite(b)
                [ok, D] = nanEdgeBracket(r, grid(i + 1), grid(i), a, v2);
            end
            if ok
                iso = spec.isochore(D);
                [done, st] = guardedState(spec, iso, D, isochoreT(spec, iso, k1, v1, 1e-6));
                if done, return, end
            end
        end
    end
    % The nested pressure solve follows the same states on a coarser grid, so it
    % would only take longer to reach the same answer.
    raiseNoState(spec, k1, v1, k2, v2);
end

function [ok, x] = splitBracket(r, a, ra, b, rb, target)
% Root between two finite points of opposite sign.  The two-phase region can lie
% between them, in which case the root is beside one of its edges.
    if ra == 0, ok = true; x = a; return, end
    if rb == 0, ok = true; x = b; return, end
    [ok, x] = bracketedRoot(r, [a, b], [ra, rb], target);
    lo = a;  hi = b;
    while ~ok && hi - lo > 1e-9 * hi
        m = 0.5 * (lo + hi);  rm = r(m);
        if ~isfinite(rm)
            [ok, x] = nanEdgeBracket(r, m, lo, ra, target);
            if ~ok, [ok, x] = nanEdgeBracket(r, m, hi, rb, target); end
            return
        elseif rm * ra > 0
            lo = m;  ra = rm;
        else
            hi = m;  rb = rm;
        end
    end
end

function rval = isochoreResidual(spec, D, innerKey, innerVal, matchKey, matchVal)
    rval = NaN;
    iso  = spec.isochore(D);
    if isempty(iso), return, end
    T = isochoreT(spec, iso, innerKey, innerVal, 1e-9);
    if isfinite(T)
        x = propFromState(spec, matchKey, iso.evalT(T));
        if isfinite(x), rval = x - matchVal; end
    end
end

function T = isochoreT(spec, iso, key, val, tol)
% Temperature at which key==val along an isochore; NaN if there is none in the
% single-phase range.  Values within a relative temperature tol of an end of the
% range (saturated states, or states on a temperature limit, after round-off)
% resolve to that end.  Use a tight tol inside a scan over density, so that the
% residual stays continuous up to the end of the range.
    lo = iso.TLo;  hi = spec.TBounds(2);
    if key == "T"
        T = val;
        if T < lo && T >= lo * (1 - tol), T = lo; end
        if T < lo || T > hi, T = NaN; end
        return
    end
    g   = @(T) propFromState(spec, key, iso.evalT(T)) - val;
    T   = NaN;
    glo = g(lo);  ghi = g(hi);
    if glo < 0 && ghi > 0
        T = fzero(g, [lo, hi]);
    elseif glo >= 0 && g(lo * (1 - tol)) <= 0
        T = lo;
    elseif ghi <= 0 && g(hi * (1 + tol)) >= 0
        T = hi;
    end
end

function [ok, st] = guardedState(spec, iso, D, T)
% State at (T,D), provided that forwardTP supports it (envelope, solid region,
% near-critical band).
    ok = false;  st = struct();
    if ~isfinite(T), return, end
    st = iso.evalT(T);
    P  = max(st.P, iso.PLo);
    Pmax = spec.PBounds(2);
    if P > Pmax && P <= Pmax * (1 + 1e-6), P = Pmax; end    % round-off
    try
        spec.forwardTP(T, P);
    catch
        return
    end
    st.T = T;  st.P = P;  st.D = D;  st.Q = NaN;
    ok = true;
end

% =========================================================================
% Two-unknown (2-D) inversion — nested 1-D solve, outer variable P
% =========================================================================
function st = solveTwoUnknown(spec, k1, v1, k2, v2)
    % Try (inner=k1, match=k2); if that ordering fails to bracket, swap roles.
    try
        st = solve2D(spec, k1, v1, k2, v2);
    catch err1
        if err1.identifier ~= "ThermoPropsMAT:OutOfRange"
            rethrow(err1)
        end
        st = solve2D(spec, k2, v2, k1, v1);   % may itself raise OutOfRange
    end
end

function st = solve2D(spec, innerKey, innerVal, matchKey, matchVal)
% Outer 1-D solve in P: for each trial P, recover the state from the inner
% anchored solve (P, innerKey) and drive matchKey to its target.
    r     = @(P) residual2D(spec, P, innerKey, innerVal, matchKey, matchVal);
    grid  = logspace(log10(spec.PBounds(1)), log10(spec.PBounds(2)), 32);
    grid([1, end]) = spec.PBounds;            % logspace can overshoot the limit
    vals  = arrayfun(r, grid);
    for i = 1:numel(grid) - 1
        a = vals(i);  b = vals(i + 1);
        if isfinite(a) && a == 0
            st = solveAnchored(spec, "P", grid(i), innerKey, innerVal);
            return
        end
        if isfinite(a) && isfinite(b) && a * b < 0
            [ok, Pstar] = bracketedRoot(r, [grid(i), grid(i + 1)], [a, b], matchVal);
            if ok
                st = solveAnchored(spec, "P", Pstar, innerKey, innerVal);
                return
            end
        end
    end
    % Second pass: a root can sit between a finite point and a neighbour with no
    % single-phase state (typically just above the dome, near the critical
    % point).  Refine toward that boundary.
    for i = 1:numel(grid) - 1
        a = vals(i);  b = vals(i + 1);
        ok = false;
        if isfinite(b) && ~isfinite(a)
            [ok, Pstar] = nanEdgeBracket(r, grid(i), grid(i + 1), b, matchVal);
        elseif isfinite(a) && ~isfinite(b)
            [ok, Pstar] = nanEdgeBracket(r, grid(i + 1), grid(i), a, matchVal);
        end
        if ok
            st = solveAnchored(spec, "P", Pstar, innerKey, innerVal);
            return
        end
    end
    error("ThermoPropsMAT:OutOfRange", ...
        "%s: no unique state found for the two-unknown pair (%s,%s) in the " + ...
        "implemented domain.\n  The inputs may be inconsistent, degenerate " + ...
        "(near-collinear), or near the critical region.", ...
        spec.name, innerKey, matchKey);
end

function rval = residual2D(spec, P, innerKey, innerVal, matchKey, matchVal)
    try
        st = solveAnchored(spec, "P", P, innerKey, innerVal);
        x  = propFromState(spec, matchKey, st);
        if isfinite(x), rval = x - matchVal; else, rval = NaN; end
    catch
        rval = NaN;
    end
end
