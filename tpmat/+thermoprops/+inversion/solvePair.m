function value = solvePair(spec, outputKey, key1, value1, key2, value2)
% thermoprops.inversion.solvePair  Fluid-agnostic input-pair inversion (TASK-011).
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
%   machinery proven inside Water/IF97 (TASK-006) so that no per-fluid module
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
%
%   Contract (mirrors docs/API_AND_UNITS.md sec. 4c/4d, single-phase scope)
%   ----------------------------------------------------------------------
%   * Single-phase only.  This layer never constructs two-phase mixture
%     states; a constraint value that falls inside the fluid's two-phase
%     region finds no single-phase root and raises ThermoPropsMAT:OutOfRange.
%     (The generic saturation/two-phase handoff is TASK-012 scope.)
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

    if any(k == "P") && any(ismember(k, consts))
        [aVal, cKey, cVal] = pickAnchor(key1, value1, key2, value2, "P");
        st = solveAnchored(spec, "P", aVal, cKey, cVal);
        if ~matchesInput(st, cKey, cVal), raiseNoState(spec, "P", aVal, cKey, cVal); end
    elseif any(k == "T") && any(ismember(k, consts))
        [aVal, cKey, cVal] = pickAnchor(key1, value1, key2, value2, "T");
        st = solveAnchored(spec, "T", aVal, cKey, cVal);
        if ~matchesInput(st, cKey, cVal), raiseNoState(spec, "T", aVal, cKey, cVal); end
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

function ok = matchesInput(st, key, val)
% True when the recovered state reproduces the requested constraint.  fzero can
% also stop on a jump (unresolved phase change, or an excluded band inside the
% bracket), where the state it returns does not satisfy the input; such a state
% must be reported as "no state", not returned.
    ok = abs(st.(char(key)) - val) <= 1e-5 * max(1, abs(val));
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

    [ok, x] = solveIntervals(g, ivals, logScan);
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

function [ok, x] = solveIntervals(g, ivals, logScan)
% Solve g(x)=0 over the first interval that yields a root.  Per interval:
% try the endpoints as a bracket (fast path, valid when the constraint is
% monotonic there); if that fails — non-monotonic constraint, or an endpoint
% in an unsupported region (NaN) — scan a fixed grid and take the FIRST
% adjacent finite sign change.  fzero (base MATLAB, Brent-type) stays within
% the handed bracket.
    nScan = 24;
    ok = false;  x = NaN;
    for i = 1:numel(ivals)
        a = ivals{i}(1);  b = ivals{i}(2);
        if ~(a < b), continue, end

        ga = g(a);  gb = g(b);
        if isfinite(ga) && ga == 0, ok = true; x = a; return, end
        if isfinite(gb) && gb == 0, ok = true; x = b; return, end
        if isfinite(ga) && isfinite(gb) && ga * gb < 0
            x = fzero(g, [a, b]);
            ok = true;
            return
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
        vals = arrayfun(g, grid);
        for j = 1:nScan - 1
            va = vals(j);  vb = vals(j + 1);
            if isfinite(va) && va == 0, ok = true; x = grid(j); return, end
            if isfinite(va) && isfinite(vb) && va * vb < 0
                x = fzero(g, [grid(j), grid(j + 1)]);
                ok = true;
                return
            end
            if isfinite(vb) && ~isfinite(va)
                [ok, x] = nanEdgeBracket(g, grid(j), grid(j + 1), vb);
                if ok, return, end
            elseif isfinite(va) && ~isfinite(vb)
                [ok, x] = nanEdgeBracket(g, grid(j + 1), grid(j), va);
                if ok, return, end
            end
        end
    end
end

function [ok, x] = nanEdgeBracket(g, xNaN, xFin, gFin)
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
            x = fzero(g, sort([m, hi]));
            ok = true;
            return
        else
            hi = m;  ghi = gm;               % same sign: move toward boundary
        end
        if abs(hi - lo) <= 1e-9 * max(1, abs(xFin)), break, end
    end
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
    vals  = arrayfun(r, grid);
    for i = 1:numel(grid) - 1
        a = vals(i);  b = vals(i + 1);
        if isfinite(a) && a == 0
            st = solveAnchored(spec, "P", grid(i), innerKey, innerVal);
            return
        end
        if isfinite(a) && isfinite(b) && a * b < 0
            Pstar = fzero(r, [grid(i), grid(i + 1)]);
            st = solveAnchored(spec, "P", Pstar, innerKey, innerVal);
            if matchesInput(st, innerKey, innerVal) && matchesInput(st, matchKey, matchVal)
                return
            end
        end
    end
    % Second pass: a root can sit between a finite point and a neighbour with no
    % single-phase state (typically just above the dome, near the critical
    % point).  Refine toward that boundary.
    for i = 1:numel(grid) - 1
        a = vals(i);  b = vals(i + 1);
        if isfinite(b) && ~isfinite(a)
            [ok, Pstar] = nanEdgeBracket(r, grid(i), grid(i + 1), b);
        elseif isfinite(a) && ~isfinite(b)
            [ok, Pstar] = nanEdgeBracket(r, grid(i + 1), grid(i), a);
        else
            ok = false;
        end
        if ok
            st = solveAnchored(spec, "P", Pstar, innerKey, innerVal);
            if matchesInput(st, innerKey, innerVal) && matchesInput(st, matchKey, matchVal)
                return
            end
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
