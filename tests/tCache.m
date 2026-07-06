classdef tCache < matlab.unittest.TestCase
% tCache  Unit tests for the TASK-034 memoization cache (default ON since 2026-06-30).
%
%   Covers:
%     - Default on: PropsConfig("getCache") is true after reset; a query
%       populates the store. (TASK-034 originally shipped this default off;
%       the owner switched the default on 2026-06-30.)
%     - PropsConfig setCache/getCache round-trip (and persistence to config.json).
%     - Cache hit returns a value bit-identical to the cold (uncached) call.
%     - The cache key includes outputKey, so different outputs at the same state
%       occupy distinct slots (correctness guard beyond the owner's 5-tuple).
%     - The result cache is invalidated on a unit-system change.
%     - clearCache empties the store but leaves the enabled flag unchanged.
%     - thermoprops.cache LRU: eviction at capacity and promotion on access.
%     - setCache rejects a non-logical flag.
%
%   Side effects: writes/deletes fullfile(prefdir, "ThermoPropsMAT", "config.json")
%   and mutates the persistent result cache; both are reset before and after each
%   test, leaving the session in the SI default, cache-ON state.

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

        function testCacheEnabledByDefault(tc)
            tc.verifyTrue(logical(PropsConfig("getCache")), ...
                "Cache must default to enabled after reset (since 2026-06-30).");
            % A query with the cache on (default) must populate the store.
            FluidProps("D", "T", 300, "P", 1.0e6, "Nitrogen");
            tc.verifyEqual(thermoprops.cache("count"), 1, ...
                "An enabled-by-default cache must store the result.");
        end

        function testSetGetCacheRoundTrip(tc)
            PropsConfig("setCache", true);
            tc.verifyTrue(logical(PropsConfig("getCache")));
            PropsConfig("setCache", false);
            tc.verifyFalse(logical(PropsConfig("getCache")));
        end

        function testCacheFlagPersistsToFile(tc)
            PropsConfig("setCache", true);
            % Drop the in-session config cache so getCache must re-read the file.
            thermoprops.getConfig("clearCache");
            tc.verifyTrue(logical(PropsConfig("getCache")), ...
                "cacheEnabled must persist to config.json across a config-cache clear.");
        end

        function testSetUnitSystemPreservesCacheFlag(tc)
            PropsConfig("setCache", true);
            PropsConfig("setUnitSystem", "US");
            tc.verifyTrue(logical(PropsConfig("getCache")), ...
                "setUnitSystem must not clobber the persisted cache flag.");
        end

        function testCacheHitMatchesColdCall(tc)
            % Cold (cache explicitly off) reference value — cache defaults to
            % on since 2026-06-30, so disable it first to get a true cold call.
            PropsConfig("setCache", false);
            cold = FluidProps("D", "T", 320, "P", 2.0e6, "Nitrogen");
            tc.verifyEqual(thermoprops.cache("count"), 0, ...
                "A disabled cache must store nothing.");
            % Enable cache: first call is a miss (stores), second is a hit.
            PropsConfig("setCache", true);
            v1 = FluidProps("D", "T", 320, "P", 2.0e6, "Nitrogen");
            tc.verifyEqual(thermoprops.cache("count"), 1, "First call must store one entry.");
            v2 = FluidProps("D", "T", 320, "P", 2.0e6, "Nitrogen");
            tc.verifyEqual(thermoprops.cache("count"), 1, "A hit must not add an entry.");
            tc.verifyEqual(v1, cold, "Cached miss value must equal the cold value.");
            tc.verifyEqual(v2, v1, "Cache hit must return the identical stored value.");
        end

        function testCacheKeyIncludesOutputKey(tc)
            PropsConfig("setCache", true);
            d = FluidProps("D", "T", 320, "P", 2.0e6, "Nitrogen");
            h = FluidProps("H", "T", 320, "P", 2.0e6, "Nitrogen");
            tc.verifyEqual(thermoprops.cache("count"), 2, ...
                "Same state, different output must occupy distinct slots.");
            tc.verifyNotEqual(d, h, ...
                "Different outputs must not collide on one cache slot.");
        end

        function testInvalidatedOnUnitSystemChange(tc)
            PropsConfig("setCache", true);
            FluidProps("D", "T", 320, "P", 2.0e6, "Nitrogen");
            tc.verifyEqual(thermoprops.cache("count"), 1);
            PropsConfig("setUnitSystem", "US");
            tc.verifyEqual(thermoprops.cache("count"), 0, ...
                "A unit-system change must invalidate the result cache.");
        end

        function testClearCacheEmptiesButKeepsFlag(tc)
            PropsConfig("setCache", true);
            FluidProps("D", "T", 320, "P", 2.0e6, "Nitrogen");
            tc.verifyEqual(thermoprops.cache("count"), 1);
            PropsConfig("clearCache");
            tc.verifyEqual(thermoprops.cache("count"), 0, "clearCache must empty the store.");
            tc.verifyTrue(logical(PropsConfig("getCache")), ...
                "clearCache must leave the enabled flag unchanged.");
        end

        function testLruEvictionAtCapacity(tc)
            thermoprops.cache("clear");
            for i = 1:257
                thermoprops.cache("put", "k" + string(i), double(i));
            end
            tc.verifyEqual(thermoprops.cache("count"), 256, ...
                "Store must cap at 256 entries.");
            [hit1, ~] = thermoprops.cache("get", "k1");
            tc.verifyFalse(hit1, "The oldest entry (k1) must have been evicted.");
            [hit257, v257] = thermoprops.cache("get", "k257");
            tc.verifyTrue(hit257, "The newest entry (k257) must remain.");
            tc.verifyEqual(v257, 257);
        end

        function testLruPromotionOnAccess(tc)
            thermoprops.cache("clear");
            for i = 1:256
                thermoprops.cache("put", "k" + string(i), double(i));
            end
            % Touch k1 so it becomes most-recently-used; k2 is now the oldest.
            thermoprops.cache("get", "k1");
            thermoprops.cache("put", "k257", 257);   % evicts the LRU entry (k2)
            [hitK1, ~]  = thermoprops.cache("get", "k1");
            [hitK2, ~]  = thermoprops.cache("get", "k2");
            tc.verifyTrue(hitK1,  "Recently accessed k1 must survive eviction.");
            tc.verifyFalse(hitK2, "k2 (now LRU) must be evicted.");
        end

        function testSetCacheRejectsNonLogical(tc)
            tc.verifyError(@() PropsConfig("setCache", "maybe"), ...
                "ThermoPropsMAT:InvalidInputValue");
        end

    end
end
