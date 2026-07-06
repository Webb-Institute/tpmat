function writeConfig(config)
% thermoprops.writeConfig  Persist a ThermoPropsMAT configuration struct to JSON.
%
%   thermoprops.writeConfig(config)
%       Writes config.unitSystem to the project configuration file and clears
%       the in-session cache so the next PropsConfig("get") reflects the new value.
%
%       config must be a struct with field:
%         unitSystem  – "SI" or "US"
%       and may carry an optional field:
%         cacheEnabled – logical memoization flag (true when absent; default
%                        switched on 2026-06-30; TASK-034 introduced it off)
%
%       Config file location:
%         fullfile(prefdir, "ThermoPropsMAT", "config.json")
%
%       The directory is created if it does not exist.
%       Throws ThermoPropsMAT:ConfigReadFailure if the file cannot be written.
%
%   See also thermoprops.getConfig, PropsConfig

    arguments
        config (1,1) struct
    end

    configDir  = fullfile(prefdir, "ThermoPropsMAT");
    configPath = fullfile(configDir, "config.json");

    % Create the directory if it does not exist.
    if ~isfolder(configDir)
        [ok, msg] = mkdir(configDir);
        if ~ok
            error("ThermoPropsMAT:ConfigReadFailure", ...
                "Could not create the ThermoPropsMAT configuration directory.\n" + ...
                "  Path : %s\n" + ...
                "  Cause: %s", configDir, msg);
        end
    end

    % Build the JSON payload.  Preserve the optional cacheEnabled flag so that
    % setUnitSystem and setCache do not clobber each other (TASK-034).
    cacheEnabled = true;
    if isfield(config, "cacheEnabled")
        cacheEnabled = logical(config.cacheEnabled);
    end
    payload = struct("schemaVersion", 1, ...
                     "unitSystem", config.unitSystem, ...
                     "cacheEnabled", cacheEnabled);
    jsonStr = jsonencode(payload);

    % Write file.
    fid = fopen(configPath, "w");
    if fid == -1
        error("ThermoPropsMAT:ConfigReadFailure", ...
            "Could not open the ThermoPropsMAT configuration file for writing.\n" + ...
            "  Path: %s\n" + ...
            "  Check file permissions or call PropsConfig(""reset"").", ...
            configPath);
    end
    fprintf(fid, "%s\n", jsonStr);
    fclose(fid);

    % Invalidate the in-session cache.
    thermoprops.getConfig("clearCache");
end
