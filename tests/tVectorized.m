classdef tVectorized < matlab.unittest.TestCase
% tVectorized  Tests for vectorized (column-vector) PropsSI calls (TASK-030).
%
%   PropsSI accepts equal-length column vectors for the two input VALUES and
%   returns a column vector evaluated element-wise.  outputKey, the input keys,
%   and fluidName remain scalar.  There is no broadcasting: the two value
%   vectors must have the same length (scalar+vector is rejected), per the
%   owner decision recorded in TASKS.md TASK-030.
%
%   Tests cover:
%     - Vector result equals element-wise scalar calls (Water and Nitrogen).
%     - Output is a column vector matching the input length.
%     - Scalar inputs still return a scalar (no API break).
%     - A length-1 vector equals the scalar call.
%     - Mixed-length vectors -> InvalidInputValue.
%     - Scalar + vector (broadcast attempt) -> InvalidInputValue.
%     - A non-finite element in a vector -> InvalidInputValue.
%     - USCS vector call equals element-wise USCS scalar calls (round trip).
%
%   Run with:
%     addpath("tpmat"); results = runtests("tests/tVectorized.m");

    methods (TestMethodSetup)
        function resetConfig(tc) %#ok<MANU>
            % Ensure SI mode before each test (avoid USCS leakage between tests).
            PropsConfig("reset");
        end
    end

    methods (Test)

        % =====================================================================
        % Vector result matches element-wise scalar calls
        % =====================================================================

        function testVectorMatchesScalarWater(tc)
            % Single-phase (T,P) Water states evaluated as a vector must match
            % the corresponding scalar calls exactly (same code path per element).
            Tv = [300; 500; 700];          % R1 liquid, R2 superheated, R2 superheated
            Pv = [1e6;  1e6;  1e6];
            hv = PropsSI("H", "T", Tv, "P", Pv, "Water");
            for i = 1:numel(Tv)
                tc.verifyEqual(hv(i), PropsSI("H", "T", Tv(i), "P", Pv(i), "Water"), ...
                    "Vector element must equal the scalar call.");
            end
        end

        function testVectorMatchesScalarNitrogen(tc)
            % A framework fluid (Nitrogen) must vectorize identically.
            Tv = [300; 400; 500];          % single-phase gas at 1 MPa
            Pv = [1e6;  1e6;  1e6];
            dv = PropsSI("D", "T", Tv, "P", Pv, "Nitrogen");
            for i = 1:numel(Tv)
                tc.verifyEqual(dv(i), PropsSI("D", "T", Tv(i), "P", Pv(i), "Nitrogen"), ...
                    "Nitrogen vector element must equal the scalar call.");
            end
        end

        % =====================================================================
        % Shape contract
        % =====================================================================

        function testReturnsColumnVector(tc)
            Tv = [300; 500; 700];
            Pv = [1e6;  1e6;  1e6];
            hv = PropsSI("H", "T", Tv, "P", Pv, "Water");
            tc.verifyEqual(size(hv), [3 1], ...
                "Vector input must return a column vector of the same length.");
        end

        function testScalarReturnsScalar(tc)
            % Regression: scalar inputs must still return a scalar (no API break).
            h = PropsSI("H", "T", 500, "P", 1e6, "Water");
            tc.verifyTrue(isscalar(h), "Scalar inputs must return a scalar.");
        end

        function testLengthOneVectorEqualsScalar(tc)
            hVec = PropsSI("H", "T", 500, "P", 1e6, "Water");        % scalar
            hOne = PropsSI("H", "T", [500], "P", [1e6], "Water");    %#ok<NBRAK2>
            tc.verifyTrue(isscalar(hOne));
            tc.verifyEqual(hOne, hVec);
        end

        % =====================================================================
        % Equal-length requirement (no broadcasting)
        % =====================================================================

        function testMixedLengthVectorsError(tc)
            tc.verifyError( ...
                @() PropsSI("H", "T", [300; 500; 700], "P", [1e6; 1e6], "Water"), ...
                "ThermoPropsMAT:InvalidInputValue");
        end

        function testScalarPlusVectorError(tc)
            % Scalar + vector is a length mismatch (1 vs 3): no broadcasting.
            tc.verifyError( ...
                @() PropsSI("H", "T", [300; 500; 700], "P", 1e6, "Water"), ...
                "ThermoPropsMAT:InvalidInputValue");
        end

        function testNonFiniteElementError(tc)
            tc.verifyError( ...
                @() PropsSI("H", "T", [300; NaN; 700], "P", [1e6; 1e6; 1e6], "Water"), ...
                "ThermoPropsMAT:InvalidInputValue");
            tc.verifyError( ...
                @() PropsSI("H", "T", [300; 500; 700], "P", [1e6; Inf; 1e6], "Water"), ...
                "ThermoPropsMAT:InvalidInputValue");
        end

        % =====================================================================
        % USCS vector round trip
        % =====================================================================

        function testUSCSVectorRoundTrip(tc)
            % USCS is selected via the FluidProps per-call 7th argument (TASK-036);
            % the vector path must honour it and match element-wise scalar calls.
            Tv = [540; 900; 1260];     % degR  (300, 500, 700 K)
            Pv = [145; 145; 145];      % psia
            hv = FluidProps("H", "T", Tv, "P", Pv, "Water", "US");
            tc.verifyEqual(size(hv), [3 1]);
            for i = 1:numel(Tv)
                tc.verifyEqual(hv(i), FluidProps("H", "T", Tv(i), "P", Pv(i), "Water", "US"), ...
                    "USCS vector element must equal the USCS scalar call.");
            end
        end

    end
end
