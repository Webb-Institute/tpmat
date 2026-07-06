classdef tWaterIF97 < matlab.unittest.TestCase
% tWaterIF97  Validation tests for the native Water/IF97 model (TASK-004).
%
%   Two evidence sources:
%     1. CoolProp "IF97::Water" fixtures (tests/fixtures/water_if97_reference.json,
%        60 cases, CoolProp 7.2.0) run end-to-end through PropsSI in SI mode and
%        checked against each case's relative/absolute tolerance.
%     2. The IAPWS R7-97(2012) computer-program-verification tables (Tables 5,
%        15, 33, 35), checked directly so the implementation traces to the
%        release document independently of CoolProp.
%
%   No Python is invoked; only the checked-in JSON fixture is read.
%
%   Run with:
%     addpath("tpmat"); results = runtests("tests/tWaterIF97.m");

    properties (Constant)
        % IF97 release verification tables are printed to ~9 significant
        % figures; a correct implementation matches them tightly.  Region 3
        % involves an internal density iteration, so a slightly looser bound.
        ReleaseRelTol   = 1e-7;
        ReleaseRelTolR3 = 1e-6;
    end

    methods (TestClassSetup)
        function forceSIUnits(tc)
            % All fixtures and release tables are SI; pin the unit system and
            % restore the user's configuration afterward.
            original = thermoprops.getConfig();
            PropsConfig("setUnitSystem", "SI");
            tc.addTeardown(@() PropsConfig("setUnitSystem", original.unitSystem));
        end
    end

    methods (Test)

        % -----------------------------------------------------------------
        % 1. CoolProp fixture cases (data-driven)
        % -----------------------------------------------------------------
        function testFixtureCases(tc)
            data = loadFixture(tc);
            cases = data.cases;
            for k = 1:numel(cases)
                c = cases(k);
                computed = PropsSI(c.outputKey, ...
                                   c.inputKey1, c.inputValue1, ...
                                   c.inputKey2, c.inputValue2, "Water");
                expected = c.expectedValue;
                relTol = c.relativeTolerance;
                absTol = c.absoluteTolerance;   % [] when JSON null

                relErr = abs(computed - expected) / abs(expected);
                absErr = abs(computed - expected);
                if ~isempty(absTol)
                    pass = (relErr <= relTol) || (absErr <= absTol);
                else
                    pass = relErr <= relTol;
                end

                tc.verifyTrue(pass, sprintf( ...
                    "Fixture case '%s' out of tolerance: computed=%.10g, " + ...
                    "expected=%.10g, relErr=%.3e (relTol=%.1e), absErr=%.3e", ...
                    string(c.id), computed, expected, relErr, relTol, absErr));
            end
        end

        % -----------------------------------------------------------------
        % 2a. Release Table 5 — Region 1 verification (Eq.(7))
        % -----------------------------------------------------------------
        function testReleaseRegion1(tc)
            % {T[K], P[Pa], v[m^3/kg], h[J/kg], u[J/kg], s[J/kgK], cp[J/kgK]}
            rows = {
                300, 3e6,  0.100215168e-2, 0.115331273e6, 0.112324818e6, 0.392294792e3, 0.417301218e4
                300, 80e6, 0.971180894e-3, 0.184142828e6, 0.106448356e6, 0.368563852e3, 0.401008987e4
                500, 3e6,  0.120241800e-2, 0.975542239e6, 0.971934985e6, 0.258041912e4, 0.465580682e4
            };
            tc.checkSinglePhaseTable(rows, tc.ReleaseRelTol, "Region 1");
        end

        % -----------------------------------------------------------------
        % 2b. Release Table 15 — Region 2 verification (Eq.(15))
        % -----------------------------------------------------------------
        function testReleaseRegion2(tc)
            rows = {
                300, 0.0035e6, 0.394913866e2, 0.254991145e7, 0.241169160e7, 0.852238967e4, 0.191300162e4
                700, 0.0035e6, 0.923015898e2, 0.333568375e7, 0.301262819e7, 0.101749996e5, 0.208141274e4
                700, 30e6,     0.542946619e-2,0.263149474e7, 0.246861076e7, 0.517540298e4, 0.103505092e5
            };
            tc.checkSinglePhaseTable(rows, tc.ReleaseRelTol, "Region 2");
        end

        % -----------------------------------------------------------------
        % 2c. Release Table 33 — Region 3 verification (Eq.(28))
        % -----------------------------------------------------------------
        function testReleaseRegion3(tc)
            % Table 33 is parameterized by (T, rho); we feed the tabulated P and
            % verify D recovers rho (tests the density solver) plus h,u,s,cp.
            % {T[K], rho[kg/m^3], P[Pa], h, u, s, cp}
            rows = {
                650, 500, 0.255837018e8, 0.186343019e7, 0.181226279e7, 0.405427273e4, 0.138935717e5
                650, 200, 0.222930643e8, 0.237512401e7, 0.226365868e7, 0.485438792e4, 0.446579342e5
                750, 500, 0.783095639e8, 0.225868845e7, 0.210206932e7, 0.446971906e4, 0.634165359e4
            };
            relTol = tc.ReleaseRelTolR3;
            for i = 1:size(rows,1)
                T = rows{i,1}; rho = rows{i,2}; P = rows{i,3};
                tc.verifyEqual(PropsSI("D","T",T,"P",P,"Water"), rho, "RelTol", relTol, ...
                    sprintf("Region 3 D at T=%g, P=%g", T, P));
                tc.verifyEqual(PropsSI("H","T",T,"P",P,"Water"), rows{i,4}, "RelTol", relTol, ...
                    sprintf("Region 3 H at T=%g, P=%g", T, P));
                tc.verifyEqual(PropsSI("U","T",T,"P",P,"Water"), rows{i,5}, "RelTol", relTol, ...
                    sprintf("Region 3 U at T=%g, P=%g", T, P));
                tc.verifyEqual(PropsSI("S","T",T,"P",P,"Water"), rows{i,6}, "RelTol", relTol, ...
                    sprintf("Region 3 S at T=%g, P=%g", T, P));
                tc.verifyEqual(PropsSI("C","T",T,"P",P,"Water"), rows{i,7}, "RelTol", relTol, ...
                    sprintf("Region 3 cp at T=%g, P=%g", T, P));
            end
        end

        % -----------------------------------------------------------------
        % 2d. Release Table 35 — Region 4 saturation (Eq.(30)/(31))
        % -----------------------------------------------------------------
        function testReleaseRegion4Saturation(tc)
            % psat(T) from Table 35; inverted here via Tsat through (P,Q).
            % {T[K], psat[Pa]}
            rows = {
                300, 0.353658941e4
                500, 0.263889776e7
                600, 0.123443146e8
            };
            for i = 1:size(rows,1)
                T = rows{i,1}; ps = rows{i,2};
                % Tsat(psat(T)) must return T (Eqs.(30),(31) are mutually consistent).
                tc.verifyEqual(PropsSI("T","P",ps,"Q",0,"Water"), T, "RelTol", 1e-6, ...
                    sprintf("Saturation Tsat at p=%g", ps));
            end
        end

        % -----------------------------------------------------------------
        % 3. Error behavior
        % -----------------------------------------------------------------
        function testUnsupportedInputPair(tc)
            % (H,Q) — quality paired with a non-pressure/temperature key — is
            % not an implemented input pair.
            tc.verifyError(@() PropsSI("D","H",2.0e6,"Q",0.5,"Water"), ...
                "ThermoPropsMAT:UnsupportedInputPair");
        end

        function testOutOfRangeTemperature(tc)
            tc.verifyError(@() PropsSI("H","T",2000,"P",1e6,"Water"), ...
                "ThermoPropsMAT:OutOfRange");
        end

        function testTwoPhaseQualityMixingOrderInvariant(tc)
            % (P,Q) and (Q,P) must give identical results.
            a = PropsSI("H","P",101325,"Q",0.5,"Water");
            b = PropsSI("H","Q",0.5,"P",101325,"Water");
            tc.verifyEqual(a, b, "RelTol", 1e-12);
        end
    end

    methods (Access = private)
        function checkSinglePhaseTable(tc, rows, relTol, label)
            % rows columns: {T, P, v, h, u, s, cp}
            for i = 1:size(rows,1)
                T = rows{i,1}; P = rows{i,2};
                vExp = rows{i,3};
                tc.verifyEqual(PropsSI("D","T",T,"P",P,"Water"), 1/vExp, "RelTol", relTol, ...
                    sprintf("%s D at T=%g, P=%g", label, T, P));
                tc.verifyEqual(PropsSI("H","T",T,"P",P,"Water"), rows{i,4}, "RelTol", relTol, ...
                    sprintf("%s H at T=%g, P=%g", label, T, P));
                tc.verifyEqual(PropsSI("U","T",T,"P",P,"Water"), rows{i,5}, "RelTol", relTol, ...
                    sprintf("%s U at T=%g, P=%g", label, T, P));
                tc.verifyEqual(PropsSI("S","T",T,"P",P,"Water"), rows{i,6}, "RelTol", relTol, ...
                    sprintf("%s S at T=%g, P=%g", label, T, P));
                tc.verifyEqual(PropsSI("C","T",T,"P",P,"Water"), rows{i,7}, "RelTol", relTol, ...
                    sprintf("%s cp at T=%g, P=%g", label, T, P));
            end
        end
    end
end

% =========================================================================
% Local helper
% =========================================================================
function data = loadFixture(tc)
    here = fileparts(mfilename("fullpath"));
    fpath = fullfile(here, "fixtures", "water_if97_reference.json");
    tc.assertTrue(isfile(fpath), "Fixture file not found: " + fpath);
    raw = fileread(fpath);
    data = jsondecode(raw);
end
