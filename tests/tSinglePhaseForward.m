classdef tSinglePhaseForward < matlab.unittest.TestCase
% tSinglePhaseForward  Tests for the private single-phase fast path (TASK-032).
%
%   thermoprops.fluids.singlePhaseForward(data, T, P) is the extracted forward
%   (T,P) kernel of frameworkFluid. It must (a) produce property values identical
%   to the full driver for representative single-phase (T,P) states across more
%   than one fluid, (b) tag the result single-phase (Q = NaN), and (c) keep the
%   validity / melting / near-critical guards — raising OutOfRange for states the
%   fast path must not evaluate (it never classifies or mixes two-phase states).
%
%   Run with:
%     addpath("tpmat"); results = runtests("tests/tSinglePhaseForward.m");

    properties (Constant)
        Outputs = ["D", "H", "S", "U", "C"];
    end

    methods (Test)

        % =====================================================================
        % Fast path matches the full driver (via FluidProps) — multiple fluids
        % =====================================================================

        function testMatchesDriverNitrogenGas(tc)
            tc.verifyMatchesDriver(@thermoprops.fluids.nitrogenData, "Nitrogen", 300, 1e6);
        end

        function testMatchesDriverNitrogenLiquid(tc)
            % Sub-critical liquid (P well above psat(100 K) ~ 0.78 MPa): the fast
            % path returns the single liquid root — it never mixes two phases.
            tc.verifyMatchesDriver(@thermoprops.fluids.nitrogenData, "Nitrogen", 100, 2e6);
        end

        function testMatchesDriverCO2(tc)
            % Single-phase gas outside CO2's near-critical exclusion band.
            tc.verifyMatchesDriver(@thermoprops.fluids.co2Data, "CarbonDioxide", 350, 5e6);
        end

        % =====================================================================
        % Single-phase tagging
        % =====================================================================

        function testSinglePhaseTagging(tc)
            st = thermoprops.fluids.singlePhaseForward(thermoprops.fluids.nitrogenData(), 300, 1e6);
            tc.verifyTrue(isnan(st.Q), "Fast-path Q must be NaN (single-phase).");
            tc.verifyEqual(st.phase, "single-phase");
            tc.verifyEqual(st.T, 300);
            tc.verifyEqual(st.P, 1e6);
        end

        % =====================================================================
        % Guards: OutOfRange for states the fast path must not evaluate
        % =====================================================================

        function testBelowEnvelopeThrows(tc)
            % Nitrogen Tmin is 63.151 K; 50 K is below the envelope.
            tc.verifyError(@() thermoprops.fluids.singlePhaseForward( ...
                thermoprops.fluids.nitrogenData(), 50, 1e6), ...
                "ThermoPropsMAT:OutOfRange");
        end

        function testSolidRegionThrows(tc)
            % CO2 at 300 K, 800 MPa is in the solid region (p_melt ~ 548 MPa):
            % the melting guard must raise rather than return a single-phase value.
            tc.verifyError(@() thermoprops.fluids.singlePhaseForward( ...
                thermoprops.fluids.co2Data(), 300, 800e6), ...
                "ThermoPropsMAT:OutOfRange");
        end

        function testNearCriticalBandThrows(tc)
            % CO2 near-critical exclusion band (296-316 K AND 6.6-10 MPa).
            tc.verifyError(@() thermoprops.fluids.singlePhaseForward( ...
                thermoprops.fluids.co2Data(), 305, 8e6), ...
                "ThermoPropsMAT:OutOfRange");
        end

    end

    methods (Access = private)
        function verifyMatchesDriver(tc, dataFn, fluidName, T, P)
            st = thermoprops.fluids.singlePhaseForward(dataFn(), T, P);
            for f = tc.Outputs
                ref = FluidProps(f, "T", T, "P", P, fluidName);   % full driver, SI
                tc.verifyEqual(st.(char(f)), ref, "RelTol", 1e-12, ...
                    fluidName + " " + f + " must match the full driver.");
            end
            tc.verifyEqual(st.T, T, "RelTol", 1e-12);
            tc.verifyEqual(st.P, P, "RelTol", 1e-12);
        end
    end
end
