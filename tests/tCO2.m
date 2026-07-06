classdef tCO2 < matlab.unittest.TestCase
% tCO2  Validation tests for the native CarbonDioxide model (TASK-013).
%
%   Validates thermoprops.fluids.CarbonDioxide (Span & Wagner 1996 pure-fluid
%   Helmholtz EOS, evaluated through the data-driven thermoprops.helmholtz
%   engine) on several levels:
%
%   1. Reference fixtures — all CoolProp "HEOS::CarbonDioxide" cases in
%      tests/fixtures/co2_spanwagner1996_reference.json through the public
%      PropsSI chain at the owner-approved <=1% band.  EVERY fixture point lies
%      outside the near-critical exclusion band, where the truncated EOS
%      (nonanalytic critical-region terms omitted) matches CoolProp to <=1%.
%
%   2. Literal CoolProp anchors — hardcoded CoolProp 7.2.0 values that guard
%      the coefficient transcription independently of the JSON file, including
%      the IIR reference-state datum.
%
%   3. Near-critical exclusion band — states inside the band raise OutOfRange
%      for all queries; states just outside it succeed.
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
            data = loadFixture(tc);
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
        % 3. Near-critical exclusion band (nonanalytic terms omitted)
        % =================================================================
        function testCriticalBandOutOfRange(tc)
            % Inside the band (296-316 K AND 6.6-10.0 MPa): all queries fail.
            tc.verifyError(@() PropsSI("D","T",305,"P",8e6,"CarbonDioxide"), ...
                "ThermoPropsMAT:OutOfRange");
            tc.verifyError(@() PropsSI("C","T",300,"P",7.4e6,"CarbonDioxide"), ...
                "ThermoPropsMAT:OutOfRange");
            % Saturation whose (Tsat,psat) lands in the band also fails.
            tc.verifyError(@() PropsSI("H","T",302,"Q",0.5,"CarbonDioxide"), ...
                "ThermoPropsMAT:OutOfRange");
        end

        function testJustOutsideBandSucceeds(tc)
            % Just below the band pressure: supercritical query succeeds.
            v = PropsSI("D","T",305,"P",6.0e6,"CarbonDioxide");
            tc.verifyGreaterThan(v, 0);
            % Just above the band temperature.
            w = PropsSI("D","T",320,"P",8e6,"CarbonDioxide");
            tc.verifyGreaterThan(w, 0);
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
function data = loadFixture(tc)
    here  = fileparts(mfilename("fullpath"));
    fpath = fullfile(here, "fixtures", "co2_spanwagner1996_reference.json");
    tc.assertTrue(isfile(fpath), "Fixture file not found: " + fpath);
    data = jsondecode(fileread(fpath));
end
