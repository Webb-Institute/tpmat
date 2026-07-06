function S = FluidState(inputKey1, inputValue1, inputKey2, inputValue2, fluidName, unitSystem)
% FluidState  Resolve a full thermodynamic state from two independent inputs.
%
%   S = FluidState(inputKey1, inputValue1, inputKey2, inputValue2, fluidName)
%   S = FluidState(inputKey1, inputValue1, inputKey2, inputValue2, fluidName, unitSystem)
%
%   Returns a plain struct holding every supported property at a single state
%   point, so a caller can read many properties from one call instead of issuing
%   one FluidProps call per property. The last six arguments here occupy the same
%   positions as the last six arguments of FluidProps — drop FluidProps's leading
%   outputKey to get a FluidState call.
%
%   Arguments
%     inputKey1    First input property key.   String or char, e.g. "T".
%     inputValue1  First input value (scalar). Finite scalar double.
%     inputKey2    Second input property key.  String or char, e.g. "P".
%     inputValue2  Second input value (scalar).Finite scalar double.
%     fluidName    Fluid identifier.           String or char, e.g. "Water".
%     unitSystem   Unit system for this call (optional). "SI" (default) or "US".
%                  Same per-call mechanism as FluidProps (TASK-036): inputs are
%                  read in, and outputs returned in, the selected unit system.
%
%   Returns
%     S  struct with fields T, P, D, H, S, U, C, Q in the selected unit system.
%        A field is NaN where the property is undefined for the resolved state —
%        e.g. C (cp) and Q on the two-phase dome, or Q for a pseudo-pure fluid
%        (Air) that has no single vapor quality.
%
%   Behaviour and errors
%     Each field is resolved through FluidProps with the same inputs, so the
%     values and the unit conversion are identical to the corresponding individual
%     FluidProps calls. Genuine input problems raise the same identifiers as
%     FluidProps (ThermoPropsMAT:InvalidPropertyKey, InvalidInputValue,
%     InvalidUnitSystem, UnsupportedFluid, UnsupportedInputPair, OutOfRange,
%     NoImplementedModel) — only a property that is undefined for the resolved
%     phase/fluid is reported as NaN rather than raised.
%
%   Performance
%     For a (T,P) input on a fluid that exposes a single-phase struct evaluator
%     (the Helmholtz framework fluids — Nitrogen, CO2, Ammonia, Propane,
%     Isobutane), FluidState resolves every field from ONE density solve via the
%     registry's singlePhaseStateFn (thermoprops.fluids.singlePhaseForward,
%     TASK-032). All other input pairs, and fluids without a fast evaluator
%     (Water/IF97, pseudo-pure Air), fall back to per-field FluidProps calls.
%     Both paths return identical values and the same error identifiers.
%
%   Examples (require a fluid model)
%     S = FluidState("T", 500, "P", 1e6, "Water");          % S.H, S.S, S.D, ...
%     S = FluidState("P", 145, "T", 900, "Water", "US");  % USCS in/out
%
%   See also FluidProps, PropsConfig

    arguments
        inputKey1   (1,1) string
        inputValue1 (1,1) double
        inputKey2   (1,1) string
        inputValue2 (1,1) double
        fluidName   (1,1) string
        unitSystem  (1,1) string = "SI"
    end

    % Fast single-pass path: a (T,P) input on a fluid that exposes a single-phase
    % struct evaluator resolves every field from one density solve (TASK-032).
    % Returns [] when the input/fluid is not eligible, so the fallback below runs.
    fast = trySinglePhaseFast(inputKey1, inputValue1, inputKey2, inputValue2, ...
                              fluidName, unitSystem);
    if ~isempty(fast)
        S = fast;
        return
    end

    % Fallback: resolve each field with an individual FluidProps call.
    % T,P,D,H,S,U are defined for any supported single- or two-phase state, so T
    % (evaluated first) validates the input pair: a genuinely unsupported pair or
    % out-of-range/invalid input raises here exactly as FluidProps would. Only the
    % two "optional" fields can be legitimately undefined and become NaN: C (cp,
    % undefined on the two-phase dome) and Q (undefined for pseudo-pure fluids; a
    % single-phase Q already returns NaN without error).
    fields      = ["T", "P", "D", "H", "S", "U", "C", "Q"];
    optional    = ["C", "Q"];
    undefinedIds = ["ThermoPropsMAT:NoImplementedModel", ...
                    "ThermoPropsMAT:UnsupportedInputPair"];

    S = struct();
    for f = fields
        try
            S.(f) = FluidProps(f, inputKey1, inputValue1, ...
                               inputKey2, inputValue2, fluidName, unitSystem);
        catch ME
            if ismember(f, optional) && ismember(string(ME.identifier), undefinedIds)
                S.(f) = NaN;
            else
                rethrow(ME);
            end
        end
    end
end

% =========================================================================
% Fast single-pass (T,P) resolution via the registry's singlePhaseStateFn.
% Returns [] (not an error) when the input pair or fluid is not eligible, so
% the caller falls back to the per-field FluidProps path.  When eligible it
% enforces the SAME validation as FluidProps (key validity, finiteness, unit
% system) so error identifiers match, then converts inputs to SI, evaluates the
% full state once, and converts the outputs back to the selected unit system.
% =========================================================================
function S = trySinglePhaseFast(k1, v1, k2, v2, fluidName, unitSystem)
    S = [];

    % Eligible only for a canonical (T,P) pair.
    defs = thermoprops.unitDefinitions();
    c1 = canonOrEmpty(defs, k1);
    c2 = canonOrEmpty(defs, k2);
    if c1 == "" || c2 == "" || ~isequal(sort([c1, c2]), ["P", "T"])
        return
    end

    % Eligible only for a registered fluid that exposes a single-phase evaluator.
    entry = findFluidEntry(fluidName);
    if isempty(entry) || ~isfield(entry, "singlePhaseStateFn") || ...
            isempty(entry.singlePhaseStateFn)
        return
    end

    % Eligible: enforce FluidProps-equivalent validation so errors match exactly.
    if ~ismember(unitSystem, ["SI", "US"])
        error("ThermoPropsMAT:InvalidUnitSystem", ...
            "Unit system ""%s"" is not supported.\n" + ...
            "  Supported unit systems: SI, US\n" + ...
            "  Omit the trailing argument for SI, or pass ""SI"" / ""US"".", ...
            unitSystem);
    end
    % Reuse the shared validator (key validity, finiteness, equal length, fluid
    % non-empty); a dummy output key "T" is always valid.
    thermoprops.validateQuery("T", k1, v1, k2, v2, fluidName);

    % Assign the anchor values and convert to SI.
    if c1 == "T", T_user = v1; P_user = v2; else, T_user = v2; P_user = v1; end
    T_SI = thermoprops.convertInputsToSI("T", T_user, unitSystem);
    P_SI = thermoprops.convertInputsToSI("P", P_user, unitSystem);

    % One density solve for the full single-phase state (may raise OutOfRange,
    % matching the FluidProps (T,P) path).
    st = entry.singlePhaseStateFn(T_SI, P_SI);

    % Convert each output back to the selected unit system; Q is single-phase NaN.
    for f = ["T", "P", "D", "H", "S", "U", "C"]
        S.(char(f)) = thermoprops.convertOutputFromSI(f, st.(char(f)), unitSystem);
    end
    S.Q = NaN;
end

function c = canonOrEmpty(defs, key)
    u = upper(key);
    if isfield(defs.canonical, u)
        c = string(defs.canonical.(u));
    else
        c = "";
    end
end

function entry = findFluidEntry(fluidName)
    entry = [];
    registry = thermoprops.fluidRegistry();
    nf = upper(fluidName);
    for i = 1:numel(registry)
        if any(upper(registry(i).aliases) == nf)
            entry = registry(i);
            return
        end
    end
end
