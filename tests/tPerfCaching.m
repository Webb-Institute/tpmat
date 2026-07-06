classdef tPerfCaching < matlab.unittest.TestCase
% tPerfCaching  Unit tests for the TASK-044 per-call overhead reductions.
%
%   Covers:
%     - thermoprops.fluidRegistry() is memoized: a fresh build (after
%       "clearCache") returns a struct array identical (isequal) to the
%       cached value, and each entry's precomputed aliasesUpper (O4) matches
%       upper(aliases).
%     - thermoprops.unitDefinitions() is memoized the same way (O2).
%     - "clearCache" forces a rebuild that reproduces identical content.
%     - FluidProps/PropsSI numeric output is unaffected by the hoisted
%       per-key conversion factors (O3): SI and USCS scalar/vector calls match
%       known values to the existing 1% fixture tolerance and to each other.
%     - Lightweight timing sanity check: repeated cached calls complete well
%       under a generous wall-clock bound (not a strict perf regression gate;
%       just confirms no pathological per-call rebuild).
%
%   Run with:
%     addpath("tpmat"); results = runtests("tests/tPerfCaching.m");

    methods (TestMethodSetup)
        function resetBeforeEach(~)
            PropsConfig("reset");
        end
    end

    methods (TestMethodTeardown)
        function resetAfterEach(~)
            PropsConfig("reset");
        end
    end

    methods (Test)

        % =====================================================================
        % thermoprops.fluidRegistry caching (O1) + alias index (O4)
        % =====================================================================

        function testFluidRegistryCachedCallReturnsIdenticalValue(tc)
            r1 = thermoprops.fluidRegistry();
            r2 = thermoprops.fluidRegistry();
            tc.verifyEqual(r2, r1, ...
                "A cached thermoprops.fluidRegistry() call must return the identical struct array.");
        end

        function testFluidRegistryClearCacheRebuildsIdenticalContent(tc)
            rBefore = thermoprops.fluidRegistry();
            thermoprops.fluidRegistry("clearCache");
            rAfter = thermoprops.fluidRegistry();
            % Compare via func2str for the function_handle fields: MATLAB's
            % isequal treats two independently-built anonymous handles as
            % unequal even with identical source and no captured workspace, so
            % a direct isequal(rAfter, rBefore) is not a meaningful check here.
            tc.verifyEqual(numel(rAfter), numel(rBefore));
            for i = 1:numel(rBefore)
                eBefore = rmfield(rBefore(i), {'modelFunction', 'singlePhaseStateFn'});
                eAfter  = rmfield(rAfter(i),  {'modelFunction', 'singlePhaseStateFn'});
                tc.verifyEqual(eAfter, eBefore, ...
                    "Rebuilt registry entry " + i + " must equal the original build (non-handle fields).");
                tc.verifyEqual(func2str(rAfter(i).modelFunction), func2str(rBefore(i).modelFunction), ...
                    "Rebuilt modelFunction source must match for entry " + i);
                tc.verifyEqual(class(rAfter(i).singlePhaseStateFn), class(rBefore(i).singlePhaseStateFn));
                if isa(rBefore(i).singlePhaseStateFn, 'function_handle')
                    tc.verifyEqual(func2str(rAfter(i).singlePhaseStateFn), func2str(rBefore(i).singlePhaseStateFn), ...
                        "Rebuilt singlePhaseStateFn source must match for entry " + i);
                end
            end
        end

        function testFluidRegistryAliasesUpperMatchesUpperAliases(tc)
            registry = thermoprops.fluidRegistry();
            for i = 1:numel(registry)
                tc.verifyEqual(registry(i).aliasesUpper, upper(registry(i).aliases), ...
                    "Precomputed aliasesUpper must equal upper(aliases) for entry " + i);
            end
        end

        % =====================================================================
        % thermoprops.unitDefinitions caching (O2)
        % =====================================================================

        function testUnitDefinitionsCachedCallReturnsIdenticalValue(tc)
            d1 = thermoprops.unitDefinitions();
            d2 = thermoprops.unitDefinitions();
            tc.verifyEqual(d2, d1, ...
                "A cached thermoprops.unitDefinitions() call must return the identical struct.");
        end

        function testUnitDefinitionsClearCacheRebuildsIdenticalContent(tc)
            dBefore = thermoprops.unitDefinitions();
            thermoprops.unitDefinitions("clearCache");
            dAfter = thermoprops.unitDefinitions();
            tc.verifyEqual(dAfter, dBefore, ...
                "A rebuilt unitDefinitions struct (after clearCache) must equal the original build.");
        end

        % =====================================================================
        % FluidProps numeric output unaffected by hoisted conversion (O3)
        % =====================================================================

        function testHoistedConversionMatchesUSCSScalarRoundTrip(tc)
            % SI reference, then the equivalent USCS call (TASK-036 mechanism);
            % both must agree to floating-point precision via the round trip.
            hSI = FluidProps("H", "T", 500, "P", 1.0e6, "Water");
            hUSCS = FluidProps("H", "T", 500 * 9/5, "P", 1.0e6 / 6894.757, "Water", "US");
            tc.verifyEqual(hUSCS * 2326.0, hSI, "RelTol", 1e-9, ...
                "Hoisted-factor USCS path must match the SI path within float precision.");
        end

        function testHoistedConversionVectorMatchesScalarLoop(tc)
            % Vectorized USCS call (hoisted factors) must equal a per-element
            % scalar loop (also hoisted, but n=1 each time) exactly.
            Tv = [540; 900; 1260];     % degR
            Pv = [145; 145; 145];      % psia
            hv = FluidProps("H", "T", Tv, "P", Pv, "Water", "US");
            for i = 1:numel(Tv)
                tc.verifyEqual(hv(i), FluidProps("H", "T", Tv(i), "P", Pv(i), "Water", "US"), ...
                    "Vectorized hoisted-factor result must equal the scalar call.");
            end
        end

        function testHoistedConversionSIModeIsExactIdentity(tc)
            % In SI mode the hoisted factors are exactly 1; output must equal a
            % direct dispatch call bit-for-bit.
            h1 = FluidProps("H", "T", 500, "P", 1.0e6, "Water");
            h2 = FluidProps("H", "T", 500, "P", 1.0e6, "Water", "SI");
            tc.verifyEqual(h2, h1, "SI-mode result must be bit-identical regardless of explicit unit system.");
        end

        % =====================================================================
        % Lightweight timing sanity check (not a strict regression gate)
        % =====================================================================

        function testRepeatedCachedRegistryCallsAreFast(tc)
            thermoprops.fluidRegistry();   % warm the cache
            tStart = tic;
            for i = 1:1000
                thermoprops.fluidRegistry();
            end
            elapsed = toc(tStart);
            tc.verifyLessThan(elapsed, 2.0, ...
                "1000 cached thermoprops.fluidRegistry() calls should be fast " + ...
                "(no per-call rebuild); took " + elapsed + " s.");
        end

    end
end
