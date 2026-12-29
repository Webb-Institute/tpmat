function value = frameworkFluid(dataFn, outputKey, inputKey1, inputValue1, inputKey2, inputValue2)
% thermoprops.fluids.frameworkFluid  Shared full-dome pure-fluid driver (SI in/out).
%
%   value = thermoprops.fluids.frameworkFluid(dataFn, outputKey, ...
%               inputKey1, inputValue1, inputKey2, inputValue2)
%
%   Common evaluation logic for the multiparameter Helmholtz "full-dome"
%   framework fluids (a true pure-component saturation line, so vapor quality
%   and two-phase mixtures are defined).  It holds the dispatch, saturation /
%   two-phase, anchored and two-unknown inversion, output extraction, and guard
%   logic that was previously copy-pasted in each fluid wrapper (Nitrogen.m,
%   CarbonDioxide.m).  Each fluid becomes a thin wrapper that passes its data
%   function handle; all fluid-specific behaviour is declared as data fields.
%
%   dataFn is a handle returning the fluid's coefficient/validity data struct
%   (e.g. @thermoprops.fluids.nitrogenData).  All numeric inputs and the return
%   value are SI; no unit-system logic lives here (PropsSI handles USCS<->SI).
%
%   Data fields consumed (in addition to the EOS fields read by the engine)
%   ----------------------------------------------------------------------
%     name        – fluid display name used in diagnostics
%     Tmin_K, Tmax_K, Pmax_Pa – validity envelope
%     Tc_K, pc_Pa, pTriple_Pa – critical point and triple-point pressure
%     melt        – melting/sublimation-line descriptor (see meltingPressure):
%                     melt.type = "polynomial_in_Tr"     (fields T0_K,p0_Pa,coeff,exponent)
%                     melt.type = "polynomial_in_Theta"  (fields T0_K,p0_Pa,a,t)
%     criticalBand (OPTIONAL) – near-critical exclusion rectangle with fields
%                   T_K_lo,T_K_hi,P_Pa_lo,P_Pa_hi.  Present only for fluids that
%                   exclude a sliver around the critical point (CO2).
%                   When absent, the band guard is a no-op (Nitrogen).
%
%   Supported input pairs (either key order)
%     (T, P)                  single-phase forward evaluation
%     (P, Q), (T, Q)          saturation / two-phase mixture (0 <= Q <= 1)
%     (P, X), (T, X)          anchored 1-D inversion, X in {D,H,S,U}, with
%                             automatic two-phase handoff (P-anchor)
%     (X1, X2)                two-unknown inversion, both in {D,H,S,U}
%                             (single-phase scope)
%
%   Supported output keys (canonical, after alias resolution)
%     D, H, S, U, C, Q   (T and P returned as trivial pass-through)
%     C (cp) is undefined on the two-phase dome -> ThermoPropsMAT:NoImplementedModel.
%     Q from a single-phase anchored/(T,P) state is NaN.
%
%   Errors thrown
%     ThermoPropsMAT:UnsupportedInputPair  – unsupported pair
%     ThermoPropsMAT:OutOfRange            – outside envelope, solid region,
%                                            near-critical band (if any),
%                                            saturation outside the dome, or no
%                                            state matches the inversion inputs
%     ThermoPropsMAT:NoImplementedModel    – cp (C) requested on the dome
%
%   See also thermoprops.fluids.Nitrogen, thermoprops.fluids.CarbonDioxide,
%            thermoprops.helmholtz.saturationT, thermoprops.helmholtz.densityTPsat,
%            thermoprops.inversion.solvePair

    data = dataFn();
    name = data.name;

    out = canonicalKey(outputKey);
    k1  = canonicalKey(inputKey1);
    k2  = canonicalKey(inputKey2);

    keys   = sort([k1, k2]);
    consts = ["D", "H", "S", "U"];

    % --- (T,Q) / (P,Q): saturation and two-phase mixtures -------------------
    if isequal(keys, sort(["T", "Q"])) || isequal(keys, sort(["P", "Q"]))
        [anchorKey, anchorVal, Q] = pickQ(k1, inputValue1, k2, inputValue2);
        st = saturationState(data, anchorKey, anchorVal, Q);
        value = stateOutput(st, out, name);
        return
    end

    % --- (T,P): single-phase forward ----------------------------------------
    if isequal(keys, sort(["T", "P"]))
        if k1 == "T", T = inputValue1; P = inputValue2; else, T = inputValue2; P = inputValue1; end
        st = thermoprops.fluids.singlePhaseForward(data, T, P);  % full state, Q=NaN
        value = stateOutput(st, out, name);
        return
    end

    % --- Anchored pairs: (T or P) + one constraint in {D,H,S,U} --------------
    if (any(keys == "T") || any(keys == "P")) && any(ismember(keys, consts))
        [anchorKey, anchorVal, consKey, consVal] = pickAnchor(k1, inputValue1, k2, inputValue2);
        % Two-phase handoff applies only for the P-anchor: at fixed P the dome
        % is a clean gap in the constraint, so a constraint inside [c_f, c_g] is
        % unambiguously two-phase.  At fixed T the compressed liquid overlaps
        % the dome in H/U (liquid H rises above h_f with pressure), so (T,X) is
        % resolved to the single-phase liquid branch first (docs §4c); genuine
        % two-phase (T,X) states are reached via explicit (T,Q).
        inDome = false;  Tsat = NaN;  sat = struct();
        if anchorKey == "P"
            [inDome, Tsat, sat] = domeCheck(data, anchorKey, anchorVal, consKey, consVal);
        end
        if inDome
            Q  = qualityFromConstraint(data, Tsat, sat, consKey, consVal);
            st = mixtureState(data, Tsat, sat, Q);
            value = stateOutput(st, out, name);
        else
            % Single-phase: fluid-agnostic 1-D solve over the forward model.
            spec  = inversionSpec(data);
            value = thermoprops.inversion.solvePair(spec, out, ...
                        k1, inputValue1, k2, inputValue2);
        end
        return
    end

    % --- Two-unknown pairs: both in {D,H,S,U} (single-phase) ----------------
    if all(ismember(keys, consts)) && keys(1) ~= keys(2)
        spec  = inversionSpec(data);
        value = thermoprops.inversion.solvePair(spec, out, ...
                    k1, inputValue1, k2, inputValue2);
        return
    end

    error("ThermoPropsMAT:UnsupportedInputPair", ...
        "%s does not support the input pair (%s, %s).\n" + ...
        "  Supported: (T,P); (P,Q)/(T,Q); one anchor (T or P) plus a\n" + ...
        "  constraint in {D,H,S,U}; and two distinct constraints from {D,H,S,U}.", ...
        name, k1, k2);
end

% =========================================================================
% Single-phase forward evaluation at (T,P) lives in the package helper
% thermoprops.fluids.singlePhaseForward: the single source of truth
% the inversion layer inverts and the (T,P) branch evaluates.  It applies the
% envelope/band/melting guards and solves density once.
% =========================================================================

% Raise OutOfRange if (T,P) lies inside a declared near-critical exclusion band.
% No-op for fluids without a criticalBand field.
function checkCriticalBand(data, T, P)
    if ~isfield(data, "criticalBand"), return, end
    b = data.criticalBand;
    if T >= b.T_K_lo && T <= b.T_K_hi && P >= b.P_Pa_lo && P <= b.P_Pa_hi
        error("ThermoPropsMAT:OutOfRange", ...
            "%s: T = %.6g K, P = %.6g Pa is inside the near-critical\n" + ...
            "  exclusion band (%.7g-%.7g K and %.7g-%.7g Pa), where cp diverges\n" + ...
            "  and results are not reliable.  Query a state outside this band.", ...
            data.name, T, P, b.T_K_lo, b.T_K_hi, b.P_Pa_lo, b.P_Pa_hi);
    end
end

% =========================================================================
% Saturation / two-phase mixture state from (T,Q) or (P,Q).
% =========================================================================
function st = saturationState(data, anchorKey, anchorVal, Q)
    if ~isfinite(Q) || Q < 0 || Q > 1
        error("ThermoPropsMAT:OutOfRange", ...
            "%s: vapor quality Q = %.6g is outside [0, 1].", data.name, Q);
    end
    if anchorKey == "T"
        Tsat = anchorVal;
        if Tsat < data.Tmin_K || Tsat >= data.Tc_K
            error("ThermoPropsMAT:OutOfRange", ...
                "%s: saturation T = %.6g K is outside the saturation " + ...
                "range %.6g K <= T < Tc = %.6g K.", data.name, Tsat, data.Tmin_K, data.Tc_K);
        end
        sat = thermoprops.helmholtz.saturationT(data, Tsat);
    else  % anchorKey == "P"
        Tsat = saturationP(data, anchorVal);
        sat  = thermoprops.helmholtz.saturationT(data, Tsat);
    end
    % Reject saturation states inside the near-critical band (top of the dome);
    % no-op when no band is declared.
    checkCriticalBand(data, Tsat, sat.psat_Pa);
    st = mixtureState(data, Tsat, sat, Q);
end

function st = mixtureState(data, Tsat, sat, Q)
    pL = thermoprops.helmholtz.propsTRho(data, Tsat, sat.rhoLiq_molm3);
    pV = thermoprops.helmholtz.propsTRho(data, Tsat, sat.rhoVap_molm3);
    vL = 1 / pL.D;  vV = 1 / pV.D;            % specific volumes (mass basis)
    v  = (1 - Q) * vL + Q * vV;
    st.T = Tsat;
    st.P = sat.psat_Pa;
    st.D = 1 / v;
    st.H = (1 - Q) * pL.H + Q * pV.H;
    st.S = (1 - Q) * pL.S + Q * pV.S;
    st.U = (1 - Q) * pL.U + Q * pV.U;
    st.Q = Q;
    st.phase = "two-phase";                   % cp undefined here
end

% Invert psat(T) = P for Tsat over the saturation curve.
function Tsat = saturationP(data, P)
    if P >= data.pc_Pa
        error("ThermoPropsMAT:OutOfRange", ...
            "%s: saturation P = %.6g Pa is at or above the critical " + ...
            "pressure pc = %.6g Pa; no two-phase state exists.", data.name, P, data.pc_Pa);
    end
    pTriple = data.pTriple_Pa;
    if P < 0.999 * pTriple
        error("ThermoPropsMAT:OutOfRange", ...
            "%s: saturation P = %.6g Pa is below the triple-point " + ...
            "pressure %.6g Pa; no liquid-vapor saturation exists.", data.name, P, pTriple);
    end
    g = @(T) thermoprops.helmholtz.saturationT(data, T).psat_Pa - P;
    lo = data.Tmin_K;
    hi = data.Tc_K - 1e-4;
    if g(hi) < 0
        % psat(hi) < P < pc: no bracket, so report it instead of letting fzero
        % raise its own identifier.
        error("ThermoPropsMAT:OutOfRange", ...
            "%s: saturation P = %.8g Pa is too close to the critical " + ...
            "pressure pc = %.8g Pa to resolve Tsat.", data.name, P, data.pc_Pa);
    end
    Tsat = fzero(g, [lo, hi]);
end

% =========================================================================
% Two-phase handoff: does the (anchor, constraint) point fall inside the dome?
% Returns the saturation data at the anchor for reuse.  Near the critical point
% (where the saturation solve cannot separate the density roots, or inside a
% declared near-critical band) it returns inDome=false so the single-phase
% inversion handles the state.
% =========================================================================
function [inDome, Tsat, sat] = domeCheck(data, anchorKey, anchorVal, consKey, consVal)
    inDome = false;  Tsat = NaN;  sat = struct();
    try
        if anchorKey == "T"
            T = anchorVal;
            if T < data.Tmin_K || T >= data.Tc_K, return, end
            Tsat = T;
            sat  = thermoprops.helmholtz.saturationT(data, T);
        else  % anchorKey == "P"
            P = anchorVal;
            if P >= data.pc_Pa || P < 0.999 * data.pTriple_Pa, return, end
            Tsat = saturationP(data, P);
            sat  = thermoprops.helmholtz.saturationT(data, Tsat);
        end
        % Inside a declared near-critical band the state is not evaluated;
        % defer to the single-phase path (which raises OutOfRange via forwardTP).
        if isfield(data, "criticalBand")
            b = data.criticalBand;
            if Tsat >= b.T_K_lo && Tsat <= b.T_K_hi && ...
               sat.psat_Pa >= b.P_Pa_lo && sat.psat_Pa <= b.P_Pa_hi
                inDome = false;  return
            end
        end
        pL = thermoprops.helmholtz.propsTRho(data, Tsat, sat.rhoLiq_molm3);
        pV = thermoprops.helmholtz.propsTRho(data, Tsat, sat.rhoVap_molm3);
        [cLo, cHi] = constraintBand(consKey, pL, pV);
        if consVal >= cLo && consVal <= cHi
            inDome = true;
        end
    catch
        inDome = false;                       % near-critical: defer to single-phase
    end
end

function [cLo, cHi] = constraintBand(consKey, pL, pV)
    vL = pL.(char(consKey));
    vV = pV.(char(consKey));
    cLo = min(vL, vV);
    cHi = max(vL, vV);
end

function Q = qualityFromConstraint(data, Tsat, sat, consKey, consVal)
    pL = thermoprops.helmholtz.propsTRho(data, Tsat, sat.rhoLiq_molm3);
    pV = thermoprops.helmholtz.propsTRho(data, Tsat, sat.rhoVap_molm3);
    if consKey == "D"
        % Density is not linear in Q; specific volume is.
        v  = 1 / consVal;  vL = 1 / pL.D;  vV = 1 / pV.D;
        Q  = (v - vL) / (vV - vL);
    else
        cL = pL.(char(consKey));  cV = pV.(char(consKey));
        Q  = (consVal - cL) / (cV - cL);
    end
    Q = min(max(Q, 0), 1);
end

% =========================================================================
% Inversion-layer spec (single-phase branches; two-phase handled above).
% =========================================================================
function spec = inversionSpec(data)
    spec.name      = data.name;
    spec.forwardTP = @(T, P) thermoprops.fluids.singlePhaseForward(data, T, P);
    spec.TBounds   = [data.Tmin_K, data.Tmax_K];
    spec.PBounds   = [1e-1, data.Pmax_Pa];
    spec.phaseSplit = @(fixedKey, fixedVal) phaseSplit(data, fixedKey, fixedVal);
    dome = saturationTop(data);
    spec.isochore = @(D) isochore(data, dome, D);
    spec.DGrid    = @() densityGrid(data, dome, spec.PBounds(1));
end

function dome = saturationTop(data)
% Saturation states at the two ends of the usable saturation curve.  Very close
% to Tc the saturation solve fails or merges the two densities, so step toward
% Tc only while the liquid and vapor densities keep approaching each other.
    dome.bottom = thermoprops.helmholtz.saturationT(data, data.Tmin_K);
    dome.TTop = data.Tmin_K;  dome.top = dome.bottom;
    for dT = [2, 1, 0.5, 0.2, 0.1, 0.01, 0.001]
        try
            sat = thermoprops.helmholtz.saturationT(data, data.Tc_K - dT);
        catch
            break
        end
        if sat.rhoLiq_molm3 >= dome.top.rhoLiq_molm3 || ...
           sat.rhoVap_molm3 <= dome.top.rhoVap_molm3 || ...
           sat.rhoLiq_molm3 < 1.001 * sat.rhoVap_molm3
            break
        end
        dome.TTop = data.Tc_K - dT;  dome.top = sat;
    end
end

function iso = isochore(data, dome, D)
% States at fixed density D for thermoprops.inversion.solvePair: single phase
% from the saturation temperature of D upward.
    rho = D / data.M_kgmol;
    iso = [];
    if rho > data.rhoMax_molm3, return, end
    iso.evalT = @(T) thermoprops.helmholtz.propsTRho(data, T, rho);
    iso.TLo   = data.Tmin_K;
    iso.PLo   = 0;
    if rho >= dome.bottom.rhoLiq_molm3 || rho <= dome.bottom.rhoVap_molm3
        return                                % never two-phase above Tmin
    elseif rho > dome.top.rhoLiq_molm3
        side = "rhoLiq_molm3";
    elseif rho < dome.top.rhoVap_molm3
        side = "rhoVap_molm3";
    else
        iso.TLo = dome.TTop;  iso.PLo = dome.top.psat_Pa;
        return
    end
    % Logarithms keep the vapor side, which spans many decades, well scaled.
    satLog = @(T) log(thermoprops.helmholtz.saturationT(data, T).(side) / rho);
    try
        iso.TLo = fzero(satLog, [data.Tmin_K, dome.TTop]);
        iso.PLo = thermoprops.helmholtz.saturationT(data, iso.TLo).psat_Pa;
    catch
        iso = [];                             % saturation solve failed
    end
end

function grid = densityGrid(data, dome, Pmin)
% Densities to scan: the whole range, plus the saturated densities, so that
% narrow single-phase ranges beside the dome are not stepped over.
    rhoLo = Pmin / (data.R_JmolK * data.Tmax_K);
    rhoHi = data.rhoMax_molm3;
    grid  = [logspace(log10(rhoLo), log10(rhoHi), 40), ...
             linspace(0.05 * rhoHi, rhoHi, 30)];
    for T = linspace(data.Tmin_K, dome.TTop, 30)
        try
            sat  = thermoprops.helmholtz.saturationT(data, T);
            grid = [grid, sat.rhoLiq_molm3, sat.rhoVap_molm3]; %#ok<AGROW>
        catch
        end
    end
    grid = unique(grid) * data.M_kgmol;
end

function s = phaseSplit(data, fixedKey, fixedVal)
% Pure-fluid two-phase locus is a single point in the solved variable: the
% saturation pressure at fixed T, or the saturation temperature at fixed P.
% Returned as a zero-width [lo,hi] gap so solvePair searches the liquid branch
% first (high P at fixed T; low T at fixed P), matching docs §4c.
    s = struct("has", false, "lo", NaN, "hi", NaN);
    try
        if fixedKey == "T"
            T = fixedVal;
            if T >= data.Tmin_K && T < data.Tc_K
                psat = thermoprops.helmholtz.saturationT(data, T).psat_Pa;
                s.lo = psat;  s.hi = psat;  s.has = true;
            end
        else  % fixedKey == "P"
            P = fixedVal;
            if P < data.pc_Pa && P >= 0.999 * data.pTriple_Pa
                Tsat = saturationP(data, P);
                s.lo = Tsat;  s.hi = Tsat;  s.has = true;
            end
        end
    catch
        s.has = false;                        % near-critical: no usable split
    end
end

% =========================================================================
% Output extraction
% =========================================================================
function value = stateOutput(st, out, name)
    if out == "Q"
        if isfield(st, "Q"), value = st.Q; else, value = NaN; end
        return
    end
    if out == "C" && st.phase == "two-phase"
        error("ThermoPropsMAT:NoImplementedModel", ...
            "%s: isobaric specific heat (C) is undefined on the two-phase " + ...
            "dome.\n  Request C for a single-phase state instead.", name);
    end
    if ~isfield(st, char(out))
        error("ThermoPropsMAT:InvalidPropertyKey", ...
            "%s: output key ""%s"" is not available from this state.\n" + ...
            "  Supported outputs: D, H, S, U, C (single-phase), Q, T, P.", name, out);
    end
    value = st.(char(out));
end

% =========================================================================
% Key / pair plumbing
% =========================================================================
function [anchorKey, anchorVal, consKey, consVal] = pickAnchor(k1, v1, k2, v2)
    if k1 == "T" || k1 == "P"
        anchorKey = k1;  anchorVal = v1;  consKey = k2;  consVal = v2;
    else
        anchorKey = k2;  anchorVal = v2;  consKey = k1;  consVal = v1;
    end
end

function [anchorKey, anchorVal, Q] = pickQ(k1, v1, k2, v2)
    if k1 == "Q"
        Q = v1;  anchorKey = k2;  anchorVal = v2;
    else
        Q = v2;  anchorKey = k1;  anchorVal = v1;
    end
end

function key = canonicalKey(userKey)
    defs = thermoprops.unitDefinitions();
    u = upper(userKey);
    if ~isfield(defs.canonical, u)
        error("ThermoPropsMAT:InvalidPropertyKey", ...
            "Unrecognized property key ""%s"".", userKey);
    end
    key = defs.canonical.(u);
end
