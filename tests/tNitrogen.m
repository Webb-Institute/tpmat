classdef tNitrogen < matlab.unittest.TestCase
% tNitrogen  Validation tests for the native Nitrogen model (TASK-012).
%
%   Validates thermoprops.fluids.Nitrogen (Span et al. 2000 pure-fluid
%   Helmholtz EOS, evaluated through the data-driven thermoprops.helmholtz
%   engine, including the new Gaussian residual term family and the
%   EOS-consistent Maxwell saturation solver) on several levels:
%
%   1. Reference fixtures — all CoolProp "HEOS::Nitrogen" cases in
%      tests/fixtures/nitrogen_span2000_reference.json through the public
%      PropsSI chain at the owner-approved <=1% band.  Covers single-phase
%      gas/liquid/supercritical, full-range corners, and saturation /
%      two-phase mixtures via both (P,Q) and (T,Q).
%
%   2. Literal CoolProp anchors — a few hardcoded CoolProp 7.2.0 values that
%      guard the coefficient transcription independently of the JSON file.
%
%   3. Quality / two-phase contract — Q output, two-phase inversion handoff,
%      single-phase Q = NaN, cp undefined on the dome.
%
%   4. Inversion round trips — anchored and two-unknown self-consistency.
%
%   5. Error contract — envelope, melting line, supercritical saturation,
%      unsupported pairs; plus aliases and one cryogenic USCS spot check.
%
%   No Python is invoked; only the checked-in JSON fixture is read.
%
%   Run with:
%     addpath("tpmat"); results = runtests("tests/tNitrogen.m");

    methods (TestClassSetup)
        function forceSIUnits(tc)
            original = thermoprops.getConfig();
            PropsConfig("setUnitSystem", "SI");
            tc.addTeardown(@() PropsConfig("setUnitSystem", original.unitSystem));
        end
    end

    methods (Test)

        % =================================================================
        % 1. CoolProp "HEOS::Nitrogen" fixture cases through PropsSI (SI)
        % =================================================================
        function testFixtureCases(tc)
            data = loadFixture(tc);
            tc.assertEqual(string(data.fluid), "HEOS::Nitrogen");
            cases = data.cases;
            tc.assertNotEmpty(cases);

            for k = 1:numel(cases)
                c = cases(k);
                got = PropsSI(c.outputKey, c.inputKey1, c.inputValue1, ...
                              c.inputKey2, c.inputValue2, "Nitrogen");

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
        % 2. Literal CoolProp anchors (transcription guard)
        % =================================================================
        function testLiteralAnchors(tc)
            % CoolProp 7.2.0 "HEOS::Nitrogen" values.
            tc.verifyEqual(PropsSI("D","T",300,"P",1e6,"Nitrogen"), 11.24877, ...
                "RelTol", 1e-4, "Gas density 300 K / 1 MPa");
            tc.verifyEqual(PropsSI("D","T",80,"P",5e6,"Nitrogen"), 806.762, ...
                "RelTol", 1e-4, "Liquid density 80 K / 5 MPa");
            tc.verifyEqual(PropsSI("C","T",130,"P",5e6,"Nitrogen"), 4659.22, ...
                "RelTol", 1e-3, "cp 130 K / 5 MPa (supercritical)");
            % Saturation pressure from the Maxwell solver.
            tc.verifyEqual(PropsSI("P","T",100,"Q",0.0,"Nitrogen"), 778275, ...
                "RelTol", 1e-4, "psat(100 K)");
        end

        % =================================================================
        % 3. Quality / two-phase contract
        % =================================================================
        function testTwoPhaseHandoffFromHP(tc)
            % (P,H) with H inside the dome -> mixture: T=Tsat, Q recovered.
            P = 1.0e6;
            hf = PropsSI("H","P",P,"Q",0.0,"Nitrogen");
            hg = PropsSI("H","P",P,"Q",1.0,"Nitrogen");
            Htgt = 0.3 * hg + 0.7 * hf;          % Q = 0.3 mixture enthalpy
            tc.verifyEqual(PropsSI("Q","P",P,"H",Htgt,"Nitrogen"), 0.3, "AbsTol", 1e-6);
            Tsat = PropsSI("T","P",P,"Q",0.0,"Nitrogen");
            tc.verifyEqual(PropsSI("T","P",P,"H",Htgt,"Nitrogen"), Tsat, "RelTol", 1e-6);
        end

        function testSinglePhaseQualityIsNaN(tc)
            % Single-phase (P,H): Q is NaN, no exception (docs §4b).
            tc.verifyTrue(isnan(PropsSI("Q","P",1e6,"H",3.0e5,"Nitrogen")));
        end

        function testQualityOrderInvariance(tc)
            a = PropsSI("H","P",1e6,"Q",0.4,"Nitrogen");
            b = PropsSI("H","Q",0.4,"P",1e6,"Nitrogen");
            tc.verifyEqual(a, b, "RelTol", 1e-12);
            c = PropsSI("P","T",100,"Q",0.5,"Nitrogen");
            d = PropsSI("P","Q",0.5,"T",100,"Nitrogen");
            tc.verifyEqual(c, d, "RelTol", 1e-12);
        end

        function testTwoPhaseConsistency(tc)
            % Mixture enthalpy is the mass-weighted average of the endpoints.
            T = 100.0;  Q = 0.5;
            hf = PropsSI("H","T",T,"Q",0.0,"Nitrogen");
            hg = PropsSI("H","T",T,"Q",1.0,"Nitrogen");
            hm = PropsSI("H","T",T,"Q",Q,"Nitrogen");
            tc.verifyEqual(hm, (1-Q)*hf + Q*hg, "RelTol", 1e-9);
        end

        function testCpUndefinedOnDome(tc)
            tc.verifyError(@() PropsSI("C","T",100,"Q",0.5,"Nitrogen"), ...
                "ThermoPropsMAT:NoImplementedModel");
        end

        % =================================================================
        % 4. Inversion round trips (self-consistency over the forward model)
        % =================================================================
        function testAnchoredRoundTrips(tc)
            states = {[300,1e6], [200,5e6], [130,8e6], [80,5e6]};  % single-phase
            keys = ["D","H","S","U"];
            for s = 1:numel(states)
                T = states{s}(1);  P = states{s}(2);
                for kk = keys
                    Xv = PropsSI(kk,"T",T,"P",P,"Nitrogen");
                    % (P,X) -> T
                    Trec = PropsSI("T","P",P,kk,Xv,"Nitrogen");
                    tc.verifyEqual(Trec, T, "RelTol", 1e-5, ...
                        sprintf("(P,%s)->T at T=%g P=%g", kk, T, P));
                    % (T,X) -> P
                    Prec = PropsSI("P","T",T,kk,Xv,"Nitrogen");
                    tc.verifyEqual(Prec, P, "RelTol", 1e-4, ...
                        sprintf("(T,%s)->P at T=%g P=%g", kk, T, P));
                end
            end
        end

        function testTwoUnknownRoundTrips(tc)
            T = 300; P = 2e6;
            D = PropsSI("D","T",T,"P",P,"Nitrogen");
            H = PropsSI("H","T",T,"P",P,"Nitrogen");
            S = PropsSI("S","T",T,"P",P,"Nitrogen");
            tc.verifyEqual(PropsSI("T","H",H,"S",S,"Nitrogen"), T, "RelTol", 1e-4);
            tc.verifyEqual(PropsSI("P","D",D,"H",H,"Nitrogen"), P, "RelTol", 1e-4);
            tc.verifyEqual(PropsSI("T","D",D,"S",S,"Nitrogen"), T, "RelTol", 1e-4);
        end

        % =================================================================
        % 5. Error contract, aliases, USCS
        % =================================================================
        function testEnvelopeOutOfRange(tc)
            tc.verifyError(@() PropsSI("D","T",50.0,"P",1e6,"Nitrogen"), ...
                "ThermoPropsMAT:OutOfRange");
            tc.verifyError(@() PropsSI("D","T",2500.0,"P",1e6,"Nitrogen"), ...
                "ThermoPropsMAT:OutOfRange");
            tc.verifyError(@() PropsSI("D","T",300.0,"P",2500e6,"Nitrogen"), ...
                "ThermoPropsMAT:OutOfRange");
            tc.verifyError(@() PropsSI("D","T",300.0,"P",-1.0,"Nitrogen"), ...
                "ThermoPropsMAT:OutOfRange");
        end

        function testMeltingLineOutOfRange(tc)
            % p_melt(70 K) ~ 32 MPa, so 70 K / 100 MPa is in the solid region.
            tc.verifyError(@() PropsSI("D","T",70.0,"P",100e6,"Nitrogen"), ...
                "ThermoPropsMAT:OutOfRange");
        end

        function testSupercriticalSaturationOutOfRange(tc)
            % No saturation at or above the critical pressure/temperature.
            tc.verifyError(@() PropsSI("H","P",5e6,"Q",0.5,"Nitrogen"), ...
                "ThermoPropsMAT:OutOfRange");
            tc.verifyError(@() PropsSI("H","T",130,"Q",0.5,"Nitrogen"), ...
                "ThermoPropsMAT:OutOfRange");
        end

        function testUnsupportedPair(tc)
            % cp is an output-only key; (D,C) is not an invertible pair.
            tc.verifyError(@() PropsSI("T","D",50,"C",1000,"Nitrogen"), ...
                "ThermoPropsMAT:UnsupportedInputPair");
        end

        function testAliases(tc)
            ref = PropsSI("D","T",300,"P",1e6,"Nitrogen");
            tc.verifyEqual(PropsSI("D","T",300,"P",1e6,"N2"),   ref);
            tc.verifyEqual(PropsSI("D","T",300,"P",1e6,"R728"), ref);
            tc.verifyEqual(PropsSI("D","T",300,"P",1e6,"NITROGEN"), ref);
            tc.verifyEqual(PropsSI("DMASS","T",300,"P",1e6,"Nitrogen"), ref);
        end

        function testUSCSCryogenic(tc)
            % Far-from-ambient USCS round trip (cryogenic; per TASK-012 scope).
            original = thermoprops.getConfig();
            PropsConfig("setUnitSystem", "US");
            tc.addTeardown(@() PropsConfig("setUnitSystem", original.unitSystem));

            cases = selectPoint(loadFixture(tc), "liquid_80K_5MPa");
            tc.assertNotEmpty(cases);
            for k = 1:numel(cases)
                c = cases(k);
                iv1 = thermoprops.convertOutputFromSI(c.inputKey1, c.inputValue1, "US");
                iv2 = thermoprops.convertOutputFromSI(c.inputKey2, c.inputValue2, "US");
                % USCS selected via the FluidProps per-call 7th argument (TASK-036).
                got = FluidProps(c.outputKey, c.inputKey1, iv1, c.inputKey2, iv2, "Nitrogen", "US");
                exp = thermoprops.convertOutputFromSI(c.outputKey, c.expectedValue, "US");
                tc.verifyEqual(got, exp, "RelTol", c.relativeTolerance, sprintf( ...
                    "USCS case '%s' out of tolerance (USCS units).", string(c.id)));
            end
        end
    end
end

% =========================================================================
% Local helpers
% =========================================================================
function data = loadFixture(tc)
    here  = fileparts(mfilename("fullpath"));
    fpath = fullfile(here, "fixtures", "nitrogen_span2000_reference.json");
    tc.assertTrue(isfile(fpath), "Fixture file not found: " + fpath);
    data = jsondecode(fileread(fpath));
end

function sel = selectPoint(data, pointId)
    cases = data.cases;
    keep  = false(numel(cases), 1);
    for k = 1:numel(cases)
        parts = split(string(cases(k).id), "__");
        keep(k) = parts(1) == pointId;
    end
    sel = cases(keep);
end
