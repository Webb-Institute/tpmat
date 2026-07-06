function varargout = cache(action, key, value)
% thermoprops.cache  Fixed-capacity LRU memoization of SI-boundary property results.
%
%   [hit, value] = thermoprops.cache("get", key)
%       Look up a cached SI output by its string key.  hit is a logical; value
%       is the cached double on a hit and NaN on a miss.  A hit promotes the
%       entry to most-recently-used.
%
%   thermoprops.cache("put", key, value)
%       Insert or update an entry.  At capacity the least-recently-used entry
%       is evicted before the new one is appended.
%
%   thermoprops.cache("clear")
%       Empty the store (used on PropsConfig setCache / setUnitSystem / reset /
%       clearCache).
%
%   n = thermoprops.cache("count")
%       Number of stored entries (inspection / testing).
%
%   Design (TASK-034)
%   -----------------
%   Default on (since 2026-06-30): thermoprops.dispatch calls "get"/"put"
%   unless PropsConfig("setCache", false) has been set, so a disabled cache
%   adds no work here.  Storage is a persistent pair of parallel arrays — string keys and
%   double values — ordered least-recently-used first (index 1 oldest, end
%   newest).  Capacity is fixed at 256 entries (each entry is one string key
%   plus one double, so the whole store stays well under 1 KB).  Base MATLAB
%   only — no containers.Map, no dictionary — for R2019b compatibility.
%
%   The cached value is the SI output (post convertInputsToSI, pre
%   convertOutputFromSI), so SI and USCS calls to the same physical state share
%   one slot.  The key is built by the caller from the SI-boundary query tuple.
%
%   See also thermoprops.dispatch, PropsConfig

    persistent keys vals
    capacity = 256;
    if isempty(keys)
        keys = strings(0, 1);
        vals = zeros(0, 1);
    end

    switch action

        case "get"
            idx = find(keys == key, 1);
            if isempty(idx)
                varargout = {false, NaN};
            else
                v = vals(idx);
                % Promote to most-recently-used (move to the end).  Rebuild via a
                % logical keep-mask + concatenation; in-place element deletion
                % (keys(idx)=[]) is unreliable on string arrays.
                keep = true(numel(keys), 1);
                keep(idx) = false;
                keys = [keys(keep); key];
                vals = [vals(keep); v];
                varargout = {true, v};
            end

        case "put"
            idx = find(keys == key, 1);
            if ~isempty(idx)
                % Drop any existing entry so the new one refreshes recency.
                keep = true(numel(keys), 1);
                keep(idx) = false;
                keys = keys(keep);
                vals = vals(keep);
            end
            keys = [keys; key];
            vals = [vals; value];
            if numel(keys) > capacity
                % Evict the least-recently-used entry (index 1).
                keys = keys(2:end);
                vals = vals(2:end);
            end
            varargout = {};

        case "clear"
            keys = strings(0, 1);
            vals = zeros(0, 1);
            varargout = {};

        case "count"
            varargout = {numel(keys)};

        otherwise
            error("ThermoPropsMAT:InvalidAction", ...
                "Unknown thermoprops.cache action ""%s"".\n" + ...
                "  Valid actions: get, put, clear, count", action);
    end
end
