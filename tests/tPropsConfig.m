classdef tPropsConfig < matlab.unittest.TestCase
% tPropsConfig  Unit tests for PropsConfig persistent configuration helper.
%
%   Tests cover:
%     - Default unit system is SI when no config file exists.
%     - setUnitSystem persists USCS and SI across calls.
%     - reset restores the SI default and removes the config file.
%     - Invalid unit system strings throw ThermoPropsMAT:InvalidUnitSystem.
%     - setUnitSystem with no value throws ThermoPropsMAT:InvalidUnitSystem.
%     - Repeated get calls return the cached value consistently.
%     - Case-sensitive unit system values required ("SI" not "si").
%     - Unknown PropsConfig action throws ThermoPropsMAT:InvalidAction.
%     - Corrupt JSON config file throws ThermoPropsMAT:ConfigReadFailure.
%     - Config file missing unitSystem field throws ThermoPropsMAT:ConfigReadFailure.
%     - Config file with invalid unitSystem value throws ThermoPropsMAT:ConfigReadFailure.
%
%   Side effects: tests write to and delete files under
%     fullfile(prefdir, "ThermoPropsMAT", "config.json")
%   The config is reset before and after each test method; the user's
%   session is left in the SI default state after the suite completes.
%
%   Run with:
%     addpath("tpmat"); results = runtests("tests/tPropsConfig.m");

    methods (TestMethodSetup)
        function resetBeforeEach(tc) %#ok<MANU>
            % Ensure a clean, file-free state before every test method.
            % PropsConfig("reset") deletes the config file and clears the cache.
            PropsConfig("reset");
        end
    end

    methods (TestMethodTeardown)
        function resetAfterEach(tc) %#ok<MANU>
            % Leave config as SI default after every test method.
            PropsConfig("reset");
        end
    end

    % =========================================================================
    % Default behaviour (no config file present after reset)
    % =========================================================================

    methods (Test)

        function testGetDefaultUnitSystemIsSI(tc)
            % After reset (no file), get must return SI.
            cfg = PropsConfig("get");
            tc.verifyEqual(cfg.unitSystem, "SI", ...
                "Default unit system must be SI when no config file is present.");
        end

        function testGetReturnsStruct(tc)
            % Return value is a struct with a unitSystem field.
            cfg = PropsConfig("get");
            tc.verifyTrue(isstruct(cfg), ...
                "PropsConfig(""get"") must return a struct.");
            tc.verifyTrue(isfield(cfg, "unitSystem"), ...
                "Returned struct must have a unitSystem field.");
        end

        % =====================================================================
        % setUnitSystem
        % =====================================================================

        function testSetUnitSystemUSCS(tc)
            PropsConfig("setUnitSystem", "US");
            cfg = PropsConfig("get");
            tc.verifyEqual(cfg.unitSystem, "US", ...
                "unitSystem must be USCS after setUnitSystem(""US"").");
        end

        function testSetUnitSystemSI(tc)
            % Set USCS first, then back to SI.
            PropsConfig("setUnitSystem", "US");
            PropsConfig("setUnitSystem", "SI");
            cfg = PropsConfig("get");
            tc.verifyEqual(cfg.unitSystem, "SI", ...
                "unitSystem must return to SI after explicit setUnitSystem(""SI"").");
        end

        function testSetUnitSystemPersistsAcrossGetCalls(tc)
            % Cache must return the same value on repeated get calls.
            PropsConfig("setUnitSystem", "US");
            cfg1 = PropsConfig("get");
            cfg2 = PropsConfig("get");
            tc.verifyEqual(cfg1.unitSystem, cfg2.unitSystem, ...
                "Repeated get calls must return the same cached unitSystem.");
            tc.verifyEqual(cfg1.unitSystem, "US");
        end

        function testSetUnitSystemWritesFile(tc)
            % After setUnitSystem the JSON file must exist under prefdir.
            PropsConfig("setUnitSystem", "US");
            configPath = fullfile(prefdir, "ThermoPropsMAT", "config.json");
            tc.verifyTrue(isfile(configPath), ...
                "Config file must exist after setUnitSystem is called.");
        end

        % =====================================================================
        % reset
        % =====================================================================

        function testResetRestoresSI(tc)
            PropsConfig("setUnitSystem", "US");
            PropsConfig("reset");
            cfg = PropsConfig("get");
            tc.verifyEqual(cfg.unitSystem, "SI", ...
                "Unit system must be SI after PropsConfig(""reset"").");
        end

        function testResetRemovesConfigFile(tc)
            PropsConfig("setUnitSystem", "US");
            PropsConfig("reset");
            configPath = fullfile(prefdir, "ThermoPropsMAT", "config.json");
            tc.verifyFalse(isfile(configPath), ...
                "Config file must be removed by PropsConfig(""reset"").");
        end

        function testResetThenGetDoesNotRecreateFile(tc)
            % After reset, a plain get must NOT write a file.
            PropsConfig("reset");
            PropsConfig("get");
            configPath = fullfile(prefdir, "ThermoPropsMAT", "config.json");
            tc.verifyFalse(isfile(configPath), ...
                "PropsConfig(""get"") must not create a config file when none exists.");
        end

        % =====================================================================
        % Error cases — unit system validation
        % =====================================================================

        function testInvalidUnitSystemThrowsCorrectId(tc)
            tc.verifyError( ...
                @() PropsConfig("setUnitSystem", "IMPERIAL"), ...
                "ThermoPropsMAT:InvalidUnitSystem");
        end

        function testLowercaseUnitSystemThrows(tc)
            % Unit system values are case-sensitive at the config boundary.
            tc.verifyError( ...
                @() PropsConfig("setUnitSystem", "si"), ...
                "ThermoPropsMAT:InvalidUnitSystem");
        end

        function testSetUnitSystemWithNoValueThrows(tc)
            tc.verifyError( ...
                @() PropsConfig("setUnitSystem"), ...
                "ThermoPropsMAT:InvalidUnitSystem");
        end

        % =====================================================================
        % Error cases — unknown action
        % =====================================================================

        function testUnknownActionThrows(tc)
            % An unrecognized action must throw ThermoPropsMAT:InvalidAction.
            tc.verifyError( ...
                @() PropsConfig("badAction"), ...
                "ThermoPropsMAT:InvalidAction");
        end

        % =====================================================================
        % Error cases — corrupt or invalid config file (ConfigReadFailure)
        % =====================================================================

        function testCorruptJsonThrowsConfigReadFailure(tc)
            % A file that cannot be parsed as JSON must throw ConfigReadFailure.
            % TestMethodSetup has already cleared the cache and removed the file.
            tc.writeRawConfig("{not: valid json{{{{");
            tc.verifyError( ...
                @() PropsConfig("get"), ...
                "ThermoPropsMAT:ConfigReadFailure");
        end

        function testMissingUnitSystemFieldThrowsConfigReadFailure(tc)
            % A valid JSON file that lacks the unitSystem field must throw
            % ConfigReadFailure (structurally invalid, not just corrupt).
            tc.writeRawConfig('{"schemaVersion": 1}');
            tc.verifyError( ...
                @() PropsConfig("get"), ...
                "ThermoPropsMAT:ConfigReadFailure");
        end

        function testInvalidUnitSystemValueInFileThrowsConfigReadFailure(tc)
            % A file with a syntactically valid but semantically invalid
            % unitSystem value must throw ConfigReadFailure.
            tc.writeRawConfig('{"schemaVersion": 1, "unitSystem": "METRIC"}');
            tc.verifyError( ...
                @() PropsConfig("get"), ...
                "ThermoPropsMAT:ConfigReadFailure");
        end

        % =====================================================================
        % TASK-045 — unit-system value renamed "USCS" -> "US"
        % =====================================================================

        function testLegacyUSCSSetterRejected(tc)
            % The old "USCS" spelling is a clean break: it is no longer a valid
            % call-time argument to setUnitSystem and must raise InvalidUnitSystem.
            tc.verifyError( ...
                @() PropsConfig("setUnitSystem", "USCS"), ...
                "ThermoPropsMAT:InvalidUnitSystem");
        end

        function testLegacyUSCSConfigFileMigratesToUS(tc)
            % Back-compat read: a config.json written by an older install may
            % still hold the legacy "USCS" value. getConfig accepts it and
            % reports it as "US" (no ConfigReadFailure), so an in-place upgrade
            % does not break an existing user.
            tc.writeRawConfig('{"schemaVersion": 1, "unitSystem": "USCS"}');
            cfg = PropsConfig("get");
            tc.verifyEqual(cfg.unitSystem, "US", ...
                "Legacy on-disk ""USCS"" must be read back as ""US"".");
        end

    end

    % =========================================================================
    % Private helpers
    % =========================================================================

    methods (Access = private)

        function writeRawConfig(tc, content) %#ok<INUSL>
            % Write raw string content directly to the config file path,
            % bypassing PropsConfig so deliberately invalid content can be tested.
            % The in-session cache is already clear (reset by TestMethodSetup).
            configDir  = fullfile(prefdir, "ThermoPropsMAT");
            configPath = fullfile(configDir, "config.json");
            if ~isfolder(configDir)
                mkdir(configDir);
            end
            fid = fopen(configPath, "w");
            if fid == -1
                error("tPropsConfig:SetupFailure", ...
                    "Test helper could not open config file for writing: %s", configPath);
            end
            fprintf(fid, "%s", content);
            fclose(fid);
        end

    end
end
