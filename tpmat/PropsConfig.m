function varargout = PropsConfig(action, value)
% PropsConfig  Configure user preferences for the ThermoPropsMAT library.
%
%   config = PropsConfig("get")
%       Returns the current configuration as a struct:
%         config.unitSystem    – "SI" (default) or "US"
%         config.cacheEnabled  – logical memoization flag (default true)
%
%   PropsConfig("setUnitSystem", unitSystem)
%       Stores a preferred unit system for later retrieval with "get".
%         unitSystem  – "SI" or "US"
%       The setting is persisted to disk and cached in memory.
%       It does NOT change the units of any property call: PropsSI is always
%       SI, and FluidProps and FluidState use SI unless "US" is passed as their
%       trailing unitSystem argument.  To apply the stored value, pass it:
%         FluidProps(..., PropsConfig("get").unitSystem)
%       "SI" selects K, Pa, J/kg, …; "US" selects US customary (USCS) units
%       (degR, psia, Btu/lbm, …).  US temperature is absolute Rankine (degR),
%       not Fahrenheit.
%       Calling this also clears the in-memory result cache.
%
%   PropsConfig("reset")
%       Restores the default configuration (SI, memoization on), removes any
%       persisted config file, and clears the in-session config and result
%       caches.  Subsequent calls behave as on a fresh install.
%
%   PropsConfig("setCache", true | false)
%       Enables or disables memoization of repeated identical property lookups
%       (TASK-034).  Default is on (since 2026-06-30; TASK-034 originally
%       shipped it default-off).  The flag is persisted to config.json.
%       Toggling it clears the in-memory result cache.
%
%   enabled = PropsConfig("getCache")
%       Returns the current memoization flag as a logical.
%
%   PropsConfig("clearCache")
%       Empties the in-memory result cache without changing the enabled flag.
%
%   Configuration storage
%   ----------------------
%   Config is stored in a user-writable JSON file:
%     fullfile(prefdir, "ThermoPropsMAT", "config.json")
%   The installed library files under tpmat/ are never modified.
%
%   Errors thrown
%     ThermoPropsMAT:InvalidUnitSystem   – unitSystem value is not "SI" or "US"
%     ThermoPropsMAT:ConfigReadFailure   – config file cannot be read or written
%
%   Examples
%     PropsConfig("setUnitSystem", "US")
%     cfg = PropsConfig("get")          % cfg.unitSystem == "US"
%     PropsConfig("reset")
%     cfg = PropsConfig("get")          % cfg.unitSystem == "SI"
%
%   See also FluidProps, FluidState, PropsSI

    arguments
        action (1,1) string
        value  (1,1) string = ""
    end

    validActions = ["get", "setUnitSystem", "reset", ...
                    "setCache", "getCache", "clearCache"];
    if ~ismember(action, validActions)
        error("ThermoPropsMAT:InvalidAction", ...
            "Unknown PropsConfig action ""%s"".\n" + ...
            "  Valid actions: %s", ...
            action, strjoin(validActions, ", "));
    end

    switch action

        case "get"
            cfg = thermoprops.getConfig();
            if nargout > 0
                varargout{1} = cfg;
            end

        case "setUnitSystem"
            if nargin < 2 || value == ""
                error("ThermoPropsMAT:InvalidUnitSystem", ...
                    "PropsConfig(""setUnitSystem"", unitSystem) requires a unit " + ...
                    "system argument.\n" + ...
                    "  Valid options: SI, US\n" + ...
                    "  Example: PropsConfig(""setUnitSystem"", ""US"")");
            end
            validSystems = ["SI", "US"];
            if ~ismember(value, validSystems)
                error("ThermoPropsMAT:InvalidUnitSystem", ...
                    "Invalid unit system ""%s"".\n" + ...
                    "  Valid options: %s\n" + ...
                    "  Example: PropsConfig(""setUnitSystem"", ""SI"")", ...
                    value, strjoin(validSystems, ", "));
            end
            % Preserve any other persisted fields (e.g. cacheEnabled) by reading
            % the current config and updating only unitSystem.
            cfg = thermoprops.getConfig();
            cfg.unitSystem = value;
            thermoprops.writeConfig(cfg);
            % A unit-system change invalidates the memoized SI results (per the
            % TASK-034 owner decision).
            thermoprops.cache("clear");
            varargout = {};

        case "setCache"
            if nargin < 2 || value == ""
                error("ThermoPropsMAT:InvalidInputValue", ...
                    "PropsConfig(""setCache"", flag) requires a logical flag.\n" + ...
                    "  Valid values: true, false\n" + ...
                    "  Example: PropsConfig(""setCache"", true)");
            end
            tf = parseCacheFlag(value);
            cfg = thermoprops.getConfig();
            cfg.cacheEnabled = tf;
            thermoprops.writeConfig(cfg);
            % Toggling the flag empties the result cache.
            thermoprops.cache("clear");
            varargout = {};

        case "getCache"
            cfg = thermoprops.getConfig();
            if nargout > 0
                varargout{1} = cfg.cacheEnabled;
            end

        case "clearCache"
            % Empty the in-memory result cache; leave the enabled flag as-is.
            thermoprops.cache("clear");
            varargout = {};

        case "reset"
            % Remove the persisted config file so the next read returns the
            % factory default (SI, cache on) without any file present.
            configPath = fullfile(prefdir, "ThermoPropsMAT", "config.json");
            if isfile(configPath)
                delete(configPath);
            end
            % Clear the in-session config cache and the result cache.
            thermoprops.getConfig("clearCache");
            thermoprops.cache("clear");
            varargout = {};

    end
end

% =========================================================================
function tf = parseCacheFlag(value)
    % Accept a logical-like string ("true"/"false"/"1"/"0", case-insensitive).
    v = lower(strip(value));
    if ismember(v, ["true", "1"])
        tf = true;
    elseif ismember(v, ["false", "0"])
        tf = false;
    else
        error("ThermoPropsMAT:InvalidInputValue", ...
            "Invalid setCache flag ""%s"".\n" + ...
            "  Valid values: true, false\n" + ...
            "  Example: PropsConfig(""setCache"", true)", value);
    end
end
