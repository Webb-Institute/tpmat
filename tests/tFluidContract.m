classdef tFluidContract < matlab.unittest.TestCase
% tFluidContract  Registry-driven cross-fluid contract harness (TASK-022).
%
%   One parametrized behavioural battery run over EVERY registered fluid with a
%   non-empty modelFunction (thermoprops.fluidRegistry), so contract
%   regressions and per-fluid transcription/copy errors are caught
%   automatically as fluids are added.  This complements — does not replace —
%   the per-fluid FIXTURE tests (tAir, tNitrogen, tCO2, tWater*), which pin
%   pointwise NUMERIC accuracy against CoolProp.  This harness covers
%   CONTRACT / BEHAVIOUR only:
%
%     * anchored 1-D round trips (P,X)->T recover the forward state;
%     * key-order invariance  (T,P) == (P,T);
%     * alias resolution returns identical values;
%     * documented guard errors throw the correct identifiers
%       (OutOfRange / UnsupportedInputPair);
%     * full-dome fluids: (P,Q)/(T,Q) mixture consistency, Q round trip,
%       single-phase Q = NaN, cp-on-dome -> NoImplementedModel;
%     * pseudo-pure fluids (Air): any Q involvement -> UnsupportedInputPair.
%
%   The per-fluid valid anchor states live in the local contractData() table
%   (not in the production registry).  testEveryRegisteredFluidHasSpec asserts
%   that every registered model-fluid has a table entry, so a newly registered
%   fluid cannot silently skip the battery.
%
%   No Python and no fixture files are read; all values come from the native
%   models through the public PropsSI boundary.
%
%   Run with:
%     addpath("tpmat"); results = runtests("tests/tFluidContract.m");

    properties (TestParameter)
        % One parameter value per registered fluid with an implemented model.
        fluid = tFluidContract.registeredModelFluids();
    end

    methods (TestClassSetup)
        function forceSIUnits(tc)
            original = thermoprops.getConfig();
            PropsConfig("setUnitSystem", "SI");
            tc.addTeardown(@() PropsConfig("setUnitSystem", original.unitSystem));
        end
    end

    methods (Test)

        function testEveryRegisteredFluidHasSpec(tc)
            % Guard: a newly registered model-fluid must declare a contract
            % spec here, or this test fails (forcing battery coverage).
            data = tFluidContract.contractData();
            for name = string(tFluidContract.registeredModelFluids())
                key = matlab.lang.makeValidName(name);   % canonical may contain parens
                tc.verifyTrue(isfield(data, key), ...
                    "No contractData() entry for registered fluid """ + name + ...
                    """ — add one so the contract battery covers it.");
            end
        end

        function testAnchoredRoundTrip(tc, fluid)
            % (P,X)->T recovers the forward single-phase state for X in {D,H,S,U}.
            s = tFluidContract.spec(fluid);
            for X = ["D", "H", "S", "U"]
                val = PropsSI(X, "T", s.gasT, "P", s.gasP, fluid);
                Trec = PropsSI("T", "P", s.gasP, X, val, fluid);
                tc.verifyEqual(Trec, s.gasT, "RelTol", 1e-6, ...
                    sprintf("%s: (P,%s)->T did not recover T", fluid, X));
            end
        end

        function testKeyOrderInvariance(tc, fluid)
            s = tFluidContract.spec(fluid);
            for out = ["D", "H", "S", "U", "C"]
                a = PropsSI(out, "T", s.gasT, "P", s.gasP, fluid);
                b = PropsSI(out, "P", s.gasP, "T", s.gasT, fluid);
                tc.verifyEqual(b, a, "AbsTol", 0, ...
                    sprintf("%s: %s differs under (T,P) vs (P,T) order", fluid, out));
            end
        end

        function testAliasResolution(tc, fluid)
            s = tFluidContract.spec(fluid);
            for out = ["D", "H", "S", "U"]
                a = PropsSI(out, "T", s.gasT, "P", s.gasP, fluid);
                b = PropsSI(out, "T", s.gasT, "P", s.gasP, s.alias);
                tc.verifyEqual(b, a, "AbsTol", 0, ...
                    sprintf("%s: alias %s gave a different %s", fluid, s.alias, out));
            end
        end

        function testGuardErrors(tc, fluid)
            s = tFluidContract.spec(fluid);
            gasH = PropsSI("H", "T", s.gasT, "P", s.gasP, fluid);
            % Out of range: T below the envelope at a moderate pressure.
            tc.verifyError(@() PropsSI("D", "T", s.oorT, "P", s.gasP, fluid), ...
                "ThermoPropsMAT:OutOfRange");
            % Unsupported pairs (universal): anchor + cp constraint; constraint + Q.
            tc.verifyError(@() PropsSI("D", "P", s.gasP, "C", 1000, fluid), ...
                "ThermoPropsMAT:UnsupportedInputPair");
            tc.verifyError(@() PropsSI("D", "H", gasH, "Q", 0.5, fluid), ...
                "ThermoPropsMAT:UnsupportedInputPair");
        end

        function testPhaseContract(tc, fluid)
            s = tFluidContract.spec(fluid);
            gasH = PropsSI("H", "T", s.gasT, "P", s.gasP, fluid);
            if s.fullDome
                % (P,Q) mixture + Q output round trip.
                Hmix = PropsSI("H", "P", s.domeP, "Q", 0.5, fluid);
                Qrec = PropsSI("Q", "P", s.domeP, "H", Hmix, fluid);
                tc.verifyEqual(Qrec, 0.5, "AbsTol", 1e-6, ...
                    sprintf("%s: Q round trip off", fluid));
                % (P,Q) and (T,Q) describe the same saturated mixture.
                Tsat = PropsSI("T", "P", s.domeP, "Q", 0, fluid);
                Dpq  = PropsSI("D", "P", s.domeP, "Q", 0.5, fluid);
                Dtq  = PropsSI("D", "T", Tsat,    "Q", 0.5, fluid);
                tc.verifyEqual(Dtq, Dpq, "RelTol", 1e-9, ...
                    sprintf("%s: (T,Q) and (P,Q) disagree", fluid));
                % Single-phase (P,H) -> Q is NaN (no exception).
                qsp = PropsSI("Q", "P", s.gasP, "H", gasH, fluid);
                tc.verifyTrue(isnan(qsp), ...
                    sprintf("%s: single-phase Q should be NaN", fluid));
                % cp undefined on the dome.
                tc.verifyError(@() PropsSI("C", "P", s.domeP, "Q", 0.5, fluid), ...
                    "ThermoPropsMAT:NoImplementedModel");
            else
                % Pseudo-pure: vapor quality is not defined.  Any Q involvement
                % raises UnsupportedInputPair.
                tc.verifyError(@() PropsSI("Q", "T", s.gasT, "P", s.gasP, fluid), ...
                    "ThermoPropsMAT:UnsupportedInputPair");
                tc.verifyError(@() PropsSI("Q", "P", s.gasP, "H", gasH, fluid), ...
                    "ThermoPropsMAT:UnsupportedInputPair");
            end
        end

    end

    methods (Static)

        function names = registeredModelFluids()
            % Canonical names of registered fluids with an implemented model.
            reg = thermoprops.fluidRegistry();
            names = {};
            for i = 1:numel(reg)
                if ~isempty(reg(i).modelFunction)
                    names{end+1} = char(reg(i).canonicalName); %#ok<AGROW>
                end
            end
        end

        function data = contractData()
            % Per-fluid contract spec: one well-conditioned single-phase gas
            % anchor, an out-of-envelope temperature, the full-dome flag, and
            % (for full-dome fluids) a clean two-phase pressure.  Keyed by
            % canonical fluid name.  States chosen well inside each validity
            % box and away from the critical/near-critical region.
            data.Water         = struct("alias", "H2O",  "gasT", 500, "gasP", 1e6, ...
                                         "oorT", 200, "fullDome", true,  "domeP", 1e6);
            data.Air           = struct("alias", "R729", "gasT", 300, "gasP", 1e6, ...
                                         "oorT", 30,  "fullDome", false, "domeP", NaN);
            data.Nitrogen      = struct("alias", "N2",   "gasT", 300, "gasP", 1e6, ...
                                         "oorT", 50,  "fullDome", true,  "domeP", 1e6);
            data.CarbonDioxide = struct("alias", "R744", "gasT", 350, "gasP", 1e6, ...
                                         "oorT", 200, "fullDome", true,  "domeP", 2e6);
            data.Ammonia       = struct("alias", "R717", "gasT", 400, "gasP", 1e6, ...
                                         "oorT", 190, "fullDome", true,  "domeP", 2e6);
            data.Propane       = struct("alias", "R290", "gasT", 350, "gasP", 1e6, ...
                                         "oorT", 80,  "fullDome", true,  "domeP", 1e6);
            data.Isobutane     = struct("alias", "R600a","gasT", 350, "gasP", 1e6, ...
                                         "oorT", 100, "fullDome", true,  "domeP", 1e6);
            data.R134a         = struct("alias", "HFC134a","gasT", 350, "gasP", 1e6, ...
                                         "oorT", 150, "fullDome", true,  "domeP", 1e6);
            data.R32           = struct("alias", "HFC32", "gasT", 330, "gasP", 1e6, ...
                                         "oorT", 130, "fullDome", true,  "domeP", 1e6);
            data.R1234yf       = struct("alias", "HFO1234yf", "gasT", 340, "gasP", 0.5e6, ...
                                         "oorT", 210, "fullDome", true,  "domeP", 1e6);
            data.R22           = struct("alias", "HCFC22", "gasT", 350, "gasP", 1e6, ...
                                         "oorT", 100, "fullDome", true,  "domeP", 1e6);
            data.R12           = struct("alias", "CFC12", "gasT", 360, "gasP", 1e6, ...
                                         "oorT", 110, "fullDome", true,  "domeP", 1e6);
            data.R143a         = struct("alias", "HFC143a", "gasT", 330, "gasP", 1e6, ...
                                         "oorT", 150, "fullDome", true,  "domeP", 1e6);
            data.R152a         = struct("alias", "HFC152a", "gasT", 340, "gasP", 1e6, ...
                                         "oorT", 150, "fullDome", true,  "domeP", 1e6);
            % R1234ze(E): canonical name has parens (not a valid struct field), so
            % the entry is keyed under the sanitized name (matlab.lang.makeValidName);
            % spec() / testEveryRegisteredFluidHasSpec apply the same sanitizer.
            data.(matlab.lang.makeValidName("R1234ze(E)")) = ...
                                  struct("alias", "R1234zeE", "gasT", 350, "gasP", 1e6, ...
                                         "oorT", 168, "fullDome", true,  "domeP", 1e6);
            data.R23           = struct("alias", "HFC23", "gasT", 260, "gasP", 0.5e6, ...
                                         "oorT", 100, "fullDome", true,  "domeP", 1e6);
        end

        function s = spec(fluid)
            data = tFluidContract.contractData();
            key = matlab.lang.makeValidName(string(fluid));   % canonical may contain parens
            assert(isfield(data, key), ...
                "tFluidContract:NoSpec", ...
                "No contract spec for fluid """ + string(fluid) + """.");
            s = data.(key);
        end

    end
end
