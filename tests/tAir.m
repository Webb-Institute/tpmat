classdef tAir < matlab.unittest.TestCase
% tAir  Validation tests for the native Air model (TASK-009).
%
%   Validates thermoprops.fluids.Air (Lemmon 2000 pseudo-pure Helmholtz EOS,
%   evaluated through the data-driven thermoprops.helmholtz engine) on three
%   levels:
%
%   1. Transcription anchors — appendix Table A1/A2 property rows of the
%      publication itself (Lemmon, Jacobsen, Penoncello & Friend (2000),
%      J. Phys. Chem. Ref. Data 29(3)), checked in the paper's own molar
%      units and PAPER datum (the recorded NBP datum shift is removed before
%      comparison).  This ties the coefficient transcription to the standard
%      independently of CoolProp.  Tolerance 3e-4 reflects the tables'
%      5-significant-figure rounding, not model error.
%
%   2. Reference fixtures — all CoolProp "HEOS::Air" cases in
%      tests/fixtures/air_lemmon2000_reference.json through the public
%      PropsSI chain at the owner-approved <=1% band.  (Owner directive
%      2026-06-11: the CoolProp molar mass 28.96546 g/mol is used at the
%      mass-basis boundary, so native-vs-fixture agreement is ~1e-5; the
%      molar EOS itself is the publication transcription.)
%
%   3. Error contract — two-phase wedge, envelope, freezing line, quality,
%      and unsupported input pairs; plus one end-to-end USCS spot check
%      (tWaterUSCS pattern).
%
%   No Python is invoked; only the checked-in JSON fixture is read.
%
%   Run with:
%     addpath("tpmat"); results = runtests("tests/tAir.m");

    properties (Constant)
        % Paper-table anchor tolerance (Table A1/A2 are rounded to ~5
        % significant figures; the model itself reproduces them to ~1e-9).
        AnchorRelTol = 3e-4;
    end

    methods (TestClassSetup)
        function forceSIUnits(tc)
            original = thermoprops.getConfig();
            PropsConfig("setUnitSystem", "SI");
            tc.addTeardown(@() PropsConfig("setUnitSystem", original.unitSystem));
        end
    end

    methods (Test)

        % =================================================================
        % 1. Publication transcription anchors (paper datum, molar units)
        % =================================================================
        function testPaperTableA2Gas(tc)
            % Table A2, 0.5 MPa isobar, 300 K row.
            tc.verifyAnchor(300.0, 0.5e6, 0.20075, 6179.8, 8670.5, 185.50, 29.33);
        end

        function testPaperTableA2HotGas(tc)
            % Table A2, 0.5 MPa isobar, 1000 K and 2000 K rows.
            tc.verifyAnchor(1000.0, 0.5e6, 0.060042, 21990.0, 30318.0, 222.26, 33.06);
            tc.verifyAnchor(2000.0, 0.5e6, 0.030042, 48610.0, 65254.0, 246.35, 36.21);
        end

        function testPaperTableA2Liquid(tc)
            % Table A2, 1.0 MPa isobar, 60 K row (compressed liquid at the
            % low-temperature envelope edge).
            tc.verifyAnchor(60.0, 1.0e6, 33.083, -4707.2, -4677.0, 71.002, 54.97);
        end

        function testPaperTableA2HighPressure(tc)
            % Table A2, 1000.0 MPa isobar, 250 K row (deep-compression corner).
            tc.verifyAnchor(250.0, 1000.0e6, 41.252, 1740.0, 25981.0, 103.31, 43.16);
        end

        function testPaperNBPDensity(tc)
            % "Fixed Points for Air": normal-boiling-point liquid density
            % 30.216 mol/dm^3 at 78.903 K (computed on the bubble curve at
            % 101.325 kPa).  Evaluated just above the bubble pressure so the
            % single-phase liquid solve applies.
            D = PropsSI("D", "T", 78.903, "P", 101326.0, "Air");
            M = thermoprops.fluids.airData().M_kgmol;
            tc.verifyEqual(D / M / 1000, 30.216, "RelTol", 1e-4, ...
                "NBP liquid density should match the publication fixed point.");
        end

        % =================================================================
        % 2. CoolProp "HEOS::Air" fixture cases through PropsSI (SI mode)
        % =================================================================
        function testFixtureCases(tc)
            data = loadFixture(tc);
            tc.assertEqual(string(data.fluid), "HEOS::Air");
            cases = data.cases;
            tc.assertNotEmpty(cases);

            for k = 1:numel(cases)
                c = cases(k);
                got = PropsSI(c.outputKey, c.inputKey1, c.inputValue1, ...
                              c.inputKey2, c.inputValue2, "Air");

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
        % 3. Error contract
        % =================================================================
        function testTwoPhaseWedgeOutOfRange(tc)
            % At 100 K the ancillaries give pdew ~0.567 MPa, pbubble ~0.663
            % MPa (cf. Table A1); 0.6 MPa lies inside the two-phase wedge.
            tc.verifyError(@() PropsSI("D", "T", 100.0, "P", 0.6e6, "Air"), ...
                "ThermoPropsMAT:OutOfRange");
        end

        function testEnvelopeOutOfRange(tc)
            % Below/above the publication temperature range.
            tc.verifyError(@() PropsSI("D", "T",   50.0, "P", 1.0e6, "Air"), ...
                "ThermoPropsMAT:OutOfRange");
            tc.verifyError(@() PropsSI("D", "T", 2500.0, "P", 1.0e6, "Air"), ...
                "ThermoPropsMAT:OutOfRange");
            % Above the publication pressure ceiling; non-positive pressure.
            tc.verifyError(@() PropsSI("D", "T", 300.0, "P", 2500.0e6, "Air"), ...
                "ThermoPropsMAT:OutOfRange");
            tc.verifyError(@() PropsSI("D", "T", 300.0, "P", -1.0, "Air"), ...
                "ThermoPropsMAT:OutOfRange");
        end

        function testFreezingLineOutOfRange(tc)
            % Eq. (8) freezing line: p_freeze(65 K) ~ 30 MPa, so 65 K / 50 MPa
            % is in the solid region.
            tc.verifyError(@() PropsSI("D", "T", 65.0, "P", 50.0e6, "Air"), ...
                "ThermoPropsMAT:OutOfRange");
        end

        function testQualityUnsupported(tc)
            % Pseudo-pure scope: no quality input or output for Air.
            tc.verifyError(@() PropsSI("Q", "T", 300.0, "P", 1.0e6, "Air"), ...
                "ThermoPropsMAT:UnsupportedInputPair");
            tc.verifyError(@() PropsSI("D", "P", 1.0e5, "Q", 0.5, "Air"), ...
                "ThermoPropsMAT:UnsupportedInputPair");
            tc.verifyError(@() PropsSI("D", "T", 100.0, "Q", 0.0, "Air"), ...
                "ThermoPropsMAT:UnsupportedInputPair");
        end

        function testNonConstraintPairsUnsupported(tc)
            % Anchored/two-unknown pairs are supported via the TASK-011
            % fluid-agnostic layer (see tAirInversion); pairs using C (an
            % output-only key) must still fail clearly.
            tc.verifyError(@() PropsSI("D", "T", 300.0, "C", 1005.0, "Air"), ...
                "ThermoPropsMAT:UnsupportedInputPair");
            tc.verifyError(@() PropsSI("D", "H", 4.0e5, "C", 1005.0, "Air"), ...
                "ThermoPropsMAT:UnsupportedInputPair");
        end

        function testAliasesAndKeyForms(tc)
            ref = PropsSI("D", "T", 300.0, "P", 1.0e6, "Air");
            tc.verifyEqual(PropsSI("D", "T", 300.0, "P", 1.0e6, "R729"), ref);
            tc.verifyEqual(PropsSI("D", "T", 300.0, "P", 1.0e6, "AIR"),  ref);
            tc.verifyEqual(PropsSI("DMASS", "T", 300.0, "P", 1.0e6, "Air"), ref);
            tc.verifyEqual(PropsSI("CPMASS", "T", 300.0, "P", 1.0e6, "Air"), ...
                           PropsSI("C", "T", 300.0, "P", 1.0e6, "Air"));
        end

        % =================================================================
        % 4. One end-to-end USCS spot check (tWaterUSCS pattern)
        % =================================================================
        function testUSCSEndToEnd(tc)
            original = thermoprops.getConfig();
            PropsConfig("setUnitSystem", "US");
            tc.addTeardown(@() PropsConfig("setUnitSystem", original.unitSystem));

            cases = selectPoint(loadFixture(tc), "gas_300K_1MPa");
            tc.assertNotEmpty(cases);

            for k = 1:numel(cases)
                c = cases(k);
                iv1 = thermoprops.convertOutputFromSI(c.inputKey1, c.inputValue1, "US");
                iv2 = thermoprops.convertOutputFromSI(c.inputKey2, c.inputValue2, "US");
                % USCS selected via the FluidProps per-call 7th argument (TASK-036).
                got = FluidProps(c.outputKey, c.inputKey1, iv1, c.inputKey2, iv2, "Air", "US");
                exp = thermoprops.convertOutputFromSI(c.outputKey, c.expectedValue, "US");
                tc.verifyEqual(got, exp, "RelTol", c.relativeTolerance, sprintf( ...
                    "USCS case '%s' out of tolerance (USCS units).", string(c.id)));
            end
        end
    end

    methods (Access = private)
        function verifyAnchor(tc, T, P, rhoTbl, uTbl, hTbl, sTbl, cpTbl)
            % Compare the native model against one publication table row.
            % Table values are molar (mol/dm^3, J/mol, J/(mol*K)) on the
            % PAPER datum; native output is mass-basis SI on the NBP datum,
            % so the recorded datum shift is removed before comparison.
            % Multiplying by the SAME molar mass airData uses recovers the
            % engine's molar values exactly, so the anchor is independent of
            % the M choice at the mass boundary.
            d = thermoprops.fluids.airData();
            shift = d.datumShift;
            M = d.M_kgmol;

            rho = PropsSI("D", "T", T, "P", P, "Air") / M / 1000;          % mol/dm^3
            u   = PropsSI("U", "T", T, "P", P, "Air") * M - shift.deltaH_Jmol;
            h   = PropsSI("H", "T", T, "P", P, "Air") * M - shift.deltaH_Jmol;
            s   = PropsSI("S", "T", T, "P", P, "Air") * M - shift.deltaS_JmolK;
            cp  = PropsSI("C", "T", T, "P", P, "Air") * M;

            tol = tc.AnchorRelTol;
            lbl = sprintf(" mismatch vs Table A2 row T=%g K, p=%g Pa", T, P);
            tc.verifyEqual(rho, rhoTbl, "RelTol", tol, "Density (mol/dm^3)" + lbl);
            tc.verifyEqual(u,   uTbl,   "RelTol", tol, "Internal energy (J/mol)" + lbl);
            tc.verifyEqual(h,   hTbl,   "RelTol", tol, "Enthalpy (J/mol)" + lbl);
            tc.verifyEqual(s,   sTbl,   "RelTol", tol, "Entropy (J/(mol*K))" + lbl);
            tc.verifyEqual(cp,  cpTbl,  "RelTol", tol, "cp (J/(mol*K))" + lbl);
        end
    end
end

% =========================================================================
% Local helpers
% =========================================================================
function data = loadFixture(tc)
    here  = fileparts(mfilename("fullpath"));
    fpath = fullfile(here, "fixtures", "air_lemmon2000_reference.json");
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
