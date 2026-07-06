classdef tWaterQ < matlab.unittest.TestCase
% tWaterQ  Validation tests for (H,P) -> vapor quality Q (TASK-005).
%
%   The new path computes Q = (H - h_f)/(h_g - h_f) at a given pressure using
%   the existing Region 4 saturation endpoints.  Validation reuses the approved
%   two-phase fixture rows (tests/fixtures/water_if97_reference.json) by
%   inverting them: feed a row's H and P back as (H,P) and recover the original
%   input Q.  No Python is invoked; only the checked-in JSON fixture is read.
%
%   Run with:
%     addpath("tpmat"); results = runtests("tests/tWaterQ.m");

    methods (TestClassSetup)
        function forceSIUnits(tc)
            % Fixtures are SI; pin the unit system and restore it afterward.
            original = thermoprops.getConfig();
            PropsConfig("setUnitSystem", "SI");
            tc.addTeardown(@() PropsConfig("setUnitSystem", original.unitSystem));
        end
    end

    methods (Test)

        % -----------------------------------------------------------------
        % 1. Self-consistency round trip: forward (P,Q)->H, inverse (H,P)->Q.
        %    Uses the model's own saturated endpoints, so Q is recovered to
        %    floating-point precision (the 1e-9 target of the task).
        % -----------------------------------------------------------------
        function testRoundTripModelSelfConsistency(tc)
            P  = [101325, 101325, 101325, 1e6, 1e6, 1e6];
            Qin = [0, 0.2, 0.5, 0, 0.8, 1];
            for k = 1:numel(P)
                H = PropsSI("H", "P", P(k), "Q", Qin(k), "Water");
                Qrec = PropsSI("Q", "H", H, "P", P(k), "Water");
                tc.verifyEqual(Qrec, Qin(k), "AbsTol", 1e-9, sprintf( ...
                    "Round-trip Q mismatch at P=%g, Q=%g (recovered %g)", ...
                    P(k), Qin(k), Qrec));
            end
        end

        % -----------------------------------------------------------------
        % 2. Reference-anchored: feed each approved two-phase fixture H back
        %    as (H,P) and recover the original input Q.  The fixture H is the
        %    CoolProp "IF97::Water" value, so the recovered Q is checked
        %    against the fixture's own input Q within the 1% fixture band.
        % -----------------------------------------------------------------
        function testInvertTwoPhaseFixtures(tc)
            data  = loadFixture(tc);
            cases = data.cases;
            seen  = 0;
            for k = 1:numel(cases)
                c = cases(k);
                % Two-phase H rows: outputKey == H, with a Q input and a P input.
                if c.outputKey ~= "H", continue, end
                [hasQ, Qin, P, ok] = extractPQ(c);
                if ~hasQ || ~ok, continue, end

                Hfix = c.expectedValue;
                Qrec = PropsSI("Q", "H", Hfix, "P", P, "Water");
                tc.verifyEqual(Qrec, Qin, "AbsTol", 1e-2, sprintf( ...
                    "Inverted fixture '%s': recovered Q=%g vs input Q=%g", ...
                    string(c.id), Qrec, Qin));
                seen = seen + 1;
            end
            tc.verifyGreaterThanOrEqual(seen, 4, ...
                "Expected at least 4 two-phase H fixture rows to invert.");
        end

        % -----------------------------------------------------------------
        % 3. Saturated endpoints map to exactly Q = 0 and Q = 1.
        % -----------------------------------------------------------------
        function testEndpointsExact(tc)
            for P = [101325, 1e6]
                hf = PropsSI("H", "P", P, "Q", 0, "Water");
                hg = PropsSI("H", "P", P, "Q", 1, "Water");
                tc.verifyEqual(PropsSI("Q", "H", hf, "P", P, "Water"), 0, ...
                    "AbsTol", 1e-12, sprintf("Saturated liquid not Q=0 at P=%g", P));
                tc.verifyEqual(PropsSI("Q", "H", hg, "P", P, "Water"), 1, ...
                    "AbsTol", 1e-12, sprintf("Saturated vapor not Q=1 at P=%g", P));
            end
        end

        % -----------------------------------------------------------------
        % 4. Single-phase (H,P) returns NaN (no exception).
        % -----------------------------------------------------------------
        function testSinglePhaseReturnsNaN(tc)
            P = 1e6;
            % Compressed-liquid enthalpy (well below h_f at 1 MPa).
            Hliq = PropsSI("H", "T", 300, "P", P, "Water");
            tc.verifyTrue(isnan(PropsSI("Q", "H", Hliq, "P", P, "Water")), ...
                "Compressed liquid (H,P) should return NaN quality.");
            % Superheated-vapor enthalpy (well above h_g at 1 MPa).
            Hvap = PropsSI("H", "T", 600, "P", P, "Water");
            tc.verifyTrue(isnan(PropsSI("Q", "H", Hvap, "P", P, "Water")), ...
                "Superheated vapor (H,P) should return NaN quality.");
        end

        % -----------------------------------------------------------------
        % 5. Pressure outside the two-phase band -> OutOfRange.
        % -----------------------------------------------------------------
        function testPressureBelowBand(tc)
            % Below the triple-point pressure there is no two-phase state and no
            % single-phase root for H=1.5e6 -> OutOfRange (no bracket).
            tc.verifyError(@() PropsSI("Q", "H", 1.5e6, "P", 500, "Water"), ...
                "ThermoPropsMAT:OutOfRange");
        end

        function testAboveBandSinglePhaseQIsNaN(tc)
            % Post-TASK-006: P above the two-phase band (16.529 MPa) is resolved
            % as a single-phase state, so the quality output is NaN (not error).
            tc.verifyTrue(isnan(PropsSI("Q", "H", 1.5e6, "P", 20e6, "Water")), ...
                "Single-phase (H,P) above the two-phase band should give NaN Q.");
        end

        % -----------------------------------------------------------------
        % 6. (H,P) with a non-Q output is now supported (TASK-006): a two-phase
        %    H at P returns the saturation temperature.
        % -----------------------------------------------------------------
        function testNonQOutputTwoPhaseT(tc)
            % H=2.0e6 at P=1 MPa is inside the dome (h_f=762683, h_g=2777120),
            % so T must be the saturation temperature ~453.0356 K.
            T = PropsSI("T", "H", 2.0e6, "P", 1e6, "Water");
            tc.verifyEqual(T, 453.0356323914666, "RelTol", 1e-9);
        end

        % -----------------------------------------------------------------
        % 7. Key order invariance: (H,P) and (P,H) agree.
        % -----------------------------------------------------------------
        function testOrderInvariant(tc)
            H = PropsSI("H", "P", 1e6, "Q", 0.3, "Water");
            a = PropsSI("Q", "H", H, "P", 1e6, "Water");
            b = PropsSI("Q", "P", 1e6, "H", H, "Water");
            tc.verifyEqual(a, b, "AbsTol", 1e-12);
        end
    end
end

% =========================================================================
% Local helpers
% =========================================================================
function data = loadFixture(tc)
    here  = fileparts(mfilename("fullpath"));
    fpath = fullfile(here, "fixtures", "water_if97_reference.json");
    tc.assertTrue(isfile(fpath), "Fixture file not found: " + fpath);
    data = jsondecode(fileread(fpath));
end

function [hasQ, Qval, Pval, ok] = extractPQ(c)
% Pull the Q and P input values from a fixture case if it is a (P,Q) row.
    hasQ = false; Qval = NaN; Pval = NaN; ok = false;
    k1 = string(c.inputKey1); k2 = string(c.inputKey2);
    if k1 == "Q", Qval = c.inputValue1; hasQ = true; end
    if k2 == "Q", Qval = c.inputValue2; hasQ = true; end
    if k1 == "P", Pval = c.inputValue1; end
    if k2 == "P", Pval = c.inputValue2; end
    ok = hasQ && ~isnan(Pval);
end
