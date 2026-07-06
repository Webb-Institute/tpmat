function value_SI = convertInputsToSI(key, value, unitSystem)
% thermoprops.convertInputsToSI  Convert a user-facing input value to SI.
%
%   value_SI = thermoprops.convertInputsToSI(key, value, unitSystem)
%
%   Arguments
%     key         Property key or alias (case-insensitive string or char).
%     value       Scalar double in the units of unitSystem.
%     unitSystem  "SI" or "US".
%
%   Returns
%     value_SI    Scalar double in SI units.
%
%   In "SI" mode the value is returned unchanged.
%   In "US" mode: value_SI = value * toSI_factor for the canonical key.
%
%   Throws ThermoPropsMAT:InvalidPropertyKey for an unrecognized key.
%
%   See also thermoprops.convertOutputFromSI, thermoprops.unitDefinitions

    arguments
        key        (1,1) string
        value      (1,1) double
        unitSystem (1,1) string
    end

    defs = thermoprops.unitDefinitions();
    upperKey = upper(key);

    if ~ismember(upperKey, defs.allAliases)
        error("ThermoPropsMAT:InvalidPropertyKey", ...
            "Unrecognized property key ""%s"" in unit conversion.\n" + ...
            "  Accepted keys (case-insensitive): %s\n" + ...
            "  See docs/API_AND_UNITS.md §4 and §4a.", ...
            key, strjoin(defs.allAliases, ", "));
    end

    if unitSystem == "SI"
        value_SI = value;
        return;
    end

    % USCS mode: look up canonical key and apply toSI factor.
    canonKey = defs.canonical.(upperKey);
    value_SI = value * defs.toSI.(canonKey);
end
