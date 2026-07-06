function st = singlePhaseForward(data, T_K, P_Pa)
% thermoprops.fluids.singlePhaseForward  Single-phase (T,P) forward evaluation.
%
%   st = thermoprops.fluids.singlePhaseForward(data, T_K, P_Pa)
%
%   The single-phase forward map for the multiparameter Helmholtz framework
%   fluids: at a known (T, P) it solves density once and returns the full SI
%   mass-basis property struct. It applies only the per-state guards (validity
%   envelope, near-critical exclusion band if declared, and melting line if
%   declared) and then evaluates the equation of state — it deliberately SKIPS
%   phase detection, the Maxwell saturation solve, two-phase mixing, and the
%   inversion layer. Because (T, P) cannot describe a two-phase pure-fluid state,
%   the density solve returns a single root and the result is always single phase.
%
%   This is the fast forward kernel shared by frameworkFluid (its (T,P) branch
%   and the forward evaluator the inversion layer inverts). It is also the
%   intended single-pass helper for callers that already hold a resolved (T,P)
%   (e.g. FluidState, TASK-031; a vectorized (T,P) loop, TASK-030), letting them
%   avoid the full driver's saturation/inversion overhead. It is package-internal
%   (no public API change).
%
%   Arguments (all SI)
%     data   fluid coefficient/validity struct (e.g. thermoprops.fluids.nitrogenData())
%     T_K    temperature, K
%     P_Pa   absolute pressure, Pa
%
%   Returns
%     st  struct with SI mass-basis fields T, P, D, H, S, U, C, plus Q = NaN and
%         phase = "single-phase". The reported P is the requested P_Pa.
%
%   Errors thrown
%     ThermoPropsMAT:OutOfRange  – T or P outside the validity envelope, inside a
%                                  declared near-critical band, or above the
%                                  melting line (solid region)
%
%   See also thermoprops.fluids.frameworkFluid,
%            thermoprops.helmholtz.densityTPsat, thermoprops.helmholtz.propsTRho

    T = T_K;
    P = P_Pa;

    % --- Validity envelope ---------------------------------------------------
    if T < data.Tmin_K || T > data.Tmax_K
        error("ThermoPropsMAT:OutOfRange", ...
            "%s: T = %.6g K is outside the implemented range " + ...
            "%.6g K <= T <= %.6g K.", data.name, T, data.Tmin_K, data.Tmax_K);
    end
    if P <= 0 || P > data.Pmax_Pa
        error("ThermoPropsMAT:OutOfRange", ...
            "%s: P = %.6g Pa is outside the implemented range " + ...
            "0 < P <= %.6g Pa.", data.name, P, data.Pmax_Pa);
    end

    % --- Near-critical exclusion band (fluids that declare one) --------------
    checkCriticalBand(data, T, P);

    % --- Melting-line guard (fluids that declare a melting line) ------------
    if isfield(data, "melt")
        pMelt = meltingPressure(data, T);
        if isfinite(pMelt) && P > pMelt
            error("ThermoPropsMAT:OutOfRange", ...
                "%s: T = %.6g K, P = %.6g Pa lies above the melting line\n" + ...
                "  (p_melt = %.6g Pa at this temperature).\n" + ...
                "  Solid-region states are not supported.", data.name, T, P, pMelt);
        end
    end

    % --- Single density solve + EOS property evaluation ---------------------
    rhoMol = thermoprops.helmholtz.densityTPsat(data, T, P);
    props  = thermoprops.helmholtz.propsTRho(data, T, rhoMol);
    props.P = P;                              % report requested P (residual ~1e-12)

    props.Q = NaN;                            % single-phase: quality undefined
    props.phase = "single-phase";
    st = props;
end

% =========================================================================
% Melting/sublimation pressure, dispatched on the declarative melt.type.
% (Mirrors frameworkFluid's meltingPressure; see its header for the forms.)
% =========================================================================
function pMelt = meltingPressure(data, T)
    m = data.melt;
    switch m.type
        case "polynomial_in_Tr"
            pMelt = m.p0_Pa * (1 + m.coeff * ((T / m.T0_K)^m.exponent - 1));
        case "polynomial_in_Theta"
            if T < m.T0_K
                pMelt = NaN;
                return
            end
            theta = T / m.T0_K - 1;
            s = 0.0;
            for i = 1:numel(m.a)
                s = s + m.a(i) * theta^m.t(i);
            end
            pMelt = m.p0_Pa * (1 + s);
        otherwise
            error("ThermoPropsMAT:NoImplementedModel", ...
                "%s: melting-line type ""%s"" is not implemented.", data.name, m.type);
    end
end

% Raise OutOfRange if (T,P) lies inside a declared near-critical exclusion band.
% No-op for fluids without a criticalBand field.  (Mirrors frameworkFluid's copy,
% which also guards the saturation path.)
function checkCriticalBand(data, T, P)
    if ~isfield(data, "criticalBand"), return, end
    b = data.criticalBand;
    if T >= b.T_K_lo && T <= b.T_K_hi && P >= b.P_Pa_lo && P <= b.P_Pa_hi
        error("ThermoPropsMAT:OutOfRange", ...
            "%s: T = %.6g K, P = %.6g Pa is inside the near-critical\n" + ...
            "  exclusion band (%.5g-%.5g K and %.5g-%.5g Pa).  The omitted\n" + ...
            "  nonanalytic critical-region terms make results here not guaranteed\n" + ...
            "  within 1%% of CoolProp.  Query a state outside this band.", ...
            data.name, T, P, b.T_K_lo, b.T_K_hi, b.P_Pa_lo, b.P_Pa_hi);
    end
end
