function failureAndEdgeDemos()
% failureAndEdgeDemos  Demonstrate the ThermoPropsMAT error / edge contract.
%
%   Deliberately makes out-of-contract calls so you can see the identifiable
%   MATLAB errors the library throws, plus the two non-error edge cases that
%   return NaN by design.  SEEING the errors printed here is the expected,
%   correct result — this script has no "pass/fail", it documents behaviour.
%
%   Usage:
%     addpath("tpmat");
%     failureAndEdgeDemos

    fprintf("\n=== ThermoPropsMAT failure / edge demonstrations ===\n");

    % ---- Errors that SHOULD be raised (with their identifiers) -------------
    fprintf("\n--- Out-of-contract calls (an identifier is the correct outcome) ---\n");

    showError("Water above the IF97 temperature range (2000 K)", ...
        @() FluidProps("H", "T", 2000, "P", 1e6, "Water"));

    showError("Nitrogen below its triple point (50 K)", ...
        @() FluidProps("D", "T", 50, "P", 1e5, "Nitrogen"));

    showError("cp requested on the two-phase dome (R134a)", ...
        @() FluidProps("C", "P", 1e6, "Q", 0.5, "R134a"));

    showError("Vapor quality for pseudo-pure Air (no single Q)", ...
        @() FluidProps("Q", "T", 300, "P", 1e5, "Air"));

    showError("Mixing Q with a non-T/P key (H,Q) on R134a", ...
        @() FluidProps("D", "H", 2.5e5, "Q", 0.5, "R134a"));

    showError("Unknown fluid name", ...
        @() FluidProps("H", "T", 400, "P", 1e6, "Unobtanium"));

    showError("Unrecognized property key", ...
        @() FluidProps("X", "T", 300, "P", 1e5, "Water"));

    showError("Invalid unit system (7th argument)", ...
        @() FluidProps("H", "T", 300, "P", 1e5, "Water", "Imperial"));

    showError("Non-finite input value (T = Inf)", ...
        @() FluidProps("H", "T", Inf, "P", 1e5, "Water"));

    % ---- Edge cases that return NaN by design (NOT errors) -----------------
    fprintf("\n--- Designed NaN returns (no exception) ---\n");

    % A single-phase (superheated) state: quality is undefined -> NaN, not error.
    h_sup = FluidProps("H", "T", 500, "P", 1e5, "Water");      % superheated steam
    q_sup = FluidProps("Q", "P", 1e5, "H", h_sup, "Water");
    fprintf("  Q of superheated steam (P,H)        -> %s\n", nanLabel(q_sup));

    % FluidState reports undefined-for-phase fields as NaN rather than raising.
    S = FluidState("P", 1e6, "Q", 0.5, "R134a");               % two-phase mixture
    fprintf("  FluidState two-phase R134a: C = %s, Q = %.2f (C undefined on dome)\n", ...
            nanLabel(S.C), S.Q);

    % ---- A correct per-call USCS query (succeeds) --------------------------
    fprintf("\n--- A valid per-call USCS query (succeeds) ---\n");
    % Saturated-liquid water enthalpy at 14.6959 psia in USCS units.
    h_uscs = FluidProps("H", "P", 14.6959, "Q", 0, "Water", "US");
    fprintf("  FluidProps('H','P',14.6959,'Q',0,'Water','US') = %.4f Btu/lbm\n", h_uscs);

    fprintf("\n=== end ===\n\n");
end

% =========================================================================
% Local helpers
% =========================================================================
function showError(label, fn)
    try
        fn();
        fprintf("  %-52s -> NO ERROR (unexpected)\n", label);
    catch err
        fprintf("  %-52s -> %s\n", label, err.identifier);
    end
end

function s = nanLabel(x)
    if isnan(x)
        s = "NaN";
    else
        s = sprintf("%.4g", x);
    end
end
