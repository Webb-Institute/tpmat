classdef tPropsSI_alias < matlab.unittest.TestCase
% tPropsSI_alias  Tests for the PropsSI SI-only compatibility alias (TASK-035/036).
%
%   FluidProps is the primary entry point; its unit system is chosen per call by
%   the optional 7th argument (default SI), independent of PropsConfig (TASK-036).
%   PropsSI is retained as a thin CoolProp-style alias that forwards to
%   FluidProps(..., "SI"), so it ALWAYS operates in SI and never reads or mutates
%   the PropsConfig session setting.
%
%   Tests cover:
%     - PropsSI returns SI values even when PropsConfig is set to USCS.
%     - PropsSI equals FluidProps called with the same arguments in SI mode.
%     - PropsSI is side-effect-free: the PropsConfig setting is left unchanged.
%     - FluidProps with "US" differs from PropsSI's SI value (units matter).
%     - Vectorized inputs forward through the alias unchanged.
%     - Error identifiers propagate through the alias.
%
%   Run with:
%     addpath("tpmat"); results = runtests("tests/tPropsSI_alias.m");

    methods (TestMethodSetup)
        function resetConfig(tc)
            PropsConfig("reset");                      % start each test in SI
            tc.addTeardown(@() PropsConfig("reset"));  % and restore SI afterward
        end
    end

    methods (Test)

        function testPropsSIIsSIInSIMode(tc)
            % In SI mode the alias must equal FluidProps exactly.
            tc.verifyEqual( ...
                PropsSI("H", "T", 500, "P", 1e6, "Water"), ...
                FluidProps("H", "T", 500, "P", 1e6, "Water"));
        end

        function testPropsSIForcesSIWhenConfigUSCS(tc)
            % Reference SI value.
            siValue = FluidProps("H", "T", 500, "P", 1e6, "Water");

            % Switch the session to USCS, then call the alias with SI-valued
            % arguments: it must still return the SI result (it pins SI).
            PropsConfig("setUnitSystem", "US");
            aliasValue = PropsSI("H", "T", 500, "P", 1e6, "Water");

            tc.verifyEqual(aliasValue, siValue, ...
                "PropsSI must return SI regardless of the PropsConfig setting.");
        end

        function testPropsSILeavesConfigUnchanged(tc)
            % The alias must not read or mutate the configured unit system.
            PropsConfig("setUnitSystem", "US");
            PropsSI("H", "T", 500, "P", 1e6, "Water");
            tc.verifyEqual(PropsConfig("get").unitSystem, "US", ...
                "PropsSI must leave the PropsConfig setting unchanged (side-effect-free).");
        end

        function testPropsSIDiffersFromFluidPropsUSCS(tc)
            % Sanity check that the unit system actually matters: FluidProps with
            % the "US" 7th arg returns a USCS value differing from PropsSI's SI value.
            siValue   = PropsSI("H", "T", 500, "P", 1e6, "Water");            % SI (J/kg)
            uscsValue = FluidProps("H", "T", 900, "P", 145, "Water", "US"); % USCS (Btu/lbm)
            tc.verifyNotEqual(siValue, uscsValue);
        end

        function testPropsSIVectorForwarding(tc)
            % Vector inputs must forward through the alias and match FluidProps.
            Tv = [300; 500; 700];
            Pv = [1e6;  1e6;  1e6];
            tc.verifyEqual( ...
                PropsSI("H", "T", Tv, "P", Pv, "Water"), ...
                FluidProps("H", "T", Tv, "P", Pv, "Water"));
        end

        function testPropsSIPropagatesErrors(tc)
            tc.verifyError( ...
                @() PropsSI("H", "T", 500, "P", 1e6, "Unobtanium"), ...
                "ThermoPropsMAT:UnsupportedFluid");
        end

    end
end
