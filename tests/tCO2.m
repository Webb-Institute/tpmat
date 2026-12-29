classdef tCO2 < matlab.unittest.TestCase
% tCO2  Validation tests for the native CarbonDioxide model (TASK-013).
%
%   Validates thermoprops.fluids.CarbonDioxide (Span & Wagner 1996 pure-fluid
%   Helmholtz EOS, evaluated through the data-driven thermoprops.helmholtz
%   engine) on several levels:
%
%   1. Reference fixtures — all CoolProp "HEOS::CarbonDioxide" cases in
%      tests/fixtures/co2_spanwagner1996_reference.json through the public
%      PropsSI chain at the owner-approved <=1% band, plus the critical-region
%      cases (296-316 K, 6.6-10 MPa, top of the dome) in
%      tests/fixtures/co2_criticalregion_reference.json at 1e-6 relative.
%
%   2. Literal CoolProp anchors — hardcoded CoolProp 7.2.0 values that guard
%      the coefficient transcription independently of the JSON file, including
%      the IIR reference-state datum.
%
%   3. Critical region — residual derivatives including the nonanalytic terms,
%      and the small critical-point guard that still raises OutOfRange.
%
%   4. Quality / two-phase contract — Q output, two-phase handoff, single-phase
%      Q = NaN, cp undefined on the dome.
%
%   5. Inversion round trips — anchored and two-unknown self-consistency.
%
%   6. Error contract, aliases.
%
%   No Python is invoked; only the checked-in JSON fixture is read.
%
%   Run with:
%     addpath("tpmat"); results = runtests("tests/tCO2.m");

    methods (TestClassSetup)
        function forceSIUnits(tc)
            original = thermoprops.getConfig();
            PropsConfig("setUnitSystem", "SI");
            tc.addTeardown(@() PropsConfig("setUnitSystem", original.unitSystem));
        end
    end

    methods (Test)

        % =================================================================
        % 1. CoolProp "HEOS::CarbonDioxide" fixture cases through PropsSI (SI)
        % =================================================================
        function testFixtureCases(tc)
            verifyFixture(tc, "co2_spanwagner1996_reference.json");
        end

        function testCriticalRegionFixtureCases(tc)
            % Forward, saturation and inversion states in the region that needs
            % the nonanalytic terms (cp up to ~5e7 J/(kg*K) here).
            verifyFixture(tc, "co2_criticalregion_reference.json");
        end

        % =================================================================
        % 2. Literal CoolProp anchors (transcription + datum guard)
        % =================================================================
        function testLiteralAnchors(tc)
            % CoolProp 7.2.0 "HEOS::CarbonDioxide" values.
            tc.verifyEqual(PropsSI("D","T",300,"P",1e6,"CarbonDioxide"), 18.57938, ...
                "RelTol", 1e-4, "Gas density 300 K / 1 MPa");
            tc.verifyEqual(PropsSI("D","T",250,"P",10e6,"CarbonDioxide"), 1076.420, ...
                "RelTol", 1e-4, "Liquid density 250 K / 10 MPa");
            tc.verifyEqual(PropsSI("C","T",350,"P",20e6,"CarbonDioxide"), 2620.741, ...
                "RelTol", 1e-3, "cp 350 K / 20 MPa (supercritical)");
            % Saturation pressure from the Maxwell solver.
            tc.verifyEqual(PropsSI("P","T",270,"Q",0.0,"CarbonDioxide"), 3203347, ...
                "RelTol", 1e-4, "psat(270 K)");
            % IIR reference datum: H = 200 kJ/kg for saturated liquid at 273.15 K.
            tc.verifyEqual(PropsSI("H","T",273.15,"Q",0.0,"CarbonDioxide"), 200000, ...
                "RelTol", 1e-4, "IIR datum H at 273.15 K sat liquid");
        end

        % =================================================================
        % 3. Critical region (nonanalytic terms) and the critical-point guard
        % =================================================================
        function testResidualDerivativesHighPrecision(tc)
            % alpha^r and its derivatives against 60-digit numerical
            % differentiation of the published functional form (all 42 terms).
            % delta = 1 exercises the point where a form dividing by delta-1
            % would return NaN.
            % Columns: delta tau  ar  ar_d  ar_dd  ar_t  ar_tt  ar_dt
            ref = [ ...
                0.9  1.01  -0.9299784478048 -0.7926673768912 0.5093382090353 -2.337131118555 -19.60869193355 -2.35563951608
                1.05 0.999 -1.015363758523  -0.7017677156439 0.430836837781  -2.472218271511 -6.948304700167 -1.561315377294
                1.0  0.98  -0.9351171595998 -0.6919762165857 0.423581668604  -2.313909990328 -3.137731286121 -1.689557811693
                1.3  0.97  -1.096897910912  -0.5587096146449 0.3764878060898 -2.768688274882 -2.109273910769 -1.582397916853
                0.6  1.03  -0.7018547434218 -1.003335951372  0.4954883969298 -1.698992115581 -6.993680373379 -3.142830501291];
            data = thermoprops.fluids.co2Data();
            for k = 1:size(ref, 1)
                got = cell(1, 6);
                [got{:}] = thermoprops.helmholtz.alphaRDerivs(data, ref(k,1), ref(k,2));
                tc.verifyEqual([got{:}], ref(k, 3:8), "RelTol", 1e-10, ...
                    sprintf("delta = %g, tau = %g", ref(k,1), ref(k,2)));
            end
        end

        function testResidualFiniteAtCriticalPoint(tc)
            % Delta = 0 exactly: no NaN/Inf, and p(Tc, rhoc) = pc of the EOS.
            data = thermoprops.fluids.co2Data();
            st = thermoprops.helmholtz.propsTRho(data, data.Tc_K, data.rhoc_molm3);
            tc.verifyEqual(st.P, 7377298.373, "RelTol", 1e-9);
            tc.verifyTrue(all(isfinite([st.H, st.S, st.U])));
        end

        function testCriticalPointGuard(tc)
            % 304.127-304.129 K AND 7.3771-7.3775 MPa: all queries fail.
            oor = "ThermoPropsMAT:OutOfRange";
            tc.verifyError(@() PropsSI("D","T",304.1282,"P",7.3773e6,"CarbonDioxide"), oor);
            tc.verifyError(@() PropsSI("C","T",304.128,"P",7.3772e6,"CarbonDioxide"), oor);
            tc.verifyError(@() PropsSI("H","T",304.128,"Q",0.5,"CarbonDioxide"), oor);
            % The last ~20 Pa below pc has no usable saturation bracket.
            tc.verifyError(@() PropsSI("T","P",7377295,"Q",0.5,"CarbonDioxide"), oor);
            % A two-phase enthalpy at that pressure must not come back as a
            % single-phase state.
            tc.verifyError(@() PropsSI("D","P",7377295,"H",332e3,"CarbonDioxide"), oor);
        end

        function testTwoPhaseHandoffNearCritical(tc)
            % (P,X) inside the dome 0.1 K below Tc recovers T and Q.
            T = 304.0;  Q = 0.4;
            P = PropsSI("P","T",T,"Q",Q,"CarbonDioxide");
            for X = ["D","H","S","U"]
                Xv = PropsSI(X,"T",T,"Q",Q,"CarbonDioxide");
                tc.verifyEqual(PropsSI("Q","P",P,X,Xv,"CarbonDioxide"), Q, "AbsTol", 1e-4, X);
                tc.verifyEqual(PropsSI("T","P",P,X,Xv,"CarbonDioxide"), T, "RelTol", 1e-8, X);
            end
        end

        function testTwoUnknownNearCritical(tc)
            T = 306;  P = 8e6;
            D = PropsSI("D","T",T,"P",P,"CarbonDioxide");
            H = PropsSI("H","T",T,"P",P,"CarbonDioxide");
            S = PropsSI("S","T",T,"P",P,"CarbonDioxide");
            tc.verifyEqual(PropsSI("T","H",H,"S",S,"CarbonDioxide"), T, "RelTol", 1e-5);
            tc.verifyEqual(PropsSI("P","D",D,"H",H,"CarbonDioxide"), P, "RelTol", 1e-5);
        end

        % =================================================================
        % 4. Quality / two-phase contract
        % =================================================================
        function testTwoPhaseHandoffFromHP(tc)
            % (P,H) with H inside the dome -> mixture: T=Tsat, Q recovered.
            P = 3.0e6;
            hf = PropsSI("H","P",P,"Q",0.0,"CarbonDioxide");
            hg = PropsSI("H","P",P,"Q",1.0,"CarbonDioxide");
            Htgt = 0.3 * hg + 0.7 * hf;          % Q = 0.3 mixture enthalpy
            tc.verifyEqual(PropsSI("Q","P",P,"H",Htgt,"CarbonDioxide"), 0.3, "AbsTol", 1e-6);
            Tsat = PropsSI("T","P",P,"Q",0.0,"CarbonDioxide");
            tc.verifyEqual(PropsSI("T","P",P,"H",Htgt,"CarbonDioxide"), Tsat, "RelTol", 1e-6);
        end

        function testSinglePhaseQualityIsNaN(tc)
            % Single-phase (P,H): Q is NaN, no exception.
            tc.verifyTrue(isnan(PropsSI("Q","P",1e6,"H",5.0e5,"CarbonDioxide")));
        end

        function testQualityOrderInvariance(tc)
            a = PropsSI("H","P",3e6,"Q",0.4,"CarbonDioxide");
            b = PropsSI("H","Q",0.4,"P",3e6,"CarbonDioxide");
            tc.verifyEqual(a, b, "RelTol", 1e-12);
            c = PropsSI("P","T",270,"Q",0.5,"CarbonDioxide");
            d = PropsSI("P","Q",0.5,"T",270,"CarbonDioxide");
            tc.verifyEqual(c, d, "RelTol", 1e-12);
        end

        function testTwoPhaseConsistency(tc)
            % Mixture enthalpy is the mass-weighted average of the endpoints.
            T = 260.0;  Q = 0.5;
            hf = PropsSI("H","T",T,"Q",0.0,"CarbonDioxide");
            hg = PropsSI("H","T",T,"Q",1.0,"CarbonDioxide");
            hm = PropsSI("H","T",T,"Q",Q,"CarbonDioxide");
            tc.verifyEqual(hm, (1-Q)*hf + Q*hg, "RelTol", 1e-9);
        end

        function testCpUndefinedOnDome(tc)
            tc.verifyError(@() PropsSI("C","T",260,"Q",0.5,"CarbonDioxide"), ...
                "ThermoPropsMAT:NoImplementedModel");
        end

        % =================================================================
        % 5. Inversion round trips (self-consistency over the forward model)
        % =================================================================
        function testAnchoredRoundTrips(tc)
            keys = ["D","H","S","U"];
            % (P,X)->T is well-conditioned in every single-phase region.
            pStates = {[300,1e6], [400,20e6], [350,30e6], [250,10e6]};
            for s = 1:numel(pStates)
                T = pStates{s}(1);  P = pStates{s}(2);
                for kk = keys
                    Xv = PropsSI(kk,"T",T,"P",P,"CarbonDioxide");
                    Trec = PropsSI("T","P",P,kk,Xv,"CarbonDioxide");
                    tc.verifyEqual(Trec, T, "RelTol", 1e-5, ...
                        sprintf("(P,%s)->T at T=%g P=%g", kk, T, P));
                end
            end
            % (T,X)->P is ill-conditioned in the compressed liquid (H/S/U nearly
            % P-independent; docs §4c/§4g/§4h), so exercise it only for
            % gas/supercritical states where it is well-posed.
            tStates = {[300,1e6], [400,20e6], [350,30e6]};
            for s = 1:numel(tStates)
                T = tStates{s}(1);  P = tStates{s}(2);
                for kk = keys
                    Xv = PropsSI(kk,"T",T,"P",P,"CarbonDioxide");
                    Prec = PropsSI("P","T",T,kk,Xv,"CarbonDioxide");
                    tc.verifyEqual(Prec, P, "RelTol", 1e-4, ...
                        sprintf("(T,%s)->P at T=%g P=%g", kk, T, P));
                end
            end
        end

        function testTwoUnknownRoundTrips(tc)
            T = 350; P = 2e6;
            D = PropsSI("D","T",T,"P",P,"CarbonDioxide");
            H = PropsSI("H","T",T,"P",P,"CarbonDioxide");
            S = PropsSI("S","T",T,"P",P,"CarbonDioxide");
            tc.verifyEqual(PropsSI("T","H",H,"S",S,"CarbonDioxide"), T, "RelTol", 1e-4);
            tc.verifyEqual(PropsSI("P","D",D,"H",H,"CarbonDioxide"), P, "RelTol", 1e-4);
            tc.verifyEqual(PropsSI("T","D",D,"S",S,"CarbonDioxide"), T, "RelTol", 1e-4);
        end

        % =================================================================
        % 6. Error contract, aliases
        % =================================================================
        function testEnvelopeOutOfRange(tc)
            tc.verifyError(@() PropsSI("D","T",200.0,"P",1e6,"CarbonDioxide"), ...
                "ThermoPropsMAT:OutOfRange");   % below triple point
            tc.verifyError(@() PropsSI("D","T",2500.0,"P",1e6,"CarbonDioxide"), ...
                "ThermoPropsMAT:OutOfRange");
            tc.verifyError(@() PropsSI("D","T",400.0,"P",900e6,"CarbonDioxide"), ...
                "ThermoPropsMAT:OutOfRange");
            tc.verifyError(@() PropsSI("D","T",300.0,"P",-1.0,"CarbonDioxide"), ...
                "ThermoPropsMAT:OutOfRange");
        end

        function testSupercriticalSaturationOutOfRange(tc)
            % No saturation at or above the critical pressure/temperature.
            tc.verifyError(@() PropsSI("H","P",8e6,"Q",0.5,"CarbonDioxide"), ...
                "ThermoPropsMAT:OutOfRange");
            tc.verifyError(@() PropsSI("H","T",310,"Q",0.5,"CarbonDioxide"), ...
                "ThermoPropsMAT:OutOfRange");
        end

        function testUnsupportedPair(tc)
            % cp is an output-only key; (D,C) is not an invertible pair.
            tc.verifyError(@() PropsSI("T","D",50,"C",1000,"CarbonDioxide"), ...
                "ThermoPropsMAT:UnsupportedInputPair");
        end

        function testAliases(tc)
            ref = PropsSI("D","T",300,"P",1e6,"CarbonDioxide");
            tc.verifyEqual(PropsSI("D","T",300,"P",1e6,"CO2"),  ref);
            tc.verifyEqual(PropsSI("D","T",300,"P",1e6,"R744"), ref);
            tc.verifyEqual(PropsSI("D","T",300,"P",1e6,"carbondioxide"), ref);
            tc.verifyEqual(PropsSI("DMASS","T",300,"P",1e6,"CarbonDioxide"), ref);
        end
    end
end

% =========================================================================
% Local helpers
% =========================================================================
function verifyFixture(tc, fileName)
    here  = fileparts(mfilename("fullpath"));
    fpath = fullfile(here, "fixtures", fileName);
    tc.assertTrue(isfile(fpath), "Fixture file not found: " + fpath);
    data = jsondecode(fileread(fpath));
    tc.assertEqual(string(data.fluid), "HEOS::CarbonDioxide");
    cases = data.cases;
    tc.assertNotEmpty(cases);

    for k = 1:numel(cases)
        c = cases(k);
        got = PropsSI(c.outputKey, c.inputKey1, c.inputValue1, ...
                      c.inputKey2, c.inputValue2, "CarbonDioxide");

        relTol = c.relativeTolerance;
        absTol = c.absoluteTolerance;          % [] when JSON null
        relErr = abs(got - c.expectedValue) / abs(c.expectedValue);
        absErr = abs(got - c.expectedValue);
        if ~isempty(absTol)
            pass = (relErr <= relTol) || (absErr <= absTol);
        else
            pass = relErr <= relTol;
        end

        tc.verifyTrue(pass, sprintf( ...
            "Fixture case '%s' out of tolerance: got=%.10g, exp=%.10g, " + ...
            "relErr=%.3e (relTol=%.1e)", ...
            string(c.id), got, c.expectedValue, relErr, relTol));
    end
end
