classdef tInversionCoverage < matlab.unittest.TestCase
% tInversionCoverage  Valid states must resolve from two non-(T,P) properties.
%
%   For every fluid that uses thermoprops.inversion.solvePair, properties are
%   computed at a known (T,P) and looked up again from pairs drawn from
%   {D,H,S,U}.  States beside the saturation line and in the dense region are
%   included, because a coarse search steps over them and reports a valid state
%   as ThermoPropsMAT:OutOfRange.  States that really are out of range must
%   still raise that error.
%
%   Run with:
%     addpath("tpmat"); results = runtests("tests/tInversionCoverage.m");

    properties (TestParameter)
        fluid = {"Air", "Ammonia", "CarbonDioxide", "Isobutane", "Nitrogen", ...
                 "Propane", "R12", "R1234yf", "R1234ze", "R134a", "R143a", ...
                 "R152a", "R22", "R23", "R32"};
    end

    methods (TestClassSetup)
        function addToPath(~)
            here = fileparts(mfilename("fullpath"));
            addpath(fullfile(here, "..", "tpmat"));
        end
    end

    methods (Test)
        function testPairsResolve(tc, fluid)
            fn = str2func("thermoprops.fluids." + fluid);
            [Tc, pBub, pDew, Tmax] = saturationOf(fluid);
            Thot = min(1.1 * Tc, Tmax);
            Tsub = 0.85 * Tc;
            states = [Tsub,      0.5 * pDew(Tsub); ...    % superheated vapor
                      Tsub,      0.98 * pDew(Tsub); ...   % vapor beside the dome
                      Tsub,      1.02 * pBub(Tsub); ...   % liquid beside the dome
                      Tsub,      10e6; ...                % compressed liquid
                      Thot,      1e5; ...                 % dilute gas
                      Thot,      10e6];                   % dense supercritical
            pairs = ["D","H"; "D","S"; "D","U"; "H","S"; "S","U"];
            for i = 1:size(states, 1)
                T = states(i, 1);  P = states(i, 2);
                for j = 1:size(pairs, 1)
                    a = pairs(j, 1);  b = pairs(j, 2);
                    va = fn(a, "T", T, "P", P);
                    vb = fn(b, "T", T, "P", P);
                    label = sprintf("%s (%s,%s) at T=%.6g K, P=%.6g Pa", ...
                                    fluid, a, b, T, P);
                    tc.verifyEqual(fn("T", a, va, b, vb), T, "RelTol", 1e-6, label);
                    tc.verifyEqual(fn("P", b, vb, a, va), P, "RelTol", 1e-4, label);
                end
            end
        end

        function testOutOfRangeStillRaised(tc, fluid)
            fn = str2func("thermoprops.fluids." + fluid);
            [Tc, pBub, pDew] = saturationOf(fluid);
            T  = 0.85 * Tc;
            id = "ThermoPropsMAT:OutOfRange";
            Dv = fn("D", "T", T, "P", 0.98 * pDew(T));
            Dl = fn("D", "T", T, "P", 1.02 * pBub(T));
            Uv = fn("U", "T", T, "P", 0.98 * pDew(T));
            Ul = fn("U", "T", T, "P", 1.02 * pBub(T));
            % Two-phase mixture: no single-phase state has this (D,U) or (T,D).
            Dm = 2 / (1 / Dv + 1 / Dl);
            tc.verifyError(@() fn("T", "D", Dm, "U", (Uv + Ul) / 2), id);
            tc.verifyError(@() fn("P", "T", T, "D", Dm), id);
            % Hotter than any supported state, colder than any supported state,
            % and denser than the model allows.
            tc.verifyError(@() fn("T", "D", Dv, "U", Uv + 1e8), id);
            tc.verifyError(@() fn("T", "D", Dv, "U", Ul - 1e8), id);
            tc.verifyError(@() fn("T", "D", 1e5, "U", Ul), id);
        end

        function testPressureLimitStillApplies(tc)
            % 700 kg/m^3 isobutane at 500 K needs far more than the 35 MPa limit.
            % The equation of state gives a value there, but it must not be used.
            data = thermoprops.fluids.isobutaneData();
            st = thermoprops.helmholtz.propsTRho(data, 500, 700 / data.M_kgmol);
            tc.assertGreaterThan(st.P, data.Pmax_Pa);
            for key = ["H", "S", "U"]
                tc.verifyError(@() PropsSI("T", "D", 700, key, st.(key), "Isobutane"), ...
                    "ThermoPropsMAT:OutOfRange");
            end
        end

        function testEnvelopeLimitsResolve(tc)
            % States on the upper temperature or pressure limit are supported.
            data   = thermoprops.fluids.isobutaneData();
            states = [data.Tmax_K, 1e6; data.Tmax_K, data.Pmax_Pa; 450, data.Pmax_Pa];
            pairs  = ["D","H"; "D","U"; "H","S"; "S","U"; "T","D"; "P","H"];
            for i = 1:size(states, 1)
                T = states(i, 1);  P = states(i, 2);
                for j = 1:size(pairs, 1)
                    a = pairs(j, 1);  b = pairs(j, 2);
                    va = PropsSI(a, "T", T, "P", P, "Isobutane");
                    vb = PropsSI(b, "T", T, "P", P, "Isobutane");
                    tc.verifyEqual(PropsSI("P", a, va, b, vb, "Isobutane"), P, ...
                        "RelTol", 1e-5, sprintf("(%s,%s) T=%g P=%g", a, b, T, P));
                end
            end
        end

        function testEnthalpyTurningPoint(tc)
            % At fixed T, dense-fluid enthalpy falls and then rises with
            % pressure.  Near the turning point two pressures match closely, and
            % either one is a correct answer.
            cases = {"Propane", 406.88, 20e6; "Ammonia", 321.53, 1.988e6; ...
                     "R152a", 500, 52.2e6; "R1234yf", 375.21, 20e6};
            for i = 1:size(cases, 1)
                [name, T, P] = cases{i, :};
                H  = PropsSI("H", "T", T, "P", P, name);
                P2 = PropsSI("P", "T", T, "H", H, name);
                tc.verifyEqual(PropsSI("H", "T", T, "P", P2, name), H, ...
                    "RelTol", 1e-8, name);
            end
            % Below the enthalpy minimum there is no state.
            tc.verifyError(@() PropsSI("P", "T", 406.88, "H", ...
                PropsSI("H", "T", 406.88, "P", 20e6, "Propane") - 5e4, "Propane"), ...
                "ThermoPropsMAT:OutOfRange");
        end

        function testSaturatedStatesResolve(tc)
            % Saturated liquid and vapor lie exactly on the edge of the
            % single-phase range.
            for T = [130, 250, 350, 400]
                for Q = [0, 1]
                    H = PropsSI("H", "T", T, "Q", Q, "Isobutane");
                    S = PropsSI("S", "T", T, "Q", Q, "Isobutane");
                    tc.verifyEqual(PropsSI("T", "H", H, "S", S, "Isobutane"), T, ...
                        "RelTol", 1e-5, sprintf("(H,S) T=%g Q=%d", T, Q));
                    D = PropsSI("D", "T", T, "Q", Q, "Isobutane");
                    for key = ["H", "S", "U"]
                        X = PropsSI(key, "T", T, "Q", Q, "Isobutane");
                        tc.verifyEqual(PropsSI("T", "D", D, key, X, "Isobutane"), T, ...
                            "RelTol", 1e-5, sprintf("(D,%s) T=%g Q=%d", key, T, Q));
                    end
                end
            end
        end
    end
end

% =========================================================================
function [Tc, pBub, pDew, Tmax] = saturationOf(fluid)
% Critical temperature, saturation pressures (bubble and dew differ for Air), and
% the highest supported temperature.
    if fluid == "Air"
        d    = thermoprops.fluids.airData();
        Tc   = d.T_reducing_K;
        Tmax = d.Tmax_K;
        pBub = @(T) thermoprops.helmholtz.ancillaries(d, T).pBubble_Pa;
        pDew = @(T) thermoprops.helmholtz.ancillaries(d, T).pDew_Pa;
        return
    end
    if fluid == "CarbonDioxide", file = "co2"; else, file = lower(fluid); end
    d    = thermoprops.fluids.(file + "Data")();
    Tc   = d.Tc_K;
    Tmax = d.Tmax_K;
    pBub = @(T) thermoprops.helmholtz.saturationT(d, T).psat_Pa;
    pDew = pBub;
end
