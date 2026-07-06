classdef tR23 < matlab.unittest.TestCase
% tR23  Validation tests for the native R23 model (TASK-037).
%
%   Validates thermoprops.fluids.R23 (Penoncello, Lemmon, Jacobsen & Shan 2003
%   pure-fluid Helmholtz EOS, evaluated through the data-driven
%   thermoprops.helmholtz engine via the shared full-dome driver
%   thermoprops.fluids.frameworkFluid).  R23's residual uses only power/
%   exponential term families (17 terms; no Gaussian, no GaoB, no nonanalytic
%   critical-region terms), so the engine evaluates the COMPLETE EOS — no
%   omitted-term exclusion band, and CoolProp declares no melting line.  The EOS
%   reduces on the critical point itself, so the native saturation dome reaches
%   the true critical (no wider near-critical exclusion, contrast R134a).
%   Reference state is IIR (genuine assigned datum, like CO2/Propane/Isobutane/
%   R134a/R32/R22/R12/R143a/R152a); the CoolProp default datum is carried
%   entirely by the ideal-gas lead constants (standard alpha0 form; verified
%   against CoolProp alpha0() to ~1.8e-15).
%
%   Levels:
%   1. Reference fixtures — all CoolProp "HEOS::R23" cases in
%      tests/fixtures/r23_penoncello2003_reference.json through the public
%      PropsSI chain at the owner-approved <=1% band (gas/liquid/supercritical,
%      full saturation line via (P,Q) and (T,Q), full-range corners).
%   2. Literal CoolProp anchors — hardcoded CoolProp 7.2.0 values guarding the
%      coefficient transcription independently of the JSON, including the IIR
%      reference-state datum.
%   3. Quality / two-phase contract — Q output, two-phase handoff, single-phase
%      Q = NaN, cp undefined on the dome.
%   4. Inversion round trips — anchored and two-unknown self-consistency.
%   5. Error contract, aliases.
%
%   No Python is invoked; only the checked-in JSON fixture is read.
%
%   Run with:
%     addpath("tpmat"); results = runtests("tests/tR23.m");

    methods (TestClassSetup)
        function forceSIUnits(tc)
            original = thermoprops.getConfig();
            PropsConfig("setUnitSystem", "SI");
            tc.addTeardown(@() PropsConfig("setUnitSystem", original.unitSystem));
        end
    end

    methods (Test)

        % =================================================================
        % 1. CoolProp "HEOS::R23" fixture cases through PropsSI (SI)
        % =================================================================
        function testFixtureCases(tc)
            data = loadFixture(tc);
            tc.assertEqual(string(data.fluid), "HEOS::R23");
            cases = data.cases;
            tc.assertNotEmpty(cases);

            for k = 1:numel(cases)
                c = cases(k);
                got = PropsSI(c.outputKey, c.inputKey1, c.inputValue1, ...
                              c.inputKey2, c.inputValue2, "R23");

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
            % CoolProp 7.2.0 "HEOS::R23" values.
            tc.verifyEqual(PropsSI("D","T",280,"P",0.1e6,"R23"), 3.036199627556553, ...
                "RelTol", 1e-4, "Gas density 280 K / 0.1 MPa");
            tc.verifyEqual(PropsSI("D","T",180,"P",5e6,"R23"), 1497.791046210464, ...
                "RelTol", 1e-4, "Liquid density 180 K / 5 MPa");
            tc.verifyEqual(PropsSI("D","T",320,"P",10e6,"R23"), 774.8673198897086, ...
                "RelTol", 1e-4, "Supercritical density 320 K / 10 MPa");
            % Saturation pressure from the Maxwell solver.
            tc.verifyEqual(PropsSI("P","T",250,"Q",0.0,"R23"), 1262825.5621182618, ...
                "RelTol", 1e-4, "psat(250 K)");
            % IIR reference datum: H and S at 273.15 K saturated liquid are the
            % assigned IIR values 200 kJ/kg and 1 kJ/(kg*K) (exact by definition).
            tc.verifyEqual(PropsSI("H","T",273.15,"Q",0.0,"R23"), 200000.0, ...
                "RelTol", 1e-5, "IIR datum H at 273.15 K sat liquid");
            tc.verifyEqual(PropsSI("S","T",273.15,"Q",0.0,"R23"), 1000.0, ...
                "RelTol", 1e-5, "IIR datum S at 273.15 K sat liquid");
        end

        % =================================================================
        % 3. Quality / two-phase contract
        % =================================================================
        function testTwoPhaseHandoffFromHP(tc)
            P = 1.0e6;
            hf = PropsSI("H","P",P,"Q",0.0,"R23");
            hg = PropsSI("H","P",P,"Q",1.0,"R23");
            Htgt = 0.3 * hg + 0.7 * hf;          % Q = 0.3 mixture enthalpy
            tc.verifyEqual(PropsSI("Q","P",P,"H",Htgt,"R23"), 0.3, "AbsTol", 1e-6);
            Tsat = PropsSI("T","P",P,"Q",0.0,"R23");
            tc.verifyEqual(PropsSI("T","P",P,"H",Htgt,"R23"), Tsat, "RelTol", 1e-6);
        end

        function testSinglePhaseQualityIsNaN(tc)
            tc.verifyTrue(isnan(PropsSI("Q","P",0.5e6,"H",1.0e5,"R23")));
        end

        function testQualityOrderInvariance(tc)
            a = PropsSI("H","P",1e6,"Q",0.4,"R23");
            b = PropsSI("H","Q",0.4,"P",1e6,"R23");
            tc.verifyEqual(a, b, "RelTol", 1e-12);
            c = PropsSI("P","T",250,"Q",0.5,"R23");
            d = PropsSI("P","Q",0.5,"T",250,"R23");
            tc.verifyEqual(c, d, "RelTol", 1e-12);
        end

        function testTwoPhaseConsistency(tc)
            T = 250.0;  Q = 0.5;
            hf = PropsSI("H","T",T,"Q",0.0,"R23");
            hg = PropsSI("H","T",T,"Q",1.0,"R23");
            hm = PropsSI("H","T",T,"Q",Q,"R23");
            tc.verifyEqual(hm, (1-Q)*hf + Q*hg, "RelTol", 1e-9);
        end

        function testCpUndefinedOnDome(tc)
            tc.verifyError(@() PropsSI("C","T",250,"Q",0.5,"R23"), ...
                "ThermoPropsMAT:NoImplementedModel");
        end

        % =================================================================
        % 4. Inversion round trips (self-consistency over the forward model)
        % =================================================================
        function testAnchoredRoundTrips(tc)
            keys = ["D","H","S","U"];
            % (P,X)->T is well-conditioned in every single-phase region.
            pStates = {[260,10e6], [350,30e6], [350,10e6], [180,5e6]};
            for s = 1:numel(pStates)
                T = pStates{s}(1);  P = pStates{s}(2);
                for kk = keys
                    Xv = PropsSI(kk,"T",T,"P",P,"R23");
                    Trec = PropsSI("T","P",P,kk,Xv,"R23");
                    tc.verifyEqual(Trec, T, "RelTol", 1e-5, ...
                        sprintf("(P,%s)->T at T=%g P=%g", kk, T, P));
                end
            end
            % (T,X)->P only where well-posed (gas/supercritical, moderate
            % density).  The dense supercritical/compressed-liquid region is
            % ill-conditioned for (T,X)->P (X in {H,S,U} nearly P-independent),
            % as documented for the other framework fluids; the well-conditioned
            % (P,X)->T direction above covers those states.
            tStates = {[260,0.5e6], [320,2e6], [350,5e6]};
            for s = 1:numel(tStates)
                T = tStates{s}(1);  P = tStates{s}(2);
                for kk = keys
                    Xv = PropsSI(kk,"T",T,"P",P,"R23");
                    Prec = PropsSI("P","T",T,kk,Xv,"R23");
                    tc.verifyEqual(Prec, P, "RelTol", 1e-4, ...
                        sprintf("(T,%s)->P at T=%g P=%g", kk, T, P));
                end
            end
        end

        function testTwoUnknownRoundTrips(tc)
            % Denser gas state chosen so the two-unknown inversion is
            % well-conditioned; the very low-density gas admits a spurious low-T
            % (D,S) root, the documented conditioning caveat (§4d).
            T = 280; P = 2e6;
            D = PropsSI("D","T",T,"P",P,"R23");
            H = PropsSI("H","T",T,"P",P,"R23");
            S = PropsSI("S","T",T,"P",P,"R23");
            tc.verifyEqual(PropsSI("T","H",H,"S",S,"R23"), T, "RelTol", 1e-4);
            tc.verifyEqual(PropsSI("P","D",D,"H",H,"R23"), P, "RelTol", 1e-4);
            tc.verifyEqual(PropsSI("T","D",D,"S",S,"R23"), T, "RelTol", 1e-4);
        end

        % =================================================================
        % 5. Error contract, aliases
        % =================================================================
        function testEnvelopeOutOfRange(tc)
            tc.verifyError(@() PropsSI("D","T",117.0,"P",1e6,"R23"), ...
                "ThermoPropsMAT:OutOfRange");   % below triple point (118.02 K)
            tc.verifyError(@() PropsSI("D","T",480.0,"P",1e6,"R23"), ...
                "ThermoPropsMAT:OutOfRange");   % above Tmax (475 K)
            tc.verifyError(@() PropsSI("D","T",300.0,"P",125e6,"R23"), ...
                "ThermoPropsMAT:OutOfRange");   % above Pmax (120 MPa)
            tc.verifyError(@() PropsSI("D","T",250.0,"P",-1.0,"R23"), ...
                "ThermoPropsMAT:OutOfRange");
        end

        function testSupercriticalSaturationOutOfRange(tc)
            % No saturation at or above the critical pressure/temperature.
            tc.verifyError(@() PropsSI("H","P",4.9e6,"Q",0.5,"R23"), ...
                "ThermoPropsMAT:OutOfRange");   % pc ~ 4.832 MPa
            tc.verifyError(@() PropsSI("H","T",300,"Q",0.5,"R23"), ...
                "ThermoPropsMAT:OutOfRange");   % Tc = 299.293 K
        end

        function testUnsupportedPair(tc)
            tc.verifyError(@() PropsSI("T","D",50,"C",1000,"R23"), ...
                "ThermoPropsMAT:UnsupportedInputPair");
        end

        function testAliases(tc)
            ref = PropsSI("D","T",250,"P",1e6,"R23");
            tc.verifyEqual(PropsSI("D","T",250,"P",1e6,"HFC23"), ref);
            tc.verifyEqual(PropsSI("D","T",250,"P",1e6,"r23"),   ref);
            tc.verifyEqual(PropsSI("DMASS","T",250,"P",1e6,"R23"), ref);
        end
    end
end

% =========================================================================
% Local helpers
% =========================================================================
function data = loadFixture(tc)
    here  = fileparts(mfilename("fullpath"));
    fpath = fullfile(here, "fixtures", "r23_penoncello2003_reference.json");
    tc.assertTrue(isfile(fpath), "Fixture file not found: " + fpath);
    data = jsondecode(fileread(fpath));
end
