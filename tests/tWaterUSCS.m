classdef tWaterUSCS < matlab.unittest.TestCase
% tWaterUSCS  End-to-end USCS-mode integration tests for Water/IF97 (TASK-008).
%
%   Exercises the one path the rest of the suite does not: the full chain
%       FluidProps -> convertInputsToSI -> WaterIF97 -> convertOutputFromSI
%   in USCS mode.  USCS is selected via FluidProps's per-call 7th argument
%   (TASK-036); the SI-only PropsSI alias cannot reach this path.  tWaterIF97
%   pins SI units in TestClassSetup, so the USCS
%   boundary is unit-tested in isolation (tConversions) but never end-to-end
%   through the model.  This class closes that gap.
%
%   Method (no new production code, no new fixtures — proposed decision #1):
%   reuse the approved CoolProp "IF97::Water" SI fixtures.  For each selected
%   case,
%     1. convert the SI fixture INPUTS to USCS units (convertOutputFromSI, the
%        exact inverse of the SI->USCS-input conversion PropsSI performs),
%     2. call FluidProps with the "US" 7th argument, which returns the
%        output in USCS units,
%     3. convert the SI fixture EXPECTED output to USCS units, and
%     4. compare in USCS units against the fixture's own tolerance.
%
%   Because the USCS<->SI factors are exact rational ratios, the comparison's
%   relative error equals the SI model-vs-fixture error plus ~1e-15 round-off;
%   asserting at the fixture's 1% band (decision #3) is therefore appropriate.
%   The density absolute tolerance (0.001 kg/m^3) is converted to USCS so the
%   absolute check stays meaningful in lbm/ft^3.
%
%   Config hygiene (decision #4): the caller's unit system is saved, USCS is
%   set for the class, and the original is restored on teardown so USCS mode
%   does not leak into other test classes in the same runtests session.
%
%   No Python is invoked; only the checked-in JSON fixture is read.
%
%   Run with:
%     addpath("tpmat"); results = runtests("tests/tWaterUSCS.m");

    methods (TestClassSetup)
        function forceUSCSUnits(tc)
            original = thermoprops.getConfig();
            PropsConfig("setUnitSystem", "US");
            tc.addTeardown(@() PropsConfig("setUnitSystem", original.unitSystem));
        end
    end

    methods (Test)

        % -----------------------------------------------------------------
        % Sanity: the chain really is in USCS mode (not silently SI).  The
        % same state queried in USCS units must differ from the SI value by
        % the documented factor — otherwise the round-trip test below could
        % pass trivially if conversion were a no-op.
        % -----------------------------------------------------------------
        function testUnitsActuallyApplied(tc)
            % H at T=500 K (=900 degR), P=1 MPa (=145.0377 psia): USCS H is
            % SI H divided by 2326 (Btu/lbm).
            Tr = 500 / (5/9);          % degR
            Pp = 1.0e6 / 6894.757;     % psia
            H_uscs = FluidProps("H", "T", Tr, "P", Pp, "Water", "US");   % per-call USCS

            cfg0 = thermoprops.getConfig();
            tc.verifyEqual(cfg0.unitSystem, "US", ...
                "Class setup should have placed the session in USCS mode.");

            % Independent SI reference via direct model call (SI in/out).
            H_si = thermoprops.fluids.WaterIF97("H", "T", 500, "P", 1.0e6);
            tc.verifyEqual(H_uscs, H_si / 2326.0, "RelTol", 1e-12, ...
                "USCS H must equal SI H / 2326 (Btu/lbm).");
        end

        % -----------------------------------------------------------------
        % One regime per method so failures localize.
        % -----------------------------------------------------------------
        function testCompressedLiquidR1(tc)
            tc.runPointUSCS("liquid_300K_1MPa");      % T=300 K, P=1 MPa
        end

        function testSuperheatedVaporR2(tc)
            tc.runPointUSCS("vapor_500K_1MPa");       % T=500 K, P=1 MPa
        end

        function testSupercriticalR3(tc)
            tc.runPointUSCS("supercrit_700K_25MPa");  % T=700 K, P=25 MPa
        end

        function testTwoPhase(tc)
            tc.runPointUSCS("twophase_Q20_1MPa");     % P=1 MPa, Q=0.2
        end
    end

    methods (Access = private)
        function runPointUSCS(tc, pointId)
            % Run every fixture case belonging to pointId through the USCS
            % round trip and verify against the fixture tolerance in USCS units.
            cases = selectPoint(loadFixture(tc), pointId);
            tc.assertNotEmpty(cases, ...
                "No fixture cases found for point '" + pointId + "'.");

            for k = 1:numel(cases)
                c = cases(k);

                % SI fixture inputs -> USCS-unit inputs (what a USCS caller types).
                iv1 = thermoprops.convertOutputFromSI(c.inputKey1, c.inputValue1, "US");
                iv2 = thermoprops.convertOutputFromSI(c.inputKey2, c.inputValue2, "US");

                % Full chain in USCS (per-call 7th arg) -> USCS-unit output.
                got = FluidProps(c.outputKey, c.inputKey1, iv1, c.inputKey2, iv2, "Water", "US");

                % SI fixture expected + tolerances -> USCS units.
                exp    = thermoprops.convertOutputFromSI(c.outputKey, c.expectedValue, "US");
                relTol = c.relativeTolerance;
                absTol = c.absoluteTolerance;          % [] when JSON null
                if ~isempty(absTol)
                    absTol = thermoprops.convertOutputFromSI(c.outputKey, absTol, "US");
                end

                relErr = abs(got - exp) / abs(exp);
                absErr = abs(got - exp);
                if ~isempty(absTol)
                    pass = (relErr <= relTol) || (absErr <= absTol);
                else
                    pass = relErr <= relTol;
                end

                tc.verifyTrue(pass, sprintf( ...
                    "USCS case '%s' out of tolerance: got=%.10g, exp=%.10g " + ...
                    "(USCS units), relErr=%.3e (relTol=%.1e), absErr=%.3e", ...
                    string(c.id), got, exp, relErr, relTol, absErr));
            end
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

function sel = selectPoint(data, pointId)
% Return the fixture cases whose id is "<pointId>__<outputKey>".
    cases = data.cases;
    keep  = false(numel(cases), 1);
    for k = 1:numel(cases)
        parts = split(string(cases(k).id), "__");
        keep(k) = parts(1) == pointId;
    end
    sel = cases(keep);
end
