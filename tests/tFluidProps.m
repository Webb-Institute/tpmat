classdef tFluidProps < matlab.unittest.TestCase
% tFluidProps  Unit tests for the FluidProps public entry point (dispatch + keys).
%
%   FluidProps is the primary property-query entry point (TASK-035; formerly
%   PropsSI).  Water is implemented (TASK-004, IF97), so registered-fluid queries
%   return real property values.  These tests exercise the dispatch layer:
%   fluid-name and key normalisation, alias equivalence, input validation, and
%   error identifiers.  Numerical correctness of the Water model is covered by
%   tWaterIF97; here we only assert finiteness and alias/case equivalence.
%   The PropsSI compatibility alias is covered separately by tPropsSI_alias.
%
%   Tests cover:
%     - Registered fluid ("Water", "H2O") returns a finite value.
%     - Unregistered fluid throws UnsupportedFluid.
%     - Unrecognized output key throws InvalidPropertyKey.
%     - Unrecognized input key throws InvalidPropertyKey.
%     - Non-finite input values (Inf, NaN) throw InvalidInputValue.
%     - Long key aliases (HMASS, DMASS, …) resolve to the short-key value.
%     - Keys are case-insensitive ("h" == "H").
%     - char vector arguments are accepted (auto-converted to string).
%     - Empty fluid name throws UnsupportedFluid.
%     - Wrong number of arguments causes a MATLAB error.
%
%   Run with:
%     addpath("tpmat"); results = runtests("tests/tFluidProps.m");

    methods (TestMethodSetup)
        function resetConfig(tc) %#ok<MANU>
            % Ensure SI mode before each test (avoids USCS side-effects from
            % other test classes running in the same session).
            PropsConfig("reset");
        end
    end

    % =========================================================================
    % Registered fluid — Water/IF97 returns real values
    % =========================================================================

    methods (Test)

        function testWaterComputesFiniteValue(tc)
            % "Water" is registered and implemented: must return a finite value.
            h = FluidProps("H", "T", 500, "P", 1e6, "Water");
            tc.verifyTrue(isfinite(h) && isscalar(h), ...
                "Water enthalpy query must return a finite scalar.");
        end

        function testH2OAliasMatchesWater(tc)
            % "H2O" is an alias for Water and must give identical results.
            tc.verifyEqual( ...
                FluidProps("H", "T", 500, "P", 1e6, "H2O"), ...
                FluidProps("H", "T", 500, "P", 1e6, "Water"));
        end

        function testWaterCaseInsensitiveFluidName(tc)
            % Fluid name lookup is case-insensitive; all spellings agree.
            ref = FluidProps("H", "T", 500, "P", 1e6, "Water");
            tc.verifyEqual(FluidProps("H", "T", 500, "P", 1e6, "water"), ref);
            tc.verifyEqual(FluidProps("H", "T", 500, "P", 1e6, "WATER"), ref);
        end

        % =====================================================================
        % Unregistered fluid
        % =====================================================================

        function testUnknownFluidThrowsUnsupportedFluid(tc)
            tc.verifyError( ...
                @() FluidProps("H", "T", 500, "P", 1e6, "Unobtanium"), ...
                "ThermoPropsMAT:UnsupportedFluid");
        end

        function testEmptyFluidNameThrowsUnsupportedFluid(tc)
            tc.verifyError( ...
                @() FluidProps("H", "T", 500, "P", 1e6, ""), ...
                "ThermoPropsMAT:UnsupportedFluid");
        end

        % =====================================================================
        % Key validation — InvalidPropertyKey
        % =====================================================================

        function testUnrecognizedOutputKeyThrows(tc)
            tc.verifyError( ...
                @() FluidProps("INVALIDKEY", "T", 500, "P", 1e6, "Water"), ...
                "ThermoPropsMAT:InvalidPropertyKey");
        end

        function testUnrecognizedInputKey1Throws(tc)
            tc.verifyError( ...
                @() FluidProps("H", "BADKEY", 500, "P", 1e6, "Water"), ...
                "ThermoPropsMAT:InvalidPropertyKey");
        end

        function testUnrecognizedInputKey2Throws(tc)
            tc.verifyError( ...
                @() FluidProps("H", "T", 500, "BADKEY2", 1e6, "Water"), ...
                "ThermoPropsMAT:InvalidPropertyKey");
        end

        % =====================================================================
        % Key aliases and case-insensitivity
        % =====================================================================

        function testLongOutputAliasHMASS(tc)
            % Long alias HMASS resolves to the same value as short key H.
            tc.verifyEqual( ...
                FluidProps("HMASS", "T", 500, "P", 1e6, "Water"), ...
                FluidProps("H", "T", 500, "P", 1e6, "Water"));
        end

        function testLongOutputAliasDMASS(tc)
            tc.verifyEqual( ...
                FluidProps("DMASS", "T", 500, "P", 1e6, "Water"), ...
                FluidProps("D", "T", 500, "P", 1e6, "Water"));
        end

        function testLongOutputAliasSMASS(tc)
            tc.verifyEqual( ...
                FluidProps("SMASS", "T", 500, "P", 1e6, "Water"), ...
                FluidProps("S", "T", 500, "P", 1e6, "Water"));
        end

        function testLongOutputAliasUMASS(tc)
            tc.verifyEqual( ...
                FluidProps("UMASS", "T", 500, "P", 1e6, "Water"), ...
                FluidProps("U", "T", 500, "P", 1e6, "Water"));
        end

        function testLongOutputAliasCPMASS(tc)
            tc.verifyEqual( ...
                FluidProps("CPMASS", "T", 500, "P", 1e6, "Water"), ...
                FluidProps("C", "T", 500, "P", 1e6, "Water"));
        end

        function testOutputKeyCaseInsensitive(tc)
            % Lowercase "h" is treated the same as "H".
            tc.verifyEqual( ...
                FluidProps("h", "T", 500, "P", 1e6, "Water"), ...
                FluidProps("H", "T", 500, "P", 1e6, "Water"));
        end

        function testInputKeyCaseInsensitive(tc)
            % Lowercase input keys must be normalised to the same result.
            tc.verifyEqual( ...
                FluidProps("H", "t", 500, "p", 1e6, "Water"), ...
                FluidProps("H", "T", 500, "P", 1e6, "Water"));
        end

        function testMixedCaseAlias(tc)
            % Mixed-case aliases like "hmass" are accepted and equal H.
            tc.verifyEqual( ...
                FluidProps("hmass", "T", 500, "P", 1e6, "Water"), ...
                FluidProps("H", "T", 500, "P", 1e6, "Water"));
        end

        % =====================================================================
        % Input value validation — InvalidInputValue
        % =====================================================================

        function testInfInputValue1Throws(tc)
            tc.verifyError( ...
                @() FluidProps("H", "T", Inf, "P", 1e6, "Water"), ...
                "ThermoPropsMAT:InvalidInputValue");
        end

        function testNaNInputValue1Throws(tc)
            tc.verifyError( ...
                @() FluidProps("H", "T", NaN, "P", 1e6, "Water"), ...
                "ThermoPropsMAT:InvalidInputValue");
        end

        function testNegInfInputValue2Throws(tc)
            tc.verifyError( ...
                @() FluidProps("H", "T", 500, "P", -Inf, "Water"), ...
                "ThermoPropsMAT:InvalidInputValue");
        end

        function testNaNInputValue2Throws(tc)
            tc.verifyError( ...
                @() FluidProps("H", "T", 500, "P", NaN, "Water"), ...
                "ThermoPropsMAT:InvalidInputValue");
        end

        % =====================================================================
        % char-vector inputs (auto-conversion via arguments block)
        % =====================================================================

        function testCharVectorKeysAccepted(tc)
            % char vectors for keys must be normalised to strings and produce
            % the same value as string inputs, not a type error.
            tc.verifyEqual( ...
                FluidProps('H', 'T', 500, 'P', 1e6, 'Water'), ...
                FluidProps("H", "T", 500, "P", 1e6, "Water"));
        end

        % =====================================================================
        % Wrong number of arguments
        % =====================================================================

        function testTooFewArgumentsCausesError(tc)
            % MATLAB should throw when required arguments are missing.
            tc.verifyError( ...
                @() FluidProps("H", "T", 500, "P"), ...
                ?MException);
        end

        % =====================================================================
        % Per-call unit-system 7th argument (TASK-036)
        % =====================================================================

        function testSeventhArgUSCSReturnsUSCS(tc)
            % FluidProps(..., "US") returns the SI value converted to USCS.
            % H (Btu/lbm) = H_SI / 2326 at T=900 degR (=500 K), P=145 psia.
            Tr = 500 / (5/9);          % degR
            Pp = 1.0e6 / 6894.757;     % psia
            hUSCS = FluidProps("H", "T", Tr, "P", Pp, "Water", "US");
            hSI   = FluidProps("H", "T", 500, "P", 1.0e6, "Water", "SI");
            tc.verifyEqual(hUSCS, hSI / 2326.0, "RelTol", 1e-12, ...
                "USCS H must equal SI H / 2326 (Btu/lbm).");
        end

        function testDefaultIsSIRegardlessOfConfig(tc)
            % With the 7th arg omitted, FluidProps is SI even if PropsConfig is USCS.
            ref = FluidProps("H", "T", 500, "P", 1e6, "Water");   % SI (default)
            tc.addTeardown(@() PropsConfig("reset"));
            PropsConfig("setUnitSystem", "US");
            got = FluidProps("H", "T", 500, "P", 1e6, "Water");   % still SI
            tc.verifyEqual(got, ref, ...
                "Omitting the 7th argument must yield SI regardless of PropsConfig.");
        end

        function testExplicitSIEqualsDefault(tc)
            tc.verifyEqual( ...
                FluidProps("H", "T", 500, "P", 1e6, "Water", "SI"), ...
                FluidProps("H", "T", 500, "P", 1e6, "Water"));
        end

        function testInvalidUnitSystemThrows(tc)
            tc.verifyError( ...
                @() FluidProps("H", "T", 500, "P", 1e6, "Water", "Imperial"), ...
                "ThermoPropsMAT:InvalidUnitSystem");
        end

        function testLegacyUSCSValueRejected(tc)
            % TASK-045: the unit-system value was shortened "USCS" -> "US".
            % The old "USCS" spelling is a clean break at the call boundary and
            % must now raise InvalidUnitSystem like any other unknown value.
            tc.verifyError( ...
                @() FluidProps("H", "T", 500, "P", 1e6, "Water", "USCS"), ...
                "ThermoPropsMAT:InvalidUnitSystem");
        end

    end
end
