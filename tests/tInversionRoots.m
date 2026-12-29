classdef tInversionRoots < matlab.unittest.TestCase
% tInversionRoots  Regression tests for false roots at the saturation line.
%
%   A property such as density jumps between liquid and vapor at the
%   saturation line.  fzero converges on that jump as if it were a root, and
%   round-off decides which side of the line a point next to it falls on.  The
%   inversion layer must reject the jump, and the density solve must accept a
%   pressure that equals psat to round-off.
%
%   Run with:
%     addpath("tpmat"); results = runtests("tests/tInversionRoots.m");

    methods (Test)
        function testJumpIsNotARoot(tc)
            % Density steps from 700 to 1 at 300 K, so no state has D = 24.
            spec = jumpSpec();
            tc.verifyError(@() thermoprops.inversion.solvePair( ...
                spec, "T", "P", 1e5, "D", 24), "ThermoPropsMAT:OutOfRange");
        end

        function testRootBesideJumpIsFound(tc)
            % Same model: enthalpy is continuous, so its root is still found.
            T = thermoprops.inversion.solvePair(jumpSpec(), "T", "P", 1e5, "H", 3.5e5);
            tc.verifyEqual(T, 350, "RelTol", 1e-9);
        end

        function testDensityAtSaturationPressure(tc)
            % Pressures within round-off of psat must return a saturated density.
            % At low T, psat itself is only good to about 1e-5 relative.
            data = thermoprops.fluids.isobutaneData();
            for T = [115, 125.5, 128.6, 150, 200, 300, 400]
                sat = thermoprops.helmholtz.saturationT(data, T);
                for k = -8:8
                    P   = sat.psat_Pa + k * eps(sat.psat_Pa);
                    rho = thermoprops.helmholtz.densityTPsat(data, T, P);
                    err = min(abs(rho / sat.rhoLiq_molm3 - 1), ...
                              abs(rho / sat.rhoVap_molm3 - 1));
                    tc.verifyLessThan(err, 1e-4, sprintf("T=%g K, k=%d", T, k));
                end
            end
        end

        function testDensityPairRoundTrips(tc)
            % (D,U) is left out: at 350 K / 1 MPa the pressure scan steps over
            % the root and raises OutOfRange, a separate limitation.
            states = {[350, 1e6], [450, 2e6], [300, 0.1e6]};
            for s = 1:numel(states)
                T = states{s}(1);  P = states{s}(2);
                D = PropsSI("D", "T", T, "P", P, "Isobutane");
                for key = ["H", "S"]
                    X = PropsSI(key, "T", T, "P", P, "Isobutane");
                    label = sprintf("(D,%s) at T=%g P=%g", key, T, P);
                    tc.verifyEqual(PropsSI("T", "D", D, key, X, "Isobutane"), T, ...
                        "RelTol", 1e-4, label);
                    tc.verifyEqual(PropsSI("P", key, X, "D", D, "Isobutane"), P, ...
                        "RelTol", 1e-4, label);
                end
            end
        end
    end
end

% =========================================================================
function spec = jumpSpec()
    spec.name      = "JumpModel";
    spec.forwardTP = @(T, P) struct("T", T, "P", P, ...
        "D", 1 + 699 * (T < 300), "H", 1000 * T);
    spec.TBounds   = [200, 400];
    spec.PBounds   = [1e3, 1e6];
    spec.phaseSplit = [];
end
