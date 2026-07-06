function value_out = convertOutputFromSI(key, value_SI, unitSystem)
% thermoprops.convertOutputFromSI  Convert an SI model output to user units.
%
%   value_out = thermoprops.convertOutputFromSI(key, value_SI, unitSystem)
%
%   Arguments
%     key         Property key or alias (case-insensitive string or char).
%     value_SI    Scalar double in SI units.
%     unitSystem  "SI" or "US".
%
%   Returns
%     value_out   Scalar double in the units of unitSystem.
%
%   In "SI" mode the value is returned unchanged.
%   In "US" mode: value_out = value_SI / toSI_factor for the canonical key.
%   This is the exact inverse of convertInputsToSI.
%
%   Throws ThermoPropsMAT:InvalidPropertyKey for an unrecognized key.
%
%   See also thermoprops.convertInputsToSI, thermoprops.unitDefinitions

    arguments
        key        (1,1) string
        value_SI   (1,1) double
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
        value_out = value_SI;
        return;
    end

    % USCS mode: divide by the toSI factor (exact inverse of convertInputsToSI).
    canonKey = defs.canonical.(upperKey);
    value_out = value_SI / defs.toSI.(canonKey);
end
