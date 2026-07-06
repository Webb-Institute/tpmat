classdef tPropane < matlab.unittest.TestCase
% tPropane  Validation tests for the native Propane model (TASK-015).
%
%   Validates thermoprops.fluids.Propane (Lemmon, McLinden & Wagner 2009
%   pure-fluid Helmholtz EOS, evaluated through the data-driven
%   thermoprops.helmholtz engine via the shared full-dome driver
%   thermoprops.fluids.frameworkFluid).  Propane's residual uses only
%   power/exponential and Gaussian term families, so the engine evaluates the
%   COMPLETE EOS — no omitted-term exclusion band, and CoolProp declares no
%   melting line.  Reference state is IIR (genuine assigned datum, like CO2).
%
%   Levels:
%   1. Reference fixtures — all CoolProp "HEOS::n-Propane" cases in
%      tests/fixtures/propane_lemmon2009_reference.json through the public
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
%     addpath("tpmat"); results = runtests("tests/tPropane.m");

    methods (TestClassSetup)
        function forceSIUnits(tc)
            original = thermoprops.getConfig();
            PropsConfig("setUnitSystem", "SI");
            tc.addTeardown(@() PropsConfig("setUnitSystem", original.unitSystem));
        end
    end

    methods (Test)

        % =================================================================
        % 1. CoolProp "HEOS::n-Propane" fixture cases through PropsSI (SI)
        % =================================================================
        function testFixtureCases(tc)
            data = loadFixture(tc);
            tc.assertEqual(string(data.fluid), "HEOS::n-Propane");
            cases = data.cases;
            tc.assertNotEmpty(cases);

            for k = 1:numel(cases)
                c = cases(k);
                got = PropsSI(c.outputKey, c.inputKey1, c.inputValue1, ...
                              c.inputKey2, c.inputValue2, "Propane");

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
            % CoolProp 7.2.0 "HEOS::n-Propane" values.
            tc.verifyEqual(PropsSI("D","T",300,"P",0.1e6,"Propane"), 1.7959621529, ...
                "RelTol", 1e-4, "Gas density 300 K / 0.1 MPa");
            tc.verifyEqual(PropsSI("D","T",250,"P",5e6,"Propane"), 564.9080621, ...
                "RelTol", 1e-4, "Liquid density 250 K / 5 MPa");
            tc.verifyEqual(PropsSI("D","T",380,"P",10e6,"Propane"), 383.3968484, ...
                "RelTol", 1e-4, "Supercritical density 380 K / 10 MPa");
            % Saturation pressure from the Maxwell solver.
            tc.verifyEqual(PropsSI("P","T",300,"Q",0.0,"Propane"), 997682.6202, ...
                "RelTol", 1e-4, "psat(300 K)");
            % IIR reference datum: H and S at 273.15 K saturated liquid are the
            % assigned IIR values 200 kJ/kg and 1 kJ/(kg*K) (exact by definition).
            tc.verifyEqual(PropsSI("H","T",273.15,"Q",0.0,"Propane"), 200000.0, ...
                "RelTol", 1e-5, "IIR datum H at 273.15 K sat liquid");
            tc.verifyEqual(PropsSI("S","T",273.15,"Q",0.0,"Propane"), 1000.0, ...
                "RelTol", 1e-5, "IIR datum S at 273.15 K sat liquid");
        end

        % =================================================================
        % 3. Quality / two-phase contract
        % =================================================================
        function testTwoPhaseHandoffFromHP(tc)
            P = 1.0e6;
            hf = PropsSI("H","P",P,"Q",0.0,"Propane");
            hg = PropsSI("H","P",P,"Q",1.0,"Propane");
            Htgt = 0.3 * hg + 0.7 * hf;          % Q = 0.3 mixture enthalpy
            tc.verifyEqual(PropsSI("Q","P",P,"H",Htgt,"Propane"), 0.3, "AbsTol", 1e-6);
            Tsat = PropsSI("T","P",P,"Q",0.0,"Propane");
            tc.verifyEqual(PropsSI("T","P",P,"H",Htgt,"Propane"), Tsat, "RelTol", 1e-6);
        end

        function testSinglePhaseQualityIsNaN(tc)
            tc.verifyTrue(isnan(PropsSI("Q","P",0.5e6,"H",7.0e5,"Propane")));
        end

        function testQualityOrderInvariance(tc)
            a = PropsSI("H","P",1e6,"Q",0.4,"Propane");
            b = PropsSI("H","Q",0.4,"P",1e6,"Propane");
            tc.verifyEqual(a, b, "RelTol", 1e-12);
            c = PropsSI("P","T",300,"Q",0.5,"Propane");
            d = PropsSI("P","Q",0.5,"T",300,"Propane");
            tc.verifyEqual(c, d, "RelTol", 1e-12);
        end

        function testTwoPhaseConsistency(tc)
            T = 280.0;  Q = 0.5;
            hf = PropsSI("H","T",T,"Q",0.0,"Propane");
            hg = PropsSI("H","T",T,"Q",1.0,"Propane");
            hm = PropsSI("H","T",T,"Q",Q,"Propane");
            tc.verifyEqual(hm, (1-Q)*hf + Q*hg, "RelTol", 1e-9);
        end

        function testCpUndefinedOnDome(tc)
            tc.verifyError(@() PropsSI("C","T",300,"Q",0.5,"Propane"), ...
                "ThermoPropsMAT:NoImplementedModel");
        end

        % =================================================================
        % 4. Inversion round trips (self-consistency over the forward model)
        % =================================================================
        function testAnchoredRoundTrips(tc)
            keys = ["D","H","S","U"];
            % (P,X)->T is well-conditioned in every single-phase region.
            pStates = {[300,1e6], [450,30e6], [400,10e6], [250,5e6]};
            for s = 1:numel(pStates)
                T = pStates{s}(1);  P = pStates{s}(2);
                for kk = keys
                    Xv = PropsSI(kk,"T",T,"P",P,"Propane");
                    Trec = PropsSI("T","P",P,kk,Xv,"Propane");
                    tc.verifyEqual(Trec, T, "RelTol", 1e-5, ...
                        sprintf("(P,%s)->T at T=%g P=%g", kk, T, P));
                end
            end
            % (T,X)->P only where well-posed (gas/supercritical, moderate
            % density).  The dense supercritical region (e.g. 450 K/30 MPa) is
            % ill-conditioned for (T,X)->P (X in {H,S,U} nearly P-independent),
            % as documented for the other framework fluids; the well-conditioned
            % (P,X)->T direction above covers those states.
            tStates = {[400,2e6], [500,5e6], [450,10e6]};
            for s = 1:numel(tStates)
                T = tStates{s}(1);  P = tStates{s}(2);
                for kk = keys
                    Xv = PropsSI(kk,"T",T,"P",P,"Propane");
                    Prec = PropsSI("P","T",T,kk,Xv,"Propane");
                    tc.verifyEqual(Prec, P, "RelTol", 1e-4, ...
                        sprintf("(T,%s)->P at T=%g P=%g", kk, T, P));
                end
            end
        end

        function testTwoUnknownRoundTrips(tc)
            T = 350; P = 2e6;
            D = PropsSI("D","T",T,"P",P,"Propane");
            H = PropsSI("H","T",T,"P",P,"Propane");
            S = PropsSI("S","T",T,"P",P,"Propane");
            tc.verifyEqual(PropsSI("T","H",H,"S",S,"Propane"), T, "RelTol", 1e-4);
            tc.verifyEqual(PropsSI("P","D",D,"H",H,"Propane"), P, "RelTol", 1e-4);
            tc.verifyEqual(PropsSI("T","D",D,"S",S,"Propane"), T, "RelTol", 1e-4);
        end

        % =================================================================
        % 5. Error contract, aliases
        % =================================================================
        function testEnvelopeOutOfRange(tc)
            tc.verifyError(@() PropsSI("D","T",80.0,"P",1e6,"Propane"), ...
                "ThermoPropsMAT:OutOfRange");   % below triple point (85.525 K)
            tc.verifyError(@() PropsSI("D","T",700.0,"P",1e6,"Propane"), ...
                "ThermoPropsMAT:OutOfRange");   % above Tmax (650 K)
            tc.verifyError(@() PropsSI("D","T",400.0,"P",1100e6,"Propane"), ...
                "ThermoPropsMAT:OutOfRange");   % above Pmax (1000 MPa)
            tc.verifyError(@() PropsSI("D","T",300.0,"P",-1.0,"Propane"), ...
                "ThermoPropsMAT:OutOfRange");
        end

        function testSupercriticalSaturationOutOfRange(tc)
            % No saturation at or above the critical pressure/temperature.
            tc.verifyError(@() PropsSI("H","P",5e6,"Q",0.5,"Propane"), ...
                "ThermoPropsMAT:OutOfRange");   % pc ~ 4.25 MPa
            tc.verifyError(@() PropsSI("H","T",375,"Q",0.5,"Propane"), ...
                "ThermoPropsMAT:OutOfRange");   % Tc = 369.89 K
        end

        function testUnsupportedPair(tc)
            tc.verifyError(@() PropsSI("T","D",50,"C",1000,"Propane"), ...
                "ThermoPropsMAT:UnsupportedInputPair");
        end

        function testAliases(tc)
            ref = PropsSI("D","T",300,"P",1e6,"Propane");
            tc.verifyEqual(PropsSI("D","T",300,"P",1e6,"R290"),  ref);
            tc.verifyEqual(PropsSI("D","T",300,"P",1e6,"C3H8"),  ref);
            tc.verifyEqual(PropsSI("D","T",300,"P",1e6,"propane"), ref);
            tc.verifyEqual(PropsSI("DMASS","T",300,"P",1e6,"Propane"), ref);
        end
    end
end

% =========================================================================
% Local helpers
% =========================================================================
function data = loadFixture(tc)
    here  = fileparts(mfilename("fullpath"));
    fpath = fullfile(here, "fixtures", "propane_lemmon2009_reference.json");
    tc.assertTrue(isfile(fpath), "Fixture file not found: " + fpath);
    data = jsondecode(fileread(fpath));
end
