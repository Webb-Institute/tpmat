function config = getConfig(varargin)
% thermoprops.getConfig  Read or return the cached ThermoPropsMAT user configuration.
%
%   config = thermoprops.getConfig()
%       Returns a struct with fields:
%         unitSystem   – "SI" (default) or "US"
%         cacheEnabled – logical memoization flag (true by default since
%                        2026-06-30; TASK-034 introduced it default-off, the
%                        owner later switched the default to on)
%
%       The configuration file is read once per MATLAB session and cached in a
%       persistent variable.  If the file is absent the SI default is used without
%       writing anything.  If the file exists but is unreadable or structurally
%       invalid, ThermoPropsMAT:ConfigReadFailure is thrown.
%
%       Config file location:
%         fullfile(prefdir, "ThermoPropsMAT", "config.json")
%
%   thermoprops.getConfig("clearCache")
%       Internal sentinel: clears the persistent cache so the next ordinary call
%       re-reads from disk.  Called by thermoprops.writeConfig and
%       PropsConfig("reset").  Not part of the public API.
%
%   See also thermoprops.writeConfig, PropsConfig

    persistent cachedConfig;

    % Internal cache-clear sentinel (used by writeConfig and PropsConfig reset).
    if nargin > 0 && strcmp(varargin{1}, "clearCache")
        cachedConfig = [];
        config = [];
        return
    end

    % Return cached value if available.
    if ~isempty(cachedConfig)
        config = cachedConfig;
        return
    end

    configPath = fullfile(prefdir, "ThermoPropsMAT", "config.json");

    if ~isfile(configPath)
        % No file present: use SI + cache-on defaults.  Do not write a file
        % here; the file is written only on an explicit setUnitSystem/setCache
        % call.
        config = struct("unitSystem", "SI", "cacheEnabled", true);
        cachedConfig = config;
        return
    end

    % File exists: read, parse, and validate.
    try
        raw = fileread(configPath);
        s   = jsondecode(raw);
    catch ME
        error("ThermoPropsMAT:ConfigReadFailure", ...
            "Could not read or parse the ThermoPropsMAT configuration file.\n" + ...
            "  Path : %s\n" + ...
            "  Cause: %s\n" + ...
            "  To reset to defaults, call: PropsConfig(""reset"")", ...
            configPath, ME.message);
    end

    if ~isfield(s, "unitSystem")
        error("ThermoPropsMAT:ConfigReadFailure", ...
            "Configuration file is missing the required field ""unitSystem"".\n" + ...
            "  Path: %s\n" + ...
            "  To reset to defaults, call: PropsConfig(""reset"")", ...
            configPath);
    end

    validSystems = ["SI", "US"];
    unitSys = string(s.unitSystem);
    % Back-compat (TASK-045): the unit-system value was shortened "USCS" -> "US".
    % A config.json written by an older install may still hold the legacy "USCS";
    % accept it transparently and treat it as "US" so an in-place library upgrade
    % does not break an existing user. writeConfig only ever writes "US" going
    % forward, so the file self-heals on the next PropsConfig setter call.
    if unitSys == "USCS"
        unitSys = "US";
    end
    if ~ismember(unitSys, validSystems)
        error("ThermoPropsMAT:ConfigReadFailure", ...
            "Configuration file contains an invalid unitSystem value ""%s"".\n" + ...
            "  Valid options: %s\n" + ...
            "  Path: %s\n" + ...
            "  To reset to defaults, call: PropsConfig(""reset"")", ...
            unitSys, strjoin(validSystems, ", "), configPath);
    end

    config = struct("unitSystem", unitSys);

    % Optional memoization flag (TASK-034); default true when absent from an
    % existing (e.g. pre-2026-06-30) config.json that predates the flag.
    config.cacheEnabled = true;
    if isfield(s, "cacheEnabled")
        ce = s.cacheEnabled;
        if islogical(ce) && isscalar(ce)
            config.cacheEnabled = ce;
        elseif isnumeric(ce) && isscalar(ce) && (ce == 0 || ce == 1)
            config.cacheEnabled = logical(ce);
        else
            error("ThermoPropsMAT:ConfigReadFailure", ...
                "Configuration file contains an invalid cacheEnabled value.\n" + ...
                "  Expected a boolean (true/false).\n" + ...
                "  Path: %s\n" + ...
                "  To reset to defaults, call: PropsConfig(""reset"")", ...
                configPath);
        end
    end

    cachedConfig = config;
end
