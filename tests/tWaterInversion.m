classdef tWaterInversion < matlab.unittest.TestCase
% tWaterInversion  Phase-1 input-pair inversion tests for Water/IF97 (TASK-006).
%
%   Covers the eight 1-D-anchored pairs (one of T or P given, plus a constraint
%   in {D,H,S,U}): (P,H) (P,S) (P,U) (P,D) and (T,D) (T,H) (T,S) (T,U).
%
%   Evidence:
%     A. Reference-anchored T-recovery — invert the approved CoolProp
%        "IF97::Water" single-phase fixtures: feed (P, X_fixture) and assert the
%        recovered T matches the fixture T within 1% (dX/dT is well conditioned).
%     B. Self-consistency round trips — invert the verified forward model: feed a
%        model-computed property back and recover the anchor to 1e-6 (P-recovery
%        only where well conditioned: vapor / supercritical).
%     C. Cross-phase — a two-phase fixture H at P recovers the saturation
%        temperature and a consistent mixture density.
%     D. Degenerate inputs raise OutOfRange.
%     E. Key-order invariance.
%
%   No Python is invoked; only the checked-in JSON fixture is read.
%
%   Run with:
%     addpath("tpmat"); results = runtests("tests/tWaterInversion.m");

    methods (TestClassSetup)
        function forceSIUnits(tc)
            original = thermoprops.getConfig();
            PropsConfig("setUnitSystem", "SI");
            tc.addTeardown(@() PropsConfig("setUnitSystem", original.unitSystem));
        end
    end

    methods (Test)

        % -----------------------------------------------------------------
        % A. Reference-anchored: (P, X_fixture) -> recover T within 1%.
        % -----------------------------------------------------------------
        function testRecoverTFromFixtures(tc)
            data  = loadFixture(tc);
            cases = data.cases;
            cons  = ["H", "S", "U", "D"];
            seen  = 0;
            for k = 1:numel(cases)
                c = cases(k);
                if ~any(c.outputKey == cons), continue, end
                [T0, P0, ok] = extractTP(c);
                if ~ok, continue, end          % skip two-phase (P,Q) rows
                if skipForInversion(c), continue, end
                Xfix = c.expectedValue;
                Trec = PropsSI("T", "P", P0, c.outputKey, Xfix, "Water");
                tc.verifyEqual(Trec, T0, "RelTol", 1e-2, sprintf( ...
                    "Case '%s': recovered T=%.6g vs fixture T=%.6g (constraint %s=%.6g)", ...
                    string(c.id), Trec, T0, string(c.outputKey), Xfix));
                seen = seen + 1;
            end
            tc.verifyGreaterThanOrEqual(seen, 12, ...
                "Expected at least 12 single-phase constraint rows to invert.");
        end

        % -----------------------------------------------------------------
        % B. Self-consistency round trips over the verified forward model,
        %    BOTH directions for every state — including the compressed-liquid
        %    (T,X)->P recovery that the single-phase-first solver now resolves.
        % -----------------------------------------------------------------
        function testRoundTripAllPairs(tc)
            states = {
                300, 1e6     % compressed liquid
                400, 10e6    % compressed liquid
                500, 1e6     % superheated vapor
                700, 0.5e6   % superheated vapor
                700, 25e6    % supercritical
                800, 30e6    % supercritical
            };
            cons = ["H", "S", "U", "D"];
            for i = 1:size(states, 1)
                T0 = states{i,1}; P0 = states{i,2};
                for c = cons
                    Xm = PropsSI(c, "T", T0, "P", P0, "Water");   % model forward

                    Trec = PropsSI("T", "P", P0, c, Xm, "Water");
                    tc.verifyEqual(Trec, T0, "RelTol", 1e-6, sprintf( ...
                        "(P,%s)->T at T=%g P=%g", c, T0, P0));

                    Prec = PropsSI("P", "T", T0, c, Xm, "Water");
                    tc.verifyEqual(Prec, P0, "RelTol", 1e-6, sprintf( ...
                        "(T,%s)->P at T=%g P=%g", c, T0, P0));
                end
            end
        end

        % -----------------------------------------------------------------
        % B2. Reference-anchored liquid/vapor (T, X_fixture) -> recover P
        %     within 1% — the guarantee for the previously ill-posed case.
        % -----------------------------------------------------------------
        function testRecoverPFromFixtures(tc)
            data  = loadFixture(tc);
            cases = data.cases;
            cons  = ["H", "S", "U", "D"];
            seen  = 0;
            for k = 1:numel(cases)
                c = cases(k);
                if ~any(c.outputKey == cons), continue, end
                [T0, P0, ok] = extractTP(c);
                if ~ok, continue, end          % single-phase (T,P) rows only
                if skipForInversion(c), continue, end
                Xfix = c.expectedValue;
                Prec = PropsSI("P", "T", T0, c.outputKey, Xfix, "Water");
                tc.verifyEqual(Prec, P0, "RelTol", 1e-2, sprintf( ...
                    "Case '%s': recovered P=%.6g vs fixture P=%.6g (constraint %s=%.6g)", ...
                    string(c.id), Prec, P0, string(c.outputKey), Xfix));
                seen = seen + 1;
            end
            tc.verifyGreaterThanOrEqual(seen, 12, ...
                "Expected at least 12 single-phase constraint rows for P-recovery.");
        end

        % -----------------------------------------------------------------
        % C. Cross-phase: two-phase H at P recovers Tsat and mixture density.
        % -----------------------------------------------------------------
        function testCrossPhaseTwoPhase(tc)
            % {P, Q, H_fixture(CoolProp)}
            rows = {
                101325, 0.5, 1547261.0919230687
                1e6,    0.2, 1165570.1830052608
            };
            for i = 1:size(rows, 1)
                P = rows{i,1}; Qf = rows{i,2}; Hf = rows{i,3};
                Tsat0 = PropsSI("T", "P", P, "Q", 0, "Water");
                Trec  = PropsSI("T", "P", P, "H", Hf, "Water");
                tc.verifyEqual(Trec, Tsat0, "RelTol", 1e-9, sprintf( ...
                    "Cross-phase T at P=%g", P));
                Dmodel = PropsSI("D", "P", P, "Q", Qf, "Water");
                Drec   = PropsSI("D", "P", P, "H", Hf, "Water");
                tc.verifyEqual(Drec, Dmodel, "RelTol", 1e-2, sprintf( ...
                    "Cross-phase D at P=%g", P));
            end
        end

        % -----------------------------------------------------------------
        % D. Degenerate / out-of-domain inputs -> OutOfRange.
        % -----------------------------------------------------------------
        function testDegenerateEnthalpyTooLow(tc)
            tc.verifyError(@() PropsSI("T", "P", 1e6, "H", -1.0e6, "Water"), ...
                "ThermoPropsMAT:OutOfRange");
        end

        function testDegenerateEnthalpyTooHigh(tc)
            tc.verifyError(@() PropsSI("P", "T", 300, "H", 1.0e8, "Water"), ...
                "ThermoPropsMAT:OutOfRange");
        end

        % -----------------------------------------------------------------
        % E. Key-order invariance: (P,H) and (H,P) agree.
        % -----------------------------------------------------------------
        function testOrderInvariant(tc)
            Hm = PropsSI("H", "T", 500, "P", 1e6, "Water");
            a  = PropsSI("D", "P", 1e6, "H", Hm, "Water");
            b  = PropsSI("D", "H", Hm, "P", 1e6, "Water");
            tc.verifyEqual(a, b, "RelTol", 1e-12);
        end

        % -----------------------------------------------------------------
        % F. Quality paired with a non-P/T key is still unsupported.
        % -----------------------------------------------------------------
        function testQualityWithEnergyUnsupported(tc)
            tc.verifyError(@() PropsSI("T", "H", 2.0e6, "Q", 0.5, "Water"), ...
                "ThermoPropsMAT:UnsupportedInputPair");
        end
    end
end

% =========================================================================
% Local helpers
% =========================================================================
function data = loadFixture(tc)
    here  = fileparts(mfilename("fullpath"));
    fpath = fullfile(here, "fixtures", "water_if97_reference.json");
    tc.assertTrue(isfile(fpath), "Fixture file not found: " + fpath);
    data = jsondecode(fileread(fpath));
end

function tf = skipForInversion(c)
% Exclude the near-triple-point compressed-liquid corner from the inversion
% conditioning tests.  That row is fully pinned for the FORWARD model
% (tWaterIF97/testFixtureCases), but near the triple point liquid S/U/D are
% nearly pressure-independent (and density nearly temperature-independent), so
% (T,X)->P and (P,D)->T are ill-conditioned: the recovered STATE is
% self-consistent (X matches to ~5 digits) yet the recovered anchor cannot be
% pinned to 1%.  This is the documented conditioning limit — docs/API_AND_UNITS.md
% §4c and the TASK-006 owner note on liquid (T,X)->P conditioning.
    tf = string(c.regionLabel) == "near_triple_liquid";
end

function [T0, P0, ok] = extractTP(c)
% Return T and P input values if the case is a single-phase (T,P) row.
    T0 = NaN; P0 = NaN;
    k1 = string(c.inputKey1); k2 = string(c.inputKey2);
    if k1 == "T", T0 = c.inputValue1; end
    if k2 == "T", T0 = c.inputValue2; end
    if k1 == "P", P0 = c.inputValue1; end
    if k2 == "P", P0 = c.inputValue2; end
    ok = ~isnan(T0) && ~isnan(P0);
end
