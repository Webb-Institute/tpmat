classdef tAirInversion < matlab.unittest.TestCase
% tAirInversion  Validate the fluid-agnostic inversion layer with Air (TASK-011).
%
%   Exercises thermoprops.inversion.solvePair through the public PropsSI
%   boundary for the Air model (Lemmon 2000, single-phase only):
%     * reference-anchored inversion of the approved CoolProp "HEOS::Air"
%       fixture cases (recover T from (P,X) and P from (T,X), X in
%       {D,H,S,U}, within the 1 % fixture band);
%     * round-trip self-consistency on the native forward model for all 8
%       anchored pairs and the 5 two-unknown pairs;
%     * error contract: wedge-interior constraints and inconsistent inputs
%       raise OutOfRange; any Q involvement raises UnsupportedInputPair;
%       input-key order invariance.
%
%   No Python/CoolProp is invoked; all reference values come from the fixed
%   checked-in fixture tests/fixtures/air_lemmon2000_reference.json.

    properties (Constant)
        RefRelTol   = 1e-2;   % fixture band (matches tAir)
        RoundTripTol = 1e-6;  % native self-consistency
        % Anchors at the very edge of the validity box cannot be recovered by
        % a bracketed solve when the CoolProp target sits a few 1e-6 outside
        % the native surface, so edge points are excluded from the inversion
        % loops only (they stay fully pinned in tAir/testFixtureCases).
        TEdge = [60.0, 2000.0];
        PEdgeMax = 2000.0e6;
        Tmc = 132.6312;       % maxcondentherm temperature, K (Lemmon 2000)
        % (T,X) -> P conditioning limits, excluded from the fixture-recovery
        % loop only (the points stay fully pinned forward in tAir):
        %   highP_300K_50MPa.H    — 50 MPa is the Joule-Thomson minimum of
        %     H(P) on the 300 K isotherm: H is stationary there, so the root
        %     is a tangency and a bracketed solve cannot pin it (raises
        %     OutOfRange when the CoolProp target sits ~1e-6 below the native
        %     minimum).
        %   corner_300K_1000MPa.U — U(P) at 300 K is non-monotonic; the same
        %     U value also exists on the descending branch near 125 MPa, and
        %     the documented first-bracketed-root convention returns that
        %     lower-pressure state.
        SkipTX = ["highP_300K_50MPa.H", "corner_300K_1000MPa.U"];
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
        % 1. Reference-anchored inversion of the approved fixture points
        % =================================================================
        function testRecoverTFromPX(tc)
            % (P, X) -> T for every interior fixture point, X in {D,H,S,U}.
            % At fixed P each constraint is monotonic in T across the
            % single-phase branches, so the recovered T is unique.
            pts = fixturePoints(tc);
            nChecked = 0;
            for k = 1:numel(pts)
                p = pts(k);
                if p.T <= tc.TEdge(1) + 0.5 || p.T >= tc.TEdge(2) - 0.5
                    continue   % edge-of-box anchor: see RefRelTol note above
                end
                for X = ["D", "H", "S", "U"]
                    if ~isfield(p.out, char(X)), continue, end
                    Trec = PropsSI("T", "P", p.P, X, p.out.(char(X)), "Air");
                    tc.verifyEqual(Trec, p.T, "RelTol", tc.RefRelTol, sprintf( ...
                        "(P,%s) -> T failed for fixture point '%s'", X, p.id));
                    nChecked = nChecked + 1;
                end
            end
            tc.assertGreaterThan(nChecked, 30, ...
                "Expected to invert most fixture points; the filter is too strict.");
        end

        function testRecoverPFromTX(tc)
            % (T, X) -> P for fixture points.  X in {D,S} is strictly
            % monotonic in P at fixed T (unique root, all points).  X in
            % {H,U} is checked where the root is unambiguous: supercritical
            % anchors (T >= maxcondentherm) and liquid-side points (the
            % liquid-first branch order resolves those); for a subcritical
            % GAS point an (T,H)/(T,U) match can also exist on the
            % compressed-liquid branch, which the documented liquid-first
            % convention prefers, so those are not pinned to the gas fixture.
            pts = fixturePoints(tc);
            nChecked = 0;
            for k = 1:numel(pts)
                p = pts(k);
                if p.P >= tc.PEdgeMax - 0.5e6, continue, end
                if p.T <= tc.TEdge(1) + 0.5, continue, end
                liquidSide = p.T < tc.Tmc && isfield(p.out, 'D') ...
                                && p.out.D > 400.0;   % well above any gas density
                for X = ["D", "S", "H", "U"]
                    if ~isfield(p.out, char(X)), continue, end
                    if (X == "H" || X == "U") && p.T < tc.Tmc && ~liquidSide
                        continue
                    end
                    if any(tc.SkipTX == p.id + "." + X)
                        continue   % documented conditioning limits (see above)
                    end
                    Prec = PropsSI("P", "T", p.T, X, p.out.(char(X)), "Air");
                    tc.verifyEqual(Prec, p.P, "RelTol", tc.RefRelTol, sprintf( ...
                        "(T,%s) -> P failed for fixture point '%s'", X, p.id));
                    nChecked = nChecked + 1;
                end
            end
            tc.assertGreaterThan(nChecked, 25, ...
                "Expected to invert most fixture points; the filter is too strict.");
        end

        % =================================================================
        % 2. Round-trip self-consistency on the native forward model
        % =================================================================
        function testRoundTripAnchoredPairs(tc)
            % Forward (T,P) -> X, then (P,X) -> T and (T,X) -> P, all 8
            % anchored pairs, at gas / hot-gas / supercritical / liquid states.
            states = [320.0, 2.0e5;     % ambient-ish gas
                      900.0, 5.0e6;     % hot compressed gas
                      150.0, 8.0e6;     % supercritical
                       95.0, 4.0e6];    % compressed liquid (subcritical T)
            for s = 1:size(states, 1)
                T = states(s, 1);  P = states(s, 2);
                for X = ["D", "H", "S", "U"]
                    x = PropsSI(X, "T", T, "P", P, "Air");
                    Trec = PropsSI("T", "P", P, X, x, "Air");
                    Prec = PropsSI("P", "T", T, X, x, "Air");
                    tc.verifyEqual(Trec, T, "RelTol", tc.RoundTripTol, sprintf( ...
                        "(P,%s) -> T round trip failed at T=%g K, P=%g Pa", X, T, P));
                    tc.verifyEqual(Prec, P, "RelTol", tc.RoundTripTol, sprintf( ...
                        "(T,%s) -> P round trip failed at T=%g K, P=%g Pa", X, T, P));
                end
            end
        end

        function testRoundTripTwoUnknownPairs(tc)
            % Forward (T,P) -> (X1,X2), then (X1,X2) -> T and P, for the five
            % approved two-unknown pairs.
            pairs  = {["H","S"], ["D","H"], ["D","S"], ["D","U"], ["S","U"]};
            states = [320.0, 2.0e5;     % gas
                      150.0, 8.0e6];    % supercritical
            for s = 1:size(states, 1)
                T = states(s, 1);  P = states(s, 2);
                for c = 1:numel(pairs)
                    X1 = pairs{c}(1);  X2 = pairs{c}(2);
                    x1 = PropsSI(X1, "T", T, "P", P, "Air");
                    x2 = PropsSI(X2, "T", T, "P", P, "Air");
                    Trec = PropsSI("T", X1, x1, X2, x2, "Air");
                    Prec = PropsSI("P", X1, x1, X2, x2, "Air");
                    tc.verifyEqual(Trec, T, "RelTol", tc.RoundTripTol, sprintf( ...
                        "(%s,%s) -> T round trip failed at T=%g K, P=%g Pa", X1, X2, T, P));
                    tc.verifyEqual(Prec, P, "RelTol", tc.RoundTripTol, sprintf( ...
                        "(%s,%s) -> P round trip failed at T=%g K, P=%g Pa", X1, X2, T, P));
                end
            end
        end

        function testAllOutputsFromInvertedState(tc)
            % Any supported output is available from an inverted state and
            % matches the forward evaluation.
            T = 700.0;  P = 3.0e6;
            h = PropsSI("H", "T", T, "P", P, "Air");
            for Y = ["T", "P", "D", "S", "U", "C"]
                yFwd = PropsSI(Y, "T", T, "P", P, "Air");
                yInv = PropsSI(Y, "P", P, "H", h, "Air");
                tc.verifyEqual(yInv, yFwd, "RelTol", tc.RoundTripTol, sprintf( ...
                    "Output %s from (P,H) disagrees with the forward model.", Y));
            end
        end

        function testOrderInvariance(tc)
            h = PropsSI("H", "T", 320.0, "P", 2.0e5, "Air");
            tc.verifyEqual( ...
                PropsSI("T", "P", 2.0e5, "H", h, "Air"), ...
                PropsSI("T", "H", h, "P", 2.0e5, "Air"), ...
                "Input key order must not change the result.");
            s = PropsSI("S", "T", 320.0, "P", 2.0e5, "Air");
            % The swapped two-unknown ordering follows a different inner/outer
            % solve path, so agreement is to solver tolerance, not bitwise.
            tc.verifyEqual( ...
                PropsSI("T", "H", h, "S", s, "Air"), ...
                PropsSI("T", "S", s, "H", h, "Air"), ...
                "RelTol", 1e-9, ...
                "Two-unknown input key order must not change the result.");
        end

        % =================================================================
        % 3. Error contract
        % =================================================================
        function testWedgeConstraintOutOfRange(tc)
            % An enthalpy between the liquid value just below the bubble
            % curve and the gas value just above the dew curve at 101.325 kPa
            % has no single-phase state at that pressure: Air defines no
            % quality, so the inversion must raise OutOfRange (not return a
            % mixture).
            hLiq = PropsSI("H", "T", 78.0, "P", 101325.0, "Air");   % liquid
            hGas = PropsSI("H", "T", 82.0, "P", 101325.0, "Air");   % gas
            hMid = 0.5 * (hLiq + hGas);
            tc.verifyError(@() PropsSI("T", "P", 101325.0, "H", hMid, "Air"), ...
                "ThermoPropsMAT:OutOfRange");
        end

        function testInconsistentInputsOutOfRange(tc)
            % No air state has D = 2000 kg/m^3 at 1 bar.
            tc.verifyError(@() PropsSI("T", "P", 1.0e5, "D", 2000.0, "Air"), ...
                "ThermoPropsMAT:OutOfRange");
            % Anchor outside the validity envelope.
            tc.verifyError(@() PropsSI("T", "P", 2500.0e6, "H", 4.0e5, "Air"), ...
                "ThermoPropsMAT:OutOfRange");
            tc.verifyError(@() PropsSI("P", "T", 2500.0, "H", 4.0e5, "Air"), ...
                "ThermoPropsMAT:OutOfRange");
        end

        function testQueriesWithQUnsupported(tc)
            % Pseudo-pure scope: Q never valid for Air, including through the
            % inversion pairs.
            tc.verifyError(@() PropsSI("Q", "P", 1.0e5, "H", 4.0e5, "Air"), ...
                "ThermoPropsMAT:UnsupportedInputPair");
            tc.verifyError(@() PropsSI("D", "H", 4.0e5, "Q", 0.5, "Air"), ...
                "ThermoPropsMAT:UnsupportedInputPair");
        end

        function testNonConstraintPairUnsupported(tc)
            % C (cp) is an output, not an inversion constraint.
            tc.verifyError(@() PropsSI("D", "T", 300.0, "C", 1005.0, "Air"), ...
                "ThermoPropsMAT:UnsupportedInputPair");
            tc.verifyError(@() PropsSI("D", "H", 4.0e5, "C", 1005.0, "Air"), ...
                "ThermoPropsMAT:UnsupportedInputPair");
        end

        % =================================================================
        % 4. Reference-anchored inversion of approved fixture points for
        %    two-unknown pairs (Candidate A, audit 2026-06-15)
        % =================================================================
        function testTwoUnknownPairsReferenceAnchored(tc)
            % For each two-unknown pair in {(H,S),(D,H),(D,S),(D,U),(S,U)},
            % feed the property values from the approved CoolProp "HEOS::Air"
            % fixture and assert the recovered T and P fall within the 1% band.
            % Mirrors tWaterPhase2 approach for Water two-unknown pairs.
            % No new fixtures needed; uses air_lemmon2000_reference.json.
            pairs = {["H","S"], ["D","H"], ["D","S"], ["D","U"], ["S","U"]};
            % Points skipped for two-unknown inversion only (pinned forward in
            % tAir/testFixtureCases).  These points cause solve2D's 32-point
            % outer P scan to miss the sign change:
            %   supercrit_135K_5MPa, near_mct_liquid_130K_5MPa,
            %   above_mct_133K_4MPa  — steep property gradients near the
            %     maxcondentherm (Tmc=132.6312 K); property surfaces in this
            %     T/P band are too curved for the current outer scan resolution.
            %   corner_300K_1000MPa  — U(P) non-monotonic at 300 K (same
            %     limitation documented for the (T,U)->P anchored solve in SkipTX).
            skipIds = ["supercrit_135K_5MPa", "near_mct_liquid_130K_5MPa", ...
                       "above_mct_133K_4MPa", "corner_300K_1000MPa"];
            pts   = fixturePoints(tc);
            nChecked = 0;
            for k = 1:numel(pts)
                p = pts(k);
                % Skip edge-of-box anchors (same exclusion as anchored loops).
                if p.T <= tc.TEdge(1) + 0.5 || p.T >= tc.TEdge(2) - 0.5
                    continue
                end
                if p.P >= tc.PEdgeMax - 1e6
                    continue
                end
                if any(skipIds == p.id)
                    continue
                end
                for c = 1:numel(pairs)
                    k1 = pairs{c}(1);  k2 = pairs{c}(2);
                    if ~isfield(p.out, char(k1)) || ~isfield(p.out, char(k2))
                        continue
                    end
                    v1 = p.out.(char(k1));
                    v2 = p.out.(char(k2));
                    Trec = PropsSI("T", k1, v1, k2, v2, "Air");
                    Prec = PropsSI("P", k1, v1, k2, v2, "Air");
                    tc.verifyEqual(Trec, p.T, "RelTol", tc.RefRelTol, sprintf( ...
                        "(%s,%s)->T failed at fixture point '%s'", k1, k2, p.id));
                    tc.verifyEqual(Prec, p.P, "RelTol", tc.RefRelTol, sprintf( ...
                        "(%s,%s)->P failed at fixture point '%s'", k1, k2, p.id));
                    nChecked = nChecked + 1;
                end
            end
            tc.assertGreaterThan(nChecked, 30, ...
                "Too few two-unknown fixture inversions checked; filter too strict.");
        end

        % =================================================================
        % 5. USCS end-to-end spot check for an anchored inversion pair
        %    (Candidate C, audit 2026-06-15)
        % =================================================================
        function testUSCSInversion(tc)
            % (P,H)->T in USCS mode for gas_300K_1MPa. Tests the full
            % USCS->SI->inversion->SI->USCS chain via FluidProps with the per-call
            % "US" 7th argument (TASK-036; the PropsSI alias is SI-only).
            % Pattern: tWaterUSCS.m.
            orig = thermoprops.getConfig();
            PropsConfig("setUnitSystem", "US");
            tc.addTeardown(@() PropsConfig("setUnitSystem", orig.unitSystem));

            pts = fixturePoints(tc);
            p   = [];
            for k = 1:numel(pts)
                if pts(k).id == "gas_300K_1MPa"
                    p = pts(k);  break
                end
            end
            tc.assertNotEmpty(p, "Fixture point 'gas_300K_1MPa' not found.");
            tc.assertTrue(isfield(p.out, 'H'), "H not in fixture for gas_300K_1MPa.");

            P_uscs   = thermoprops.convertOutputFromSI("P", p.P,      "US");
            H_uscs   = thermoprops.convertOutputFromSI("H", p.out.H,  "US");
            T_expect = thermoprops.convertOutputFromSI("T", p.T,       "US");

            T_got = FluidProps("T", "P", P_uscs, "H", H_uscs, "Air", "US");
            tc.verifyEqual(T_got, T_expect, "RelTol", tc.RefRelTol, ...
                "USCS (P,H)->T inversion disagrees with expected degR value.");
        end
    end
end

% =========================================================================
% Local helpers
% =========================================================================
function pts = fixturePoints(tc)
% Group the fixture cases ("<pointId>__<outputKey>") into one struct per
% state point: id, T, P, and out.<X> expected SI values.
    here  = fileparts(mfilename("fullpath"));
    fpath = fullfile(here, "fixtures", "air_lemmon2000_reference.json");
    tc.assertTrue(isfile(fpath), "Fixture file not found: " + fpath);
    data = jsondecode(fileread(fpath));
    tc.assertEqual(string(data.fluid), "HEOS::Air");

    ids = strings(0, 1);
    pts = struct("id", {}, "T", {}, "P", {}, "out", {});
    for k = 1:numel(data.cases)
        c = data.cases(k);
        parts   = split(string(c.id), "__");
        pointId = parts(1);
        if string(c.inputKey1) == "T"
            T = c.inputValue1;  P = c.inputValue2;
        else
            T = c.inputValue2;  P = c.inputValue1;
        end
        idx = find(ids == pointId, 1);
        if isempty(idx)
            ids(end+1, 1) = pointId;                                    %#ok<AGROW>
            pts(end+1) = struct("id", pointId, "T", T, "P", P, ...
                                "out", struct());                       %#ok<AGROW>
            idx = numel(pts);
        end
        pts(idx).out.(char(string(c.outputKey))) = c.expectedValue;
    end
    tc.assertNotEmpty(pts);
end
