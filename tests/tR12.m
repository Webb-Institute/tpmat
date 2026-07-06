classdef tR12 < matlab.unittest.TestCase
% tR12  Validation tests for the native R12 model (TASK-025).
%
%   Validates thermoprops.fluids.R12 (Marx, Pruss & Wagner 1992 pure-fluid
%   Helmholtz EOS, evaluated through the data-driven thermoprops.helmholtz engine
%   via the shared full-dome driver thermoprops.fluids.frameworkFluid).  R12's
%   residual uses only power/exponential term families (22 terms; no Gaussian, no
%   GaoB, no nonanalytic critical-region terms), so the engine evaluates the
%   COMPLETE EOS — no omitted-term exclusion band, and CoolProp declares no
%   melting line.  The EOS reduces on the critical point itself, so the native
%   saturation dome reaches the true critical (no wider near-critical exclusion,
%   contrast R134a).  Reference state is IIR (genuine assigned datum, like
%   CO2/Propane/Isobutane/R134a/R32/R22); the CoolProp default datum is carried by
%   the ideal-gas lead and EnthalpyEntropyOffset constants (standard
%   Planck-Einstein ideal-gas form reconstructed into the engine's generic alpha0
%   form, verified against CoolProp alpha0() to ~1e-14).
%
%   Levels:
%   1. Reference fixtures — all CoolProp "HEOS::R12" cases in
%      tests/fixtures/r12_marxprusswagner1992_reference.json through the public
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
%     addpath("tpmat"); results = runtests("tests/tR12.m");

    methods (TestClassSetup)
        function forceSIUnits(tc)
            original = thermoprops.getConfig();
            PropsConfig("setUnitSystem", "SI");
            tc.addTeardown(@() PropsConfig("setUnitSystem", original.unitSystem));
        end
    end

    methods (Test)

        % =================================================================
        % 1. CoolProp "HEOS::R12" fixture cases through PropsSI (SI)
        % =================================================================
        function testFixtureCases(tc)
            data = loadFixture(tc);
            tc.assertEqual(string(data.fluid), "HEOS::R12");
            cases = data.cases;
            tc.assertNotEmpty(cases);

            for k = 1:numel(cases)
                c = cases(k);
                got = PropsSI(c.outputKey, c.inputKey1, c.inputValue1, ...
                              c.inputKey2, c.inputValue2, "R12");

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
            % CoolProp 7.2.0 "HEOS::R12" values.
            tc.verifyEqual(PropsSI("D","T",300,"P",0.1e6,"R12"), 4.93876006406432, ...
                "RelTol", 1e-4, "Gas density 300 K / 0.1 MPa");
            tc.verifyEqual(PropsSI("D","T",250,"P",5e6,"R12"), 1482.251348510824, ...
                "RelTol", 1e-4, "Liquid density 250 K / 5 MPa");
            tc.verifyEqual(PropsSI("D","T",420,"P",10e6,"R12"), 836.4398765324053, ...
                "RelTol", 1e-4, "Supercritical density 420 K / 10 MPa");
            % Saturation pressure from the Maxwell solver.
            tc.verifyEqual(PropsSI("P","T",300,"Q",0.0,"R12"), 683944.1769891487, ...
                "RelTol", 1e-4, "psat(300 K)");
            % IIR reference datum: H and S at 273.15 K saturated liquid are the
            % assigned IIR values 200 kJ/kg and 1 kJ/(kg*K) (exact by definition).
            tc.verifyEqual(PropsSI("H","T",273.15,"Q",0.0,"R12"), 200000.0, ...
                "RelTol", 1e-5, "IIR datum H at 273.15 K sat liquid");
            tc.verifyEqual(PropsSI("S","T",273.15,"Q",0.0,"R12"), 1000.0, ...
                "RelTol", 1e-5, "IIR datum S at 273.15 K sat liquid");
        end

        % =================================================================
        % 3. Quality / two-phase contract
        % =================================================================
        function testTwoPhaseHandoffFromHP(tc)
            P = 1.0e6;
            hf = PropsSI("H","P",P,"Q",0.0,"R12");
            hg = PropsSI("H","P",P,"Q",1.0,"R12");
            Htgt = 0.3 * hg + 0.7 * hf;          % Q = 0.3 mixture enthalpy
            tc.verifyEqual(PropsSI("Q","P",P,"H",Htgt,"R12"), 0.3, "AbsTol", 1e-6);
            Tsat = PropsSI("T","P",P,"Q",0.0,"R12");
            tc.verifyEqual(PropsSI("T","P",P,"H",Htgt,"R12"), Tsat, "RelTol", 1e-6);
        end

        function testSinglePhaseQualityIsNaN(tc)
            tc.verifyTrue(isnan(PropsSI("Q","P",0.5e6,"H",4.0e5,"R12")));
        end

        function testQualityOrderInvariance(tc)
            a = PropsSI("H","P",1e6,"Q",0.4,"R12");
            b = PropsSI("H","Q",0.4,"P",1e6,"R12");
            tc.verifyEqual(a, b, "RelTol", 1e-12);
            c = PropsSI("P","T",300,"Q",0.5,"R12");
            d = PropsSI("P","Q",0.5,"T",300,"R12");
            tc.verifyEqual(c, d, "RelTol", 1e-12);
        end

        function testTwoPhaseConsistency(tc)
            T = 300.0;  Q = 0.5;
            hf = PropsSI("H","T",T,"Q",0.0,"R12");
            hg = PropsSI("H","T",T,"Q",1.0,"R12");
            hm = PropsSI("H","T",T,"Q",Q,"R12");
            tc.verifyEqual(hm, (1-Q)*hf + Q*hg, "RelTol", 1e-9);
        end

        function testCpUndefinedOnDome(tc)
            tc.verifyError(@() PropsSI("C","T",300,"Q",0.5,"R12"), ...
                "ThermoPropsMAT:NoImplementedModel");
        end

        % =================================================================
        % 4. Inversion round trips (self-consistency over the forward model)
        % =================================================================
        function testAnchoredRoundTrips(tc)
            keys = ["D","H","S","U"];
            % (P,X)->T is well-conditioned in every single-phase region.
            pStates = {[300,10e6], [420,30e6], [400,10e6], [250,5e6]};
            for s = 1:numel(pStates)
                T = pStates{s}(1);  P = pStates{s}(2);
                for kk = keys
                    Xv = PropsSI(kk,"T",T,"P",P,"R12");
                    Trec = PropsSI("T","P",P,kk,Xv,"R12");
                    tc.verifyEqual(Trec, T, "RelTol", 1e-5, ...
                        sprintf("(P,%s)->T at T=%g P=%g", kk, T, P));
                end
            end
            % (T,X)->P only where well-posed (gas/supercritical, moderate
            % density).  The dense supercritical/compressed-liquid region is
            % ill-conditioned for (T,X)->P (X in {H,S,U} nearly P-independent),
            % as documented for the other framework fluids; the well-conditioned
            % (P,X)->T direction above covers those states.
            tStates = {[360,1e6], [380,2e6], [410,5e6]};
            for s = 1:numel(tStates)
                T = tStates{s}(1);  P = tStates{s}(2);
                for kk = keys
                    Xv = PropsSI(kk,"T",T,"P",P,"R12");
                    Prec = PropsSI("P","T",T,kk,Xv,"R12");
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
            D = PropsSI("D","T",T,"P",P,"R12");
            H = PropsSI("H","T",T,"P",P,"R12");
            S = PropsSI("S","T",T,"P",P,"R12");
            tc.verifyEqual(PropsSI("T","H",H,"S",S,"R12"), T, "RelTol", 1e-4);
            tc.verifyEqual(PropsSI("P","D",D,"H",H,"R12"), P, "RelTol", 1e-4);
            tc.verifyEqual(PropsSI("T","D",D,"S",S,"R12"), T, "RelTol", 1e-4);
        end

        % =================================================================
        % 5. Error contract, aliases
        % =================================================================
        function testEnvelopeOutOfRange(tc)
            tc.verifyError(@() PropsSI("D","T",115.0,"P",1e6,"R12"), ...
                "ThermoPropsMAT:OutOfRange");   % below triple point (116.099 K)
            tc.verifyError(@() PropsSI("D","T",530.0,"P",1e6,"R12"), ...
                "ThermoPropsMAT:OutOfRange");   % above Tmax (525 K)
            tc.verifyError(@() PropsSI("D","T",400.0,"P",205e6,"R12"), ...
                "ThermoPropsMAT:OutOfRange");   % above Pmax (200 MPa)
            tc.verifyError(@() PropsSI("D","T",300.0,"P",-1.0,"R12"), ...
                "ThermoPropsMAT:OutOfRange");
        end

        function testSupercriticalSaturationOutOfRange(tc)
            % No saturation at or above the critical pressure/temperature.
            tc.verifyError(@() PropsSI("H","P",4.2e6,"Q",0.5,"R12"), ...
                "ThermoPropsMAT:OutOfRange");   % pc ~ 4.136 MPa
            tc.verifyError(@() PropsSI("H","T",387,"Q",0.5,"R12"), ...
                "ThermoPropsMAT:OutOfRange");   % Tc = 385.12 K
        end

        function testUnsupportedPair(tc)
            tc.verifyError(@() PropsSI("T","D",50,"C",1000,"R12"), ...
                "ThermoPropsMAT:UnsupportedInputPair");
        end

        function testAliases(tc)
            ref = PropsSI("D","T",300,"P",1e6,"R12");
            tc.verifyEqual(PropsSI("D","T",300,"P",1e6,"CFC12"), ref);
            tc.verifyEqual(PropsSI("D","T",300,"P",1e6,"r12"),   ref);
            tc.verifyEqual(PropsSI("DMASS","T",300,"P",1e6,"R12"), ref);
        end
    end
end

% =========================================================================
% Local helpers
% =========================================================================
function data = loadFixture(tc)
    here  = fileparts(mfilename("fullpath"));
    fpath = fullfile(here, "fixtures", "r12_marxprusswagner1992_reference.json");
    tc.assertTrue(isfile(fpath), "Fixture file not found: " + fpath);
    data = jsondecode(fileread(fpath));
end
