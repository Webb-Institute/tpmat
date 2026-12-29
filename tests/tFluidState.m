classdef tFluidState < matlab.unittest.TestCase
% tFluidState  Tests for the FluidState full-state struct entry point (TASK-031).
%
%   FluidState(inputKey1, v1, inputKey2, v2, fluidName[, unitSystem]) returns a
%   struct with fields T,P,D,H,S,U,C,Q resolved at one state point. Each field
%   must match the corresponding individual FluidProps call; properties undefined
%   for the resolved phase/fluid (C and Q) are NaN; and genuine input problems
%   raise the same identifiers as FluidProps.
%
%   Run with:
%     addpath("tpmat"); results = runtests("tests/tFluidState.m");

    properties (Constant)
        Fields = ["T","P","D","H","S","U","C","Q"];
    end

    methods (TestMethodSetup)
        function resetConfig(tc)
            PropsConfig("reset");                      % default SI
            tc.addTeardown(@() PropsConfig("reset"));
        end
    end

    methods (Test)

        % =====================================================================
        % Fields match corresponding individual FluidProps calls
        % =====================================================================

        function testSinglePhaseWaterMatchesFluidProps(tc)
            S = FluidState("T", 500, "P", 1e6, "Water");
            tc.verifyStateMatchesFluidProps(S, "T", 500, "P", 1e6, "Water", "SI");
            tc.verifyTrue(isnan(S.Q), "Single-phase Q must be NaN.");
            tc.verifyTrue(isfinite(S.C), "Single-phase cp must be finite.");
        end

        function testFrameworkFluidNitrogenMatches(tc)
            S = FluidState("T", 300, "P", 1e6, "Nitrogen");
            tc.verifyStateMatchesFluidProps(S, "T", 300, "P", 1e6, "Nitrogen", "SI");
            tc.verifyTrue(isnan(S.Q), "Single-phase Nitrogen Q must be NaN.");
        end

        function testTwoPhaseDomeFieldsAndNaN(tc)
            % (P,H) inside the dome: C undefined (NaN); Q is a finite computed
            % quality; T resolves to Tsat; D/H/S/U are the two-phase mixture values.
            S = FluidState("P", 1e6, "H", 1.5e6, "Water");
            tc.verifyStateMatchesFluidProps(S, "P", 1e6, "H", 1.5e6, "Water", "SI");
            tc.verifyTrue(isnan(S.C), "cp on the two-phase dome must be NaN.");
            tc.verifyTrue(isfinite(S.Q) && S.Q > 0 && S.Q < 1, ...
                "Two-phase Q must be a finite quality in (0,1).");
            tc.verifyEqual(S.T, ...
                FluidProps("T", "P", 1e6, "Q", 0, "Water"), "RelTol", 1e-9, ...
                "Two-phase T must equal Tsat(P).");
        end

        function testPseudoPureAirQIsNaN(tc)
            % Air has no single vapor quality: Q is NaN; other fields match.
            S = FluidState("T", 300, "P", 1e6, "Air");
            tc.verifyStateMatchesFluidProps(S, "T", 300, "P", 1e6, "Air", "SI");
            tc.verifyTrue(isnan(S.Q), "Pseudo-pure Air Q must be NaN.");
            tc.verifyTrue(isfinite(S.C), "Air single-phase cp must be finite.");
        end

        function testKeyOrderInvariance(tc)
            S1 = FluidState("T", 500, "P", 1e6, "Water");
            S2 = FluidState("P", 1e6, "T", 500, "Water");
            for f = tc.Fields
                tc.verifyEqual(S2.(f), S1.(f), f + " must be order-invariant.");
            end
        end

        % =====================================================================
        % Unit system (per-call 7th argument; TASK-036)
        % =====================================================================

        function testUSCSRoundTrip(tc)
            S = FluidState("T", 900, "P", 145, "Water", "US");   % degR, psia
            tc.verifyStateMatchesFluidProps(S, "T", 900, "P", 145, "Water", "US");
        end

        function testDefaultIsSIRegardlessOfConfig(tc)
            ref = FluidState("T", 500, "P", 1e6, "Water");         % SI default
            PropsConfig("setUnitSystem", "US");
            got = FluidState("T", 500, "P", 1e6, "Water");         % still SI
            for f = tc.Fields
                tc.verifyEqual(got.(f), ref.(f), f + " must be SI regardless of config.");
            end
        end

        % =====================================================================
        % Error identifiers match FluidProps
        % =====================================================================

        function testUnsupportedFluidThrows(tc)
            tc.verifyError(@() FluidState("T", 500, "P", 1e6, "Unobtanium"), ...
                "ThermoPropsMAT:UnsupportedFluid");
        end

        function testInvalidInputValueThrows(tc)
            tc.verifyError(@() FluidState("T", NaN, "P", 1e6, "Water"), ...
                "ThermoPropsMAT:InvalidInputValue");
        end

        function testInvalidUnitSystemThrows(tc)
            tc.verifyError(@() FluidState("T", 500, "P", 1e6, "Water", "Imperial"), ...
                "ThermoPropsMAT:InvalidUnitSystem");
        end

        function testLegacyUSCSValueRejected(tc)
            % TASK-045: the renamed value is "US"; the old "USCS" spelling is a
            % clean break and must raise InvalidUnitSystem like FluidProps.
            tc.verifyError(@() FluidState("T", 500, "P", 1e6, "Water", "USCS"), ...
                "ThermoPropsMAT:InvalidUnitSystem");
        end

        function testUnsupportedInputPairThrows(tc)
            % A genuinely unsupported input pair must error (not return an all-NaN
            % struct): (H,Q) is not a supported pair for Water.
            tc.verifyError(@() FluidState("H", 2e6, "Q", 0.5, "Water"), ...
                "ThermoPropsMAT:UnsupportedInputPair");
        end

        % =====================================================================
        % (T,P) single-phase fast path (registry singlePhaseStateFn; TASK-032)
        % =====================================================================

        function testFastPathCO2MatchesFluidProps(tc)
            % CO2 (T,P) single-phase away from the critical point: the fast path
            % must produce the same field values as per-field FluidProps.
            S = FluidState("T", 350, "P", 5e6, "CarbonDioxide");
            tc.verifyStateMatchesFluidProps(S, "T", 350, "P", 5e6, "CarbonDioxide", "SI");
            tc.verifyTrue(isnan(S.Q), "Single-phase CO2 Q must be NaN.");
        end

        function testFastPathOrderInvariance(tc)
            % (P,T) must equal (T,P) through the fast path for a framework fluid.
            S1 = FluidState("T", 300, "P", 1e6, "Nitrogen");
            S2 = FluidState("P", 1e6, "T", 300, "Nitrogen");
            for f = tc.Fields
                tc.verifyEqual(S2.(f), S1.(f), f + " must be order-invariant (fast path).");
            end
        end

        function testFastPathPropagatesOutOfRange(tc)
            % The fast path keeps the model guards: CO2 at the critical point
            % (304.1282 K, 7.3773 MPa) and Nitrogen below its envelope (50 K) raise OutOfRange,
            % matching the FluidProps (T,P) path.
            tc.verifyError(@() FluidState("T", 304.1282, "P", 7.3773e6, "CarbonDioxide"), ...
                "ThermoPropsMAT:OutOfRange");
            tc.verifyError(@() FluidState("T", 50, "P", 1e6, "Nitrogen"), ...
                "ThermoPropsMAT:OutOfRange");
        end

        function testFastPathValidationParity(tc)
            % The fast path must raise the same identifiers as FluidProps for a
            % bad unit system and a non-finite value on a framework-fluid (T,P).
            tc.verifyError(@() FluidState("T", 300, "P", 1e6, "Nitrogen", "Imperial"), ...
                "ThermoPropsMAT:InvalidUnitSystem");
            tc.verifyError(@() FluidState("T", NaN, "P", 1e6, "Nitrogen"), ...
                "ThermoPropsMAT:InvalidInputValue");
        end

        function testFastPathUSCSMatches(tc)
            % Fast path honours the per-call unit system.
            S = FluidState("T", 540, "P", 145, "Nitrogen", "US");   % degR, psia
            tc.verifyStateMatchesFluidProps(S, "T", 540, "P", 145, "Nitrogen", "US");
        end

    end

    methods (Access = private)
        function verifyStateMatchesFluidProps(tc, S, k1, v1, k2, v2, fluid, us)
            % Every struct field must equal the corresponding individual FluidProps
            % call; a field whose direct call reports the property as undefined for
            % the phase/fluid (C/Q -> NoImplementedModel/UnsupportedInputPair, or a
            % single-phase Q -> NaN) must be NaN in the struct.
            optional     = ["C", "Q"];
            undefinedIds = ["ThermoPropsMAT:NoImplementedModel", ...
                            "ThermoPropsMAT:UnsupportedInputPair"];
            for f = tc.Fields
                try
                    expected = FluidProps(f, k1, v1, k2, v2, fluid, us);
                catch ME
                    if ismember(f, optional) && ismember(string(ME.identifier), undefinedIds)
                        expected = NaN;
                    else
                        rethrow(ME);
                    end
                end
                if isnan(expected)
                    tc.verifyTrue(isnan(S.(f)), f + " should be NaN.");
                else
                    tc.verifyEqual(S.(f), expected, f + " must match FluidProps.");
                end
            end
        end
    end
end
