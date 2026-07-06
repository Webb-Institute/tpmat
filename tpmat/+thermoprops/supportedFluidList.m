function list = supportedFluidList()
% thermoprops.supportedFluidList  Return a comma-separated string of registered fluid names.
%
%   list = thermoprops.supportedFluidList()
%       Returns a single string listing the canonical name of every fluid in the
%       registry, e.g. "Water".  Intended for use in error messages.
%
%   See also thermoprops.fluidRegistry, thermoprops.dispatch

    registry = thermoprops.fluidRegistry();
    % Collect canonical names from each registry entry.
    names = strings(1, numel(registry));
    for i = 1:numel(registry)
        names(i) = registry(i).canonicalName;
    end
    list = strjoin(names, ", ");
end
