classdef tWaterInversionRoots < matlab.unittest.TestCase
% tWaterInversionRoots  Regression tests for false roots in water lookups.
%
%   Properties jump between liquid and vapor at the saturation line, and fzero
%   converges on that jump as if it were a root.  A water lookup must return a
%   state that matches both inputs, or raise OutOfRange.  Dense Region 3 liquid
%   just above 623.15 K must also resolve, because a failed density solve there
%   is what sent these lookups to the jump.  The last tests cover valid lookups
%   that a plain bracket misses because the property turns over.
%
%   Run with:
%     addpath("tpmat"); results = runtests("tests/tWaterInversionRoots.m");

    methods (TestClassSetup)
        function forceSIUnits(tc)
            original = thermoprops.getConfig();
            PropsConfig("setUnitSystem", "SI");
            tc.addTeardown(@() PropsConfig("setUnitSystem", original.unitSystem));
        end
    end

    methods (Test)
        function testDenseLiquidForward(tc)
            % Plain (T,P) liquid states, from just above psat to 100 MPa.
            for T = [623.2, 624, 630, 635]
                psat = PropsSI("P", "T", T, "Q", 0, "Water");
                rhoL = PropsSI("D", "T", T, "Q", 0, "Water");
                last = rhoL * (1 - 1e-6);
                for P = [psat * (1 + 1e-6), 20e6, 23e6, 50e6, 100e6]
                    D = PropsSI("D", "T", T, "P", P, "Water");
                    tc.verifyGreaterThan(D, last, sprintf("T=%g P=%g", T, P));
                    last = D;
                end
                tc.verifyLessThan(last, 780, sprintf("T=%g at 100 MPa", T));
            end
        end

        function testDensityAtSaturationPressure(tc)
            % Pressures within round-off of psat must give a saturated density.
            for T = [624, 630, 640]
                psat = PropsSI("P", "T", T, "Q", 0, "Water");
                rhoL = PropsSI("D", "T", T, "Q", 0, "Water");
                rhoV = PropsSI("D", "T", T, "Q", 1, "Water");
                for k = -4:4
                    D = PropsSI("D", "T", T, "P", psat + k * eps(psat), "Water");
                    err = min(abs(D / rhoL - 1), abs(D / rhoV - 1));
                    tc.verifyLessThan(err, 1e-6, sprintf("T=%g K, k=%d", T, k));
                end
            end
        end

        function testRegion3LiquidRoundTrips(tc)
            % (D,H), (D,S) and (D,U) used to return a state 5 to 8 K too hot,
            % with no error.
            states = {[630, 18e6], [630, 23e6], [626, 50e6]};
            pairs  = ["D","H"; "D","S"; "D","U"; "P","D"; "P","H"; "T","D"; "T","S"];
            for s = 1:numel(states)
                T = states{s}(1);  P = states{s}(2);
                X = struct("T", T, "P", P);
                for key = ["D", "H", "S", "U"]
                    X.(key) = PropsSI(key, "T", T, "P", P, "Water");
                end
                for i = 1:size(pairs, 1)
                    a = pairs(i, 1);  b = pairs(i, 2);
                    label = sprintf("(%s,%s) at T=%g P=%g", a, b, T, P);
                    tc.verifyEqual(PropsSI("T", a, X.(a), b, X.(b), "Water"), T, ...
                        "RelTol", 1e-6, label);
                    tc.verifyEqual(PropsSI("P", a, X.(a), b, X.(b), "Water"), P, ...
                        "RelTol", 1e-4, label);
                end
            end
        end

        function testColdWaterDensity(tc)
            % Density peaks near 277 K, so it rises above its 273.15 K value.
            for P = [1e3, 1e5, 1e6]
                for T = [278, 280]
                    D = PropsSI("D", "T", T, "P", P, "Water");
                    tc.verifyEqual(PropsSI("T", "P", P, "D", D, "Water"), T, ...
                        "RelTol", 1e-6, sprintf("T=%g P=%g", T, P));
                end
            end
            tc.verifyError(@() PropsSI("T", "P", 1e5, "D", 1001, "Water"), ...
                "ThermoPropsMAT:OutOfRange");
        end

        function testLiquidEnthalpyPastMinimum(tc)
            % At 600 K, H falls and then rises with P, so two pressures match.
            % The lower one is returned.
            H = PropsSI("H", "T", 600, "P", 90e6, "Water");
            P = PropsSI("P", "T", 600, "H", H, "Water");
            tc.verifyLessThanOrEqual(P, 90e6 * (1 + 1e-6));
            tc.verifyEqual(PropsSI("H", "T", 600, "P", P, "Water"), H, "RelTol", 1e-8);
            tc.verifyError(@() PropsSI("P", "T", 600, "H", 1.4e6, "Water"), ...
                "ThermoPropsMAT:OutOfRange");
        end

        function testEnthalpyAtLowestTemperature(tc)
            % Liquid H at 273.15 K is within 0.2 kJ/kg of the jump for small P.
            for P = [1e5, 1e7, 60e6]
                H = PropsSI("H", "T", 273.15, "P", P, "Water");
                tc.verifyEqual(PropsSI("P", "T", 273.15, "H", H, "Water"), P, ...
                    "RelTol", 1e-6, sprintf("P=%g", P));
            end
        end

        function testTwoUnknownPairsAtTheEdges(tc)
            % Cold compressed liquid, and steam below the triple-point pressure.
            for state = {[274, 10e6], [274, 60e6], [300, 100]}
                T = state{1}(1);  P = state{1}(2);
                D = PropsSI("D", "T", T, "P", P, "Water");
                H = PropsSI("H", "T", T, "P", P, "Water");
                tc.verifyEqual(PropsSI("T", "D", D, "H", H, "Water"), T, ...
                    "RelTol", 1e-6, sprintf("T=%g P=%g", T, P));
            end
        end

        function testTwoUnknownPairAtPressureLimit(tc)
            H = PropsSI("H", "T", 860, "P", 100e6, "Water");
            S = PropsSI("S", "T", 860, "P", 100e6, "Water");
            tc.verifyEqual(PropsSI("T", "H", H, "S", S, "Water"), 860, "RelTol", 1e-6);
        end
    end
end
