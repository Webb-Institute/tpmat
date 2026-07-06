function validateQuery(outputKey, inputKey1, inputValue1, inputKey2, inputValue2, fluidName)
% thermoprops.validateQuery  Validate PropsSI inputs before dispatch.
%
%   thermoprops.validateQuery(outputKey, inputKey1, inputValue1, ...
%                             inputKey2, inputValue2, fluidName)
%
%   Validates that all six PropsSI inputs are structurally sound:
%     - outputKey, inputKey1, inputKey2 are recognized property keys or aliases.
%     - inputValue1, inputValue2 are finite scalars or finite equal-length vectors.
%     - inputValue1 and inputValue2 have the same number of elements (no broadcasting).
%     - fluidName is a non-empty string (registry lookup is done in dispatch).
%
%   Throws identifiable errors on failure:
%     ThermoPropsMAT:InvalidPropertyKey  – key/alias is unrecognized
%     ThermoPropsMAT:InvalidInputValue   – value is non-finite (Inf, NaN), or the
%                                          two value vectors have unequal length
%
%   The recognized key/alias list is authoritative in thermoprops.unitDefinitions.
%   Both short and long aliases are accepted, case-insensitively; see
%   docs/API_AND_UNITS.md §4 and §4a.
%
%   See also PropsSI, thermoprops.dispatch, thermoprops.unitDefinitions

    % Accepted aliases and their display string come from unitDefinitions.
    defs = thermoprops.unitDefinitions();
    acceptedKeys    = defs.allAliases;          % uppercase canonical set
    acceptedKeyList = strjoin(acceptedKeys, ", ");

    % --- Validate output key ---------------------------------------------------
    if ~ismember(upper(outputKey), acceptedKeys)
        error("ThermoPropsMAT:InvalidPropertyKey", ...
            "Unrecognized output property key ""%s"".\n" + ...
            "  Accepted keys (case-insensitive): %s\n" + ...
            "  See docs/API_AND_UNITS.md §4 and §4a for the full key table.", ...
            outputKey, acceptedKeyList);
    end

    % --- Validate input key 1 -------------------------------------------------
    if ~ismember(upper(inputKey1), acceptedKeys)
        error("ThermoPropsMAT:InvalidPropertyKey", ...
            "Unrecognized first input property key ""%s"".\n" + ...
            "  Accepted keys (case-insensitive): %s\n" + ...
            "  See docs/API_AND_UNITS.md §4 and §4a for the full key table.", ...
            inputKey1, acceptedKeyList);
    end

    % --- Validate input value 1 -----------------------------------------------
    if ~all(isfinite(inputValue1))
        error("ThermoPropsMAT:InvalidInputValue", ...
            "Input value(s) for key ""%s"" must be finite numbers (no Inf or NaN).", ...
            inputKey1);
    end

    % --- Validate input key 2 -------------------------------------------------
    if ~ismember(upper(inputKey2), acceptedKeys)
        error("ThermoPropsMAT:InvalidPropertyKey", ...
            "Unrecognized second input property key ""%s"".\n" + ...
            "  Accepted keys (case-insensitive): %s\n" + ...
            "  See docs/API_AND_UNITS.md §4 and §4a for the full key table.", ...
            inputKey2, acceptedKeyList);
    end

    % --- Validate input value 2 -----------------------------------------------
    if ~all(isfinite(inputValue2))
        error("ThermoPropsMAT:InvalidInputValue", ...
            "Input value(s) for key ""%s"" must be finite numbers (no Inf or NaN).", ...
            inputKey2);
    end

    % --- Validate equal length (no broadcasting) ------------------------------
    % Scalar+scalar and equal-length vector+vector are allowed; any other length
    % combination (including scalar+vector) is rejected per the owner decision.
    if numel(inputValue1) ~= numel(inputValue2)
        error("ThermoPropsMAT:InvalidInputValue", ...
            "Input value vectors must be the same length; received %d value(s) " + ...
            "for key ""%s"" and %d value(s) for key ""%s"".\n" + ...
            "  Broadcasting is not supported — pass equal-length column vectors " + ...
            "(or two scalars).", ...
            numel(inputValue1), inputKey1, numel(inputValue2), inputKey2);
    end

    % --- Validate fluid name --------------------------------------------------
    % Only check that fluidName is non-empty; registry lookup is dispatch's job.
    if strtrim(fluidName) == ""
        error("ThermoPropsMAT:UnsupportedFluid", ...
            "Fluid name must not be empty.\n" + ...
            "  Supported fluids: %s\n" + ...
            "  To see the registry, inspect thermoprops.fluidRegistry().", ...
            thermoprops.supportedFluidList());
    end
end
