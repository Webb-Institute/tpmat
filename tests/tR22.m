classdef tR22 < matlab.unittest.TestCase
% tR22  Validation tests for the native R22 model (TASK-024).
%
%   Validates thermoprops.fluids.R22 (Kamei, Beyerlein & Jacobsen 1995 pure-fluid
%   Helmholtz EOS, evaluated through the data-driven thermoprops.helmholtz engine
%   via the shared full-dome driver thermoprops.fluids.frameworkFluid).  R22's
%   residual uses only power/exponential term families (35 terms; no Gaussian, no
%   GaoB, no nonanalytic critical-region terms), so the engine evaluates the
%   COMPLETE EOS — no omitted-term exclusion band, and CoolProp declares no
%   melting line.  The EOS reduces on the critical point itself, so the native
%   saturation dome reaches the true critical (no wider near-critical exclusion,
%   contrast R134a).  Reference state is IIR (genuine assigned datum, like
%   CO2/Propane/Isobutane/R134a/R32); the CoolProp default datum is carried by
%   the ideal-gas lead and EnthalpyEntropyOffset constants (CoolProp's
%   CP0Constant/CP0PolyT ideal-gas form was reconstructed into the engine's
%   generic alpha0 form, verified against CoolProp alpha0() to ~5e-15).
%
%   Levels:
%   1. Reference fixtures — all CoolProp "HEOS::R22" cases in
%      tests/fixtures/r22_kameibeyerleinjacobsen1995_reference.json through the
%      public PropsSI chain at the owner-approved <=1% band
%      (gas/liquid/supercritical, full saturation line via (P,Q) and (T,Q),
%      full-range corners).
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
%     addpath("tpmat"); results = runtests("tests/tR22.m");

    methods (TestClassSetup)
        function forceSIUnits(tc)
            original = thermoprops.getConfig();
            PropsConfig("setUnitSystem", "SI");
            tc.addTeardown(@() PropsConfig("setUnitSystem", original.unitSystem));
        end
    end

    methods (Test)

        % =================================================================
        % 1. CoolProp "HEOS::R22" fixture cases through PropsSI (SI)
        % =================================================================
        function testFixtureCases(tc)
            data = loadFixture(tc);
            tc.assertEqual(string(data.fluid), "HEOS::R22");
            cases = data.cases;
            tc.assertNotEmpty(cases);

            for k = 1:numel(cases)
                c = cases(k);
                got = PropsSI(c.outputKey, c.inputKey1, c.inputValue1, ...
                              c.inputKey2, c.inputValue2, "R22");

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
            % CoolProp 7.2.0 "HEOS::R22" values.
            tc.verifyEqual(PropsSI("D","T",300,"P",0.1e6,"R22"), 3.516254462, ...
                "RelTol", 1e-4, "Gas density 300 K / 0.1 MPa");
            tc.verifyEqual(PropsSI("D","T",250,"P",5e6,"R22"), 1369.412827, ...
                "RelTol", 1e-4, "Liquid density 250 K / 5 MPa");
            tc.verifyEqual(PropsSI("D","T",400,"P",10e6,"R22"), 706.5942080, ...
                "RelTol", 1e-4, "Supercritical density 400 K / 10 MPa");
            % Saturation pressure from the Maxwell solver.
            tc.verifyEqual(PropsSI("P","T",300,"Q",0.0,"R22"), 1096976.666, ...
                "RelTol", 1e-4, "psat(300 K)");
            % IIR reference datum: H and S at 273.15 K saturated liquid are the
            % assigned IIR values 200 kJ/kg and 1 kJ/(kg*K) (exact by definition).
            tc.verifyEqual(PropsSI("H","T",273.15,"Q",0.0,"R22"), 200000.0, ...
                "RelTol", 1e-5, "IIR datum H at 273.15 K sat liquid");
            tc.verifyEqual(PropsSI("S","T",273.15,"Q",0.0,"R22"), 1000.0, ...
                "RelTol", 1e-5, "IIR datum S at 273.15 K sat liquid");
        end

        % =================================================================
        % 3. Quality / two-phase contract
        % =================================================================
        function testTwoPhaseHandoffFromHP(tc)
            P = 1.0e6;
            hf = PropsSI("H","P",P,"Q",0.0,"R22");
            hg = PropsSI("H","P",P,"Q",1.0,"R22");
            Htgt = 0.3 * hg + 0.7 * hf;          % Q = 0.3 mixture enthalpy
            tc.verifyEqual(PropsSI("Q","P",P,"H",Htgt,"R22"), 0.3, "AbsTol", 1e-6);
            Tsat = PropsSI("T","P",P,"Q",0.0,"R22");
            tc.verifyEqual(PropsSI("T","P",P,"H",Htgt,"R22"), Tsat, "RelTol", 1e-6);
        end

        function testSinglePhaseQualityIsNaN(tc)
            tc.verifyTrue(isnan(PropsSI("Q","P",0.5e6,"H",4.5e5,"R22")));
        end

        function testQualityOrderInvariance(tc)
            a = PropsSI("H","P",1e6,"Q",0.4,"R22");
            b = PropsSI("H","Q",0.4,"P",1e6,"R22");
            tc.verifyEqual(a, b, "RelTol", 1e-12);
            c = PropsSI("P","T",300,"Q",0.5,"R22");
            d = PropsSI("P","Q",0.5,"T",300,"R22");
            tc.verifyEqual(c, d, "RelTol", 1e-12);
        end

        function testTwoPhaseConsistency(tc)
            T = 300.0;  Q = 0.5;
            hf = PropsSI("H","T",T,"Q",0.0,"R22");
            hg = PropsSI("H","T",T,"Q",1.0,"R22");
            hm = PropsSI("H","T",T,"Q",Q,"R22");
            tc.verifyEqual(hm, (1-Q)*hf + Q*hg, "RelTol", 1e-9);
        end

        function testCpUndefinedOnDome(tc)
            tc.verifyError(@() PropsSI("C","T",300,"Q",0.5,"R22"), ...
                "ThermoPropsMAT:NoImplementedModel");
        end

        % =================================================================
        % 4. Inversion round trips (self-consistency over the forward model)
        % =================================================================
        function testAnchoredRoundTrips(tc)
            keys = ["D","H","S","U"];
            % (P,X)->T is well-conditioned in every single-phase region.
            pStates = {[300,5e6], [420,30e6], [400,10e6], [240,5e6]};
            for s = 1:numel(pStates)
                T = pStates{s}(1);  P = pStates{s}(2);
                for kk = keys
                    Xv = PropsSI(kk,"T",T,"P",P,"R22");
                    Trec = PropsSI("T","P",P,kk,Xv,"R22");
                    tc.verifyEqual(Trec, T, "RelTol", 1e-5, ...
                        sprintf("(P,%s)->T at T=%g P=%g", kk, T, P));
                end
            end
            % (T,X)->P only where well-posed (gas/supercritical, moderate
            % density).  The dense supercritical/compressed-liquid region is
            % ill-conditioned for (T,X)->P (X in {H,S,U} nearly P-independent),
            % as documented for the other framework fluids; the well-conditioned
            % (P,X)->T direction above covers those states.
            tStates = {[350,1e6], [380,2e6], [400,5e6]};
            for s = 1:numel(tStates)
                T = tStates{s}(1);  P = tStates{s}(2);
                for kk = keys
                    Xv = PropsSI(kk,"T",T,"P",P,"R22");
                    Prec = PropsSI("P","T",T,kk,Xv,"R22");
                    tc.verifyEqual(Prec, P, "RelTol", 1e-4, ...
                        sprintf("(T,%s)->P at T=%g P=%g", kk, T, P));
                end
            end
        end

        function testTwoUnknownRoundTrips(tc)
            % Denser gas state (D ~ 74 kg/m^3) chosen so the two-unknown
            % inversion is well-conditioned; the very low-density gas (e.g.
            % 350 K / 1 MPa, D ~ 33) admits a spurious low-T (D,S) root, the
            % documented conditioning caveat for two-unknown pairs (§4d).
            T = 350; P = 2e6;
            D = PropsSI("D","T",T,"P",P,"R22");
            H = PropsSI("H","T",T,"P",P,"R22");
            S = PropsSI("S","T",T,"P",P,"R22");
            tc.verifyEqual(PropsSI("T","H",H,"S",S,"R22"), T, "RelTol", 1e-4);
            tc.verifyEqual(PropsSI("P","D",D,"H",H,"R22"), P, "RelTol", 1e-4);
            tc.verifyEqual(PropsSI("T","D",D,"S",S,"R22"), T, "RelTol", 1e-4);
        end

        % =================================================================
        % 5. Error contract, aliases
        % =================================================================
        function testEnvelopeOutOfRange(tc)
            tc.verifyError(@() PropsSI("D","T",110.0,"P",1e6,"R22"), ...
                "ThermoPropsMAT:OutOfRange");   % below triple point (115.73 K)
            tc.verifyError(@() PropsSI("D","T",560.0,"P",1e6,"R22"), ...
                "ThermoPropsMAT:OutOfRange");   % above Tmax (550 K)
            tc.verifyError(@() PropsSI("D","T",400.0,"P",62e6,"R22"), ...
                "ThermoPropsMAT:OutOfRange");   % above Pmax (60 MPa)
            tc.verifyError(@() PropsSI("D","T",300.0,"P",-1.0,"R22"), ...
                "ThermoPropsMAT:OutOfRange");
        end

        function testSupercriticalSaturationOutOfRange(tc)
            % No saturation at or above the critical pressure/temperature.
            tc.verifyError(@() PropsSI("H","P",5.2e6,"Q",0.5,"R22"), ...
                "ThermoPropsMAT:OutOfRange");   % pc ~ 4.990 MPa
            tc.verifyError(@() PropsSI("H","T",372,"Q",0.5,"R22"), ...
                "ThermoPropsMAT:OutOfRange");   % Tc = 369.295 K
        end

        function testUnsupportedPair(tc)
            tc.verifyError(@() PropsSI("T","D",50,"C",1000,"R22"), ...
                "ThermoPropsMAT:UnsupportedInputPair");
        end

        function testAliases(tc)
            ref = PropsSI("D","T",300,"P",1e6,"R22");
            tc.verifyEqual(PropsSI("D","T",300,"P",1e6,"HCFC22"), ref);
            tc.verifyEqual(PropsSI("D","T",300,"P",1e6,"r22"),   ref);
            tc.verifyEqual(PropsSI("DMASS","T",300,"P",1e6,"R22"), ref);
        end
    end
end

% =========================================================================
% Local helpers
% =========================================================================
function data = loadFixture(tc)
    here  = fileparts(mfilename("fullpath"));
    fpath = fullfile(here, "fixtures", "r22_kameibeyerleinjacobsen1995_reference.json");
    tc.assertTrue(isfile(fpath), "Fixture file not found: " + fpath);
    data = jsondecode(fileread(fpath));
end
