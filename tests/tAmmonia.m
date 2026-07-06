classdef tAmmonia < matlab.unittest.TestCase
% tAmmonia  Validation tests for the native Ammonia model (TASK-014).
%
%   Validates thermoprops.fluids.Ammonia (Gao et al. 2020 pure-fluid Helmholtz
%   EOS, evaluated through the data-driven thermoprops.helmholtz engine via the
%   shared full-dome driver thermoprops.fluids.frameworkFluid).  Ammonia is the
%   first fluid to exercise the Gao "type-B" residual term family (TASK-020):
%   its pinned CoolProp EOS carries two ResidualHelmholtzGaoB terms alongside
%   the power/exponential and Gaussian families.  All three are evaluated, so
%   the EOS is complete — no omitted-term exclusion band, and CoolProp declares
%   no melting line.
%
%   Levels:
%   1. Reference fixtures — all CoolProp "HEOS::Ammonia" cases in
%      tests/fixtures/ammonia_gao2020_reference.json through the public PropsSI
%      chain at the owner-approved <=1% band (gas/liquid/supercritical, full
%      saturation line via (P,Q) and (T,Q), full-range corners).
%   2. Literal CoolProp anchors — hardcoded CoolProp 7.2.0 values guarding the
%      coefficient transcription independently of the JSON, including a
%      near-critical cp anchor that is sensitive to the GaoB terms and the
%      REPORTED reference-state datum.
%   3. Quality / two-phase contract — Q output, two-phase handoff, single-phase
%      Q = NaN, cp undefined on the dome.
%   4. Inversion round trips — anchored and two-unknown self-consistency.
%   5. Error contract, aliases.
%
%   No Python is invoked; only the checked-in JSON fixture is read.
%
%   Run with:
%     addpath("tpmat"); results = runtests("tests/tAmmonia.m");

    methods (TestClassSetup)
        function forceSIUnits(tc)
            original = thermoprops.getConfig();
            PropsConfig("setUnitSystem", "SI");
            tc.addTeardown(@() PropsConfig("setUnitSystem", original.unitSystem));
        end
    end

    methods (Test)

        % =================================================================
        % 1. CoolProp "HEOS::Ammonia" fixture cases through PropsSI (SI)
        % =================================================================
        function testFixtureCases(tc)
            data = loadFixture(tc);
            tc.assertEqual(string(data.fluid), "HEOS::Ammonia");
            cases = data.cases;
            tc.assertNotEmpty(cases);

            for k = 1:numel(cases)
                c = cases(k);
                got = PropsSI(c.outputKey, c.inputKey1, c.inputValue1, ...
                              c.inputKey2, c.inputValue2, "Ammonia");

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
        % 2. Literal CoolProp anchors (transcription + GaoB + datum guard)
        % =================================================================
        function testLiteralAnchors(tc)
            % CoolProp 7.2.0 "HEOS::Ammonia" values.
            tc.verifyEqual(PropsSI("D","T",300,"P",0.1e6,"Ammonia"), 0.689759, ...
                "RelTol", 1e-4, "Gas density 300 K / 0.1 MPa");
            tc.verifyEqual(PropsSI("D","T",250,"P",5e6,"Ammonia"), 671.618636, ...
                "RelTol", 1e-4, "Liquid density 250 K / 5 MPa");
            tc.verifyEqual(PropsSI("D","T",420,"P",15e6,"Ammonia"), 275.293588, ...
                "RelTol", 1e-4, "Supercritical density 420 K / 15 MPa");
            % Near-critical cp is steep and GaoB-sensitive; agreement here is the
            % strongest single check that the GaoB terms are correctly evaluated.
            tc.verifyEqual(PropsSI("C","T",420,"P",15e6,"Ammonia"), 22470.46, ...
                "RelTol", 1e-3, "cp 420 K / 15 MPa (near-critical, GaoB)");
            % Saturation pressure from the Maxwell solver.
            tc.verifyEqual(PropsSI("P","T",300,"Q",0.0,"Ammonia"), 1061121.5, ...
                "RelTol", 1e-4, "psat(300 K)");
            % REPORTED reference datum: H at 273.15 K saturated liquid.
            tc.verifyEqual(PropsSI("H","T",273.15,"Q",0.0,"Ammonia"), 345674.939, ...
                "RelTol", 1e-4, "Datum H at 273.15 K sat liquid");
        end

        % =================================================================
        % 3. Quality / two-phase contract
        % =================================================================
        function testTwoPhaseHandoffFromHP(tc)
            P = 2.0e6;
            hf = PropsSI("H","P",P,"Q",0.0,"Ammonia");
            hg = PropsSI("H","P",P,"Q",1.0,"Ammonia");
            Htgt = 0.3 * hg + 0.7 * hf;          % Q = 0.3 mixture enthalpy
            tc.verifyEqual(PropsSI("Q","P",P,"H",Htgt,"Ammonia"), 0.3, "AbsTol", 1e-6);
            Tsat = PropsSI("T","P",P,"Q",0.0,"Ammonia");
            tc.verifyEqual(PropsSI("T","P",P,"H",Htgt,"Ammonia"), Tsat, "RelTol", 1e-6);
        end

        function testSinglePhaseQualityIsNaN(tc)
            tc.verifyTrue(isnan(PropsSI("Q","P",1e6,"H",1.7e6,"Ammonia")));
        end

        function testQualityOrderInvariance(tc)
            a = PropsSI("H","P",2e6,"Q",0.4,"Ammonia");
            b = PropsSI("H","Q",0.4,"P",2e6,"Ammonia");
            tc.verifyEqual(a, b, "RelTol", 1e-12);
            c = PropsSI("P","T",300,"Q",0.5,"Ammonia");
            d = PropsSI("P","Q",0.5,"T",300,"Ammonia");
            tc.verifyEqual(c, d, "RelTol", 1e-12);
        end

        function testTwoPhaseConsistency(tc)
            T = 320.0;  Q = 0.5;
            hf = PropsSI("H","T",T,"Q",0.0,"Ammonia");
            hg = PropsSI("H","T",T,"Q",1.0,"Ammonia");
            hm = PropsSI("H","T",T,"Q",Q,"Ammonia");
            tc.verifyEqual(hm, (1-Q)*hf + Q*hg, "RelTol", 1e-9);
        end

        function testCpUndefinedOnDome(tc)
            tc.verifyError(@() PropsSI("C","T",300,"Q",0.5,"Ammonia"), ...
                "ThermoPropsMAT:NoImplementedModel");
        end

        % =================================================================
        % 4. Inversion round trips (self-consistency over the forward model)
        % =================================================================
        function testAnchoredRoundTrips(tc)
            keys = ["D","H","S","U"];
            % (P,X)->T is well-conditioned in every single-phase region.
            pStates = {[300,1e6], [450,30e6], [420,15e6], [250,5e6]};
            for s = 1:numel(pStates)
                T = pStates{s}(1);  P = pStates{s}(2);
                for kk = keys
                    Xv = PropsSI(kk,"T",T,"P",P,"Ammonia");
                    Trec = PropsSI("T","P",P,kk,Xv,"Ammonia");
                    tc.verifyEqual(Trec, T, "RelTol", 1e-5, ...
                        sprintf("(P,%s)->T at T=%g P=%g", kk, T, P));
                end
            end
            % (T,X)->P only where well-posed (gas/supercritical).
            tStates = {[300,1e6], [450,30e6], [420,15e6]};
            for s = 1:numel(tStates)
                T = tStates{s}(1);  P = tStates{s}(2);
                for kk = keys
                    Xv = PropsSI(kk,"T",T,"P",P,"Ammonia");
                    Prec = PropsSI("P","T",T,kk,Xv,"Ammonia");
                    tc.verifyEqual(Prec, P, "RelTol", 1e-4, ...
                        sprintf("(T,%s)->P at T=%g P=%g", kk, T, P));
                end
            end
        end

        function testTwoUnknownRoundTrips(tc)
            T = 380; P = 2e6;
            D = PropsSI("D","T",T,"P",P,"Ammonia");
            H = PropsSI("H","T",T,"P",P,"Ammonia");
            S = PropsSI("S","T",T,"P",P,"Ammonia");
            tc.verifyEqual(PropsSI("T","H",H,"S",S,"Ammonia"), T, "RelTol", 1e-4);
            tc.verifyEqual(PropsSI("P","D",D,"H",H,"Ammonia"), P, "RelTol", 1e-4);
            tc.verifyEqual(PropsSI("T","D",D,"S",S,"Ammonia"), T, "RelTol", 1e-4);
        end

        % =================================================================
        % 5. Error contract, aliases
        % =================================================================
        function testEnvelopeOutOfRange(tc)
            tc.verifyError(@() PropsSI("D","T",190.0,"P",1e6,"Ammonia"), ...
                "ThermoPropsMAT:OutOfRange");   % below triple point (195.495 K)
            tc.verifyError(@() PropsSI("D","T",800.0,"P",1e6,"Ammonia"), ...
                "ThermoPropsMAT:OutOfRange");   % above Tmax (725 K)
            tc.verifyError(@() PropsSI("D","T",400.0,"P",1100e6,"Ammonia"), ...
                "ThermoPropsMAT:OutOfRange");   % above Pmax (1000 MPa)
            tc.verifyError(@() PropsSI("D","T",300.0,"P",-1.0,"Ammonia"), ...
                "ThermoPropsMAT:OutOfRange");
        end

        function testSupercriticalSaturationOutOfRange(tc)
            % No saturation at or above the critical pressure/temperature.
            tc.verifyError(@() PropsSI("H","P",12e6,"Q",0.5,"Ammonia"), ...
                "ThermoPropsMAT:OutOfRange");   % pc ~ 11.36 MPa
            tc.verifyError(@() PropsSI("H","T",410,"Q",0.5,"Ammonia"), ...
                "ThermoPropsMAT:OutOfRange");   % Tc = 405.56 K
        end

        function testUnsupportedPair(tc)
            tc.verifyError(@() PropsSI("T","D",50,"C",1000,"Ammonia"), ...
                "ThermoPropsMAT:UnsupportedInputPair");
        end

        function testAliases(tc)
            ref = PropsSI("D","T",300,"P",1e6,"Ammonia");
            tc.verifyEqual(PropsSI("D","T",300,"P",1e6,"NH3"),  ref);
            tc.verifyEqual(PropsSI("D","T",300,"P",1e6,"R717"), ref);
            tc.verifyEqual(PropsSI("D","T",300,"P",1e6,"ammonia"), ref);
            tc.verifyEqual(PropsSI("DMASS","T",300,"P",1e6,"Ammonia"), ref);
        end
    end
end

% =========================================================================
% Local helpers
% =========================================================================
function data = loadFixture(tc)
    here  = fileparts(mfilename("fullpath"));
    fpath = fullfile(here, "fixtures", "ammonia_gao2020_reference.json");
    tc.assertTrue(isfile(fpath), "Fixture file not found: " + fpath);
    data = jsondecode(fileread(fpath));
end
