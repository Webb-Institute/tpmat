function value = dispatch(outputKey, inputKey1, inputValue1_SI, ...
                          inputKey2, inputValue2_SI, fluidName, cfg)
% thermoprops.dispatch  Route a validated property query to the correct fluid model.
%
%   value = thermoprops.dispatch(outputKey, inputKey1, inputValue1_SI, ...
%                                inputKey2, inputValue2_SI, fluidName, cfg)
%
%   All numeric arguments (inputValue1_SI, inputValue2_SI, returned value) are in
%   SI units.  Unit conversion at the user boundary is the caller's responsibility.
%
%   Arguments
%     outputKey       – canonical or alias output key (string; case-insensitive)
%     inputKey1       – canonical or alias first input key (string; case-insensitive)
%     inputValue1_SI  – first input value in SI (finite scalar double)
%     inputKey2       – canonical or alias second input key (string; case-insensitive)
%     inputValue2_SI  – second input value in SI (finite scalar double)
%     fluidName       – fluid identifier string (case-insensitive)
%     cfg             – configuration struct from thermoprops.getConfig
%
%   Errors thrown
%     ThermoPropsMAT:UnsupportedFluid    – fluidName not found in registry
%     ThermoPropsMAT:NoImplementedModel  – fluid registered; model not yet coded
%
%   Architecture note
%   -----------------
%   This dispatcher does not inspect region structure or equation-of-state internals.
%   Each registered modelFunction is a self-contained SI-in/SI-out callable.
%   When a new fluid is added, no changes to this function are required — only a
%   new registry entry with a populated modelFunction handle.
%
%   Memoization (TASK-034)
%   ----------------------
%   Unless PropsConfig("setCache", false) has been called, identical
%   SI-boundary queries are served from a fixed-capacity LRU cache
%   (thermoprops.cache) instead of being recomputed — useful for iterative
%   scripts that re-evaluate the same state point.  Caching defaults to on
%   (since 2026-06-30; TASK-034 originally shipped it default-off); a disabled
%   cache only costs one (session-cached) getConfig read per call.  The
%   session cache flag is read here rather than in FluidProps so that
%   FluidProps stays free of any PropsConfig dependency (TASK-036); a
%   ConfigReadFailure simply disables the cache for this call rather than
%   breaking the query.
%
%   See also thermoprops.fluidRegistry, thermoprops.validateQuery, thermoprops.cache, PropsSI

    % --- Memoization lookup (default on; opt-out via PropsConfig("setCache", false)). ---
    useCache = false;
    cacheKey = "";
    try
        sessionCfg = thermoprops.getConfig();
        useCache = isfield(sessionCfg, "cacheEnabled") && sessionCfg.cacheEnabled;
    catch
        % A config read fault must never break a query: leave useCache false.
    end
    if useCache
        % Key is the SI-boundary query tuple.  outputKey is included (beyond the
        % owner's 5-tuple) so different outputs at the same state do not collide.
        cacheKey = upper(outputKey) + "|" + upper(fluidName) + "|" + ...
                   upper(inputKey1) + "|" + sprintf("%.17g", inputValue1_SI) + "|" + ...
                   upper(inputKey2) + "|" + sprintf("%.17g", inputValue2_SI);
        [hit, cachedValue] = thermoprops.cache("get", cacheKey);
        if hit
            value = cachedValue;
            return
        end
    end

    registry = thermoprops.fluidRegistry();

    % Locate the fluid registry entry (case-insensitive alias match).  aliasesUpper
    % is precomputed once at registry-build time (TASK-044 O4), so this is a
    % direct string comparison rather than a per-call upper() of each alias list.
    entry = [];
    normalizedFluid = upper(fluidName);
    for i = 1:numel(registry)
        if any(registry(i).aliasesUpper == normalizedFluid)
            entry = registry(i);
            break
        end
    end

    if isempty(entry)
        error("ThermoPropsMAT:UnsupportedFluid", ...
            "Fluid ""%s"" is not supported by this library.\n" + ...
            "  Supported fluids: %s\n" + ...
            "  A fluid name recognized by CoolProp is not automatically supported here.\n" + ...
            "  See thermoprops.fluidRegistry() for the full registry.", ...
            fluidName, thermoprops.supportedFluidList());
    end

    if isempty(entry.modelFunction)
        error("ThermoPropsMAT:NoImplementedModel", ...
            "Fluid ""%s"" is registered (%s) but its native MATLAB model has not " + ...
            "been implemented yet.\n" + ...
            "  Model identifier : %s\n" + ...
            "  Reference backend: %s\n" + ...
            "  This query will become available after TASK-004 is completed and reviewed.", ...
            entry.canonicalName, entry.referenceBasis, ...
            entry.modelIdentifier, entry.referenceBackend);
    end

    % --- Model is implemented: invoke the SI-in/SI-out model function. ----------
    value = entry.modelFunction( ...
        outputKey, inputKey1, inputValue1_SI, inputKey2, inputValue2_SI);

    % Store the freshly computed SI result for reuse (only on a cache miss that
    % evaluated successfully; errors above never reach here, so failures are not
    % cached).
    if useCache
        thermoprops.cache("put", cacheKey, value);
    end

    % cfg is carried in the signature for forward compatibility (model-internal
    % unit-mode behaviour); all current models are SI-only and do not need it.
    % %#ok<INUSD>
end
