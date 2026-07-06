classdef tR1234ze < matlab.unittest.TestCase
% tR1234ze  Validation tests for the native R1234ze(E) model (TASK-028).
%
%   Validates thermoprops.fluids.R1234ze (Thol & Lemmon 2016 pure-fluid
%   Helmholtz EOS, evaluated through the data-driven thermoprops.helmholtz engine
%   via the shared full-dome driver thermoprops.fluids.frameworkFluid).
%   R1234ze(E)'s residual uses power/exponential (10 terms) and Gaussian (6
%   terms) families only — no GaoB, no nonanalytic critical-region terms — both
%   already supported by the engine, so the engine evaluates the COMPLETE EOS:
%   no omitted-term exclusion band, and CoolProp declares no melting line.  The
%   EOS reduces on the critical point itself, so the native saturation dome
%   reaches the true critical (no wider near-critical exclusion, contrast R134a).
%   Reference state is IIR; the CoolProp default datum is carried by the
%   ideal-gas lead and EnthalpyEntropyOffset constants (verified against CoolProp
%   alpha0() to ~2e-15).
%
%   Levels:
%   1. Reference fixtures — all CoolProp "HEOS::R1234ze(E)" cases in
%      tests/fixtures/r1234ze_thollemmon2016_reference.json through the public
%      PropsSI chain at the owner-approved <=1% band (gas/liquid/supercritical,
%      full saturation line via (P,Q) and (T,Q), full-range corners).
%   2. Literal CoolProp anchors — hardcoded CoolProp 7.2.0 values guarding the
%      coefficient transcription independently of the JSON, including the IIR
%      reference-state datum (CoolProp's nominal value at the sat. liquid).
%   3. Quality / two-phase contract — Q output, two-phase handoff, single-phase
%      Q = NaN, cp undefined on the dome.
%   4. Inversion round trips — anchored and two-unknown self-consistency.
%   5. Error contract, aliases.
%
%   No Python is invoked; only the checked-in JSON fixture is read.
%
%   Run with:
%     addpath("tpmat"); results = runtests("tests/tR1234ze.m");

    methods (TestClassSetup)
        function forceSIUnits(tc)
            original = thermoprops.getConfig();
            PropsConfig("setUnitSystem", "SI");
            tc.addTeardown(@() PropsConfig("setUnitSystem", original.unitSystem));
        end
    end

    methods (Test)

        % =================================================================
        % 1. CoolProp "HEOS::R1234ze(E)" fixture cases through PropsSI (SI)
        % =================================================================
        function testFixtureCases(tc)
            data = loadFixture(tc);
            tc.assertEqual(string(data.fluid), "HEOS::R1234ze(E)");
            cases = data.cases;
            tc.assertNotEmpty(cases);

            for k = 1:numel(cases)
                c = cases(k);
                got = PropsSI(c.outputKey, c.inputKey1, c.inputValue1, ...
                              c.inputKey2, c.inputValue2, "R1234ze(E)");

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
        % 2. Literal CoolProp anchors (transcription + IIR datum guard)
        % =================================================================
        function testLiteralAnchors(tc)
            % CoolProp 7.2.0 "HEOS::R1234ze(E)" values.
            tc.verifyEqual(PropsSI("D","T",300,"P",0.1e6,"R1234ze(E)"), 4.67890347893254, ...
                "RelTol", 1e-4, "Gas density 300 K / 0.1 MPa");
            tc.verifyEqual(PropsSI("D","T",220,"P",5e6,"R1234ze(E)"), 1392.4210915016856, ...
                "RelTol", 1e-4, "Liquid density 220 K / 5 MPa");
            tc.verifyEqual(PropsSI("D","T",400,"P",8e6,"R1234ze(E)"), 789.2351533019203, ...
                "RelTol", 1e-4, "Supercritical density 400 K / 8 MPa");
            % Saturation pressure from the Maxwell solver.
            tc.verifyEqual(PropsSI("P","T",300,"Q",0.0,"R1234ze(E)"), 527009.4489218583, ...
                "RelTol", 1e-4, "psat(300 K)");
            % IIR reference datum: native must reproduce CoolProp's nominal value
            % at the 273.15 K saturated liquid (CoolProp's HEOS::R1234ze(E) offset
            % carries h ~ 200003 J/kg, s ~ 1000.02 J/(kg*K) -- not exactly the
            % round IIR numbers, but native tracks the backend to ~1e-4).
            tc.verifyEqual(PropsSI("H","T",273.15,"Q",0.0,"R1234ze(E)"), 200002.94181988022, ...
                "RelTol", 1e-4, "IIR datum H at 273.15 K sat liquid");
            tc.verifyEqual(PropsSI("S","T",273.15,"Q",0.0,"R1234ze(E)"), 1000.0240515491017, ...
                "RelTol", 1e-4, "IIR datum S at 273.15 K sat liquid");
        end

        % =================================================================
        % 3. Quality / two-phase contract
        % =================================================================
        function testTwoPhaseHandoffFromHP(tc)
            P = 1.0e6;
            hf = PropsSI("H","P",P,"Q",0.0,"R1234ze(E)");
            hg = PropsSI("H","P",P,"Q",1.0,"R1234ze(E)");
            Htgt = 0.3 * hg + 0.7 * hf;          % Q = 0.3 mixture enthalpy
            tc.verifyEqual(PropsSI("Q","P",P,"H",Htgt,"R1234ze(E)"), 0.3, "AbsTol", 1e-6);
            Tsat = PropsSI("T","P",P,"Q",0.0,"R1234ze(E)");
            tc.verifyEqual(PropsSI("T","P",P,"H",Htgt,"R1234ze(E)"), Tsat, "RelTol", 1e-6);
        end

        function testSinglePhaseQualityIsNaN(tc)
            tc.verifyTrue(isnan(PropsSI("Q","P",0.5e6,"H",5.0e5,"R1234ze(E)")));
        end

        function testQualityOrderInvariance(tc)
            a = PropsSI("H","P",1e6,"Q",0.4,"R1234ze(E)");
            b = PropsSI("H","Q",0.4,"P",1e6,"R1234ze(E)");
            tc.verifyEqual(a, b, "RelTol", 1e-12);
            c = PropsSI("P","T",300,"Q",0.5,"R1234ze(E)");
            d = PropsSI("P","Q",0.5,"T",300,"R1234ze(E)");
            tc.verifyEqual(c, d, "RelTol", 1e-12);
        end

        function testTwoPhaseConsistency(tc)
            T = 300.0;  Q = 0.5;
            hf = PropsSI("H","T",T,"Q",0.0,"R1234ze(E)");
            hg = PropsSI("H","T",T,"Q",1.0,"R1234ze(E)");
            hm = PropsSI("H","T",T,"Q",Q,"R1234ze(E)");
            tc.verifyEqual(hm, (1-Q)*hf + Q*hg, "RelTol", 1e-9);
        end

        function testCpUndefinedOnDome(tc)
            tc.verifyError(@() PropsSI("C","T",300,"Q",0.5,"R1234ze(E)"), ...
                "ThermoPropsMAT:NoImplementedModel");
        end

        % =================================================================
        % 4. Inversion round trips (self-consistency over the forward model)
        % =================================================================
        function testAnchoredRoundTrips(tc)
            keys = ["D","H","S","U"];
            % (P,X)->T is well-conditioned in every single-phase region.
            pStates = {[220,10e6], [400,14e6], [400,8e6], [200,5e6]};
            for s = 1:numel(pStates)
                T = pStates{s}(1);  P = pStates{s}(2);
                for kk = keys
                    Xv = PropsSI(kk,"T",T,"P",P,"R1234ze(E)");
                    Trec = PropsSI("T","P",P,kk,Xv,"R1234ze(E)");
                    tc.verifyEqual(Trec, T, "RelTol", 1e-5, ...
                        sprintf("(P,%s)->T at T=%g P=%g", kk, T, P));
                end
            end
            % (T,X)->P only where well-posed (gas/supercritical, moderate
            % density).  The dense supercritical/compressed-liquid region is
            % ill-conditioned for (T,X)->P (X in {H,S,U} nearly P-independent),
            % as documented for the other framework fluids; the well-conditioned
            % (P,X)->T direction above covers those states.
            tStates = {[340,1e6], [370,2e6], [390,4e6]};
            for s = 1:numel(tStates)
                T = tStates{s}(1);  P = tStates{s}(2);
                for kk = keys
                    Xv = PropsSI(kk,"T",T,"P",P,"R1234ze(E)");
                    Prec = PropsSI("P","T",T,kk,Xv,"R1234ze(E)");
                    tc.verifyEqual(Prec, P, "RelTol", 1e-4, ...
                        sprintf("(T,%s)->P at T=%g P=%g", kk, T, P));
                end
            end
        end

        function testTwoUnknownRoundTrips(tc)
            % Denser gas state chosen so the two-unknown inversion is
            % well-conditioned; the very low-density gas admits a spurious low-T
            % (D,S) root, the documented conditioning caveat (§4d).
            T = 360; P = 2e6;
            D = PropsSI("D","T",T,"P",P,"R1234ze(E)");
            H = PropsSI("H","T",T,"P",P,"R1234ze(E)");
            S = PropsSI("S","T",T,"P",P,"R1234ze(E)");
            tc.verifyEqual(PropsSI("T","H",H,"S",S,"R1234ze(E)"), T, "RelTol", 1e-4);
            tc.verifyEqual(PropsSI("P","D",D,"H",H,"R1234ze(E)"), P, "RelTol", 1e-4);
            tc.verifyEqual(PropsSI("T","D",D,"S",S,"R1234ze(E)"), T, "RelTol", 1e-4);
        end

        % =================================================================
        % 5. Error contract, aliases
        % =================================================================
        function testEnvelopeOutOfRange(tc)
            tc.verifyError(@() PropsSI("D","T",168.0,"P",1e6,"R1234ze(E)"), ...
                "ThermoPropsMAT:OutOfRange");   % below triple point (168.62 K)
            tc.verifyError(@() PropsSI("D","T",430.0,"P",1e6,"R1234ze(E)"), ...
                "ThermoPropsMAT:OutOfRange");   % above Tmax (420 K)
            tc.verifyError(@() PropsSI("D","T",350.0,"P",16e6,"R1234ze(E)"), ...
                "ThermoPropsMAT:OutOfRange");   % above Pmax (15 MPa)
            tc.verifyError(@() PropsSI("D","T",300.0,"P",-1.0,"R1234ze(E)"), ...
                "ThermoPropsMAT:OutOfRange");
        end

        function testSupercriticalSaturationOutOfRange(tc)
            % No saturation at or above the critical pressure/temperature.
            tc.verifyError(@() PropsSI("H","P",3.7e6,"Q",0.5,"R1234ze(E)"), ...
                "ThermoPropsMAT:OutOfRange");   % pc ~ 3.635 MPa
            tc.verifyError(@() PropsSI("H","T",384,"Q",0.5,"R1234ze(E)"), ...
                "ThermoPropsMAT:OutOfRange");   % Tc = 382.513 K
        end

        function testUnsupportedPair(tc)
            tc.verifyError(@() PropsSI("T","D",50,"C",1000,"R1234ze(E)"), ...
                "ThermoPropsMAT:UnsupportedInputPair");
        end

        function testAliases(tc)
            ref = PropsSI("D","T",300,"P",1e6,"R1234ze(E)");
            tc.verifyEqual(PropsSI("D","T",300,"P",1e6,"R1234zeE"), ref);
            tc.verifyEqual(PropsSI("D","T",300,"P",1e6,"r1234ze(e)"), ref);
            tc.verifyEqual(PropsSI("DMASS","T",300,"P",1e6,"R1234ze(E)"), ref);
        end
    end
end

% =========================================================================
% Local helpers
% =========================================================================
function data = loadFixture(tc)
    here  = fileparts(mfilename("fullpath"));
    fpath = fullfile(here, "fixtures", "r1234ze_thollemmon2016_reference.json");
    tc.assertTrue(isfile(fpath), "Fixture file not found: " + fpath);
    data = jsondecode(fileread(fpath));
end
