function demoAir()
% demoAir  Manual sampler for the native Air model (TASK-009).
%
%   A hands-on script that exercises FluidProps for Air across the implemented
%   single-phase surface (Lemmon 2000 pseudo-pure Helmholtz EOS).  It is NOT
%   a unit test (no pass/fail assertions); it just prints property lookups so
%   you can eyeball the numbers, tweak state points, and explore behavior
%   interactively.  Companion to demoWaterIF97.
%
%   Usage:
%     addpath("tpmat");
%     demoAir
%
%   Supported input pair (per fluidRegistry): (T,P) single phase only.
%   Validity: 60 K <= T <= 2000 K, 0 < P <= 2000 MPa, fluid side of the
%   freezing line.  Air is a pseudo-pure fluid: the two-phase wedge between
%   the bubble and dew curves raises OutOfRange, and any Q query raises
%   UnsupportedInputPair (no vapor quality is defined for a mixture with
%   temperature glide).
%
%   Output units are SI (K, Pa, kg/m^3, J/kg, J/(kg*K)).  The calls below
%   omit the optional unitSystem argument, so they always use SI;
%   PropsConfig("setUnitSystem","US") does not change them.  For US customary
%   (USCS) units, pass "US" as the 7th argument of each FluidProps call and
%   give the inputs in degR and psia.

    fprintf("\n=== ThermoPropsMAT Air (Lemmon 2000) manual sampler ===\n");
    cfg = thermoprops.getConfig();
    fprintf("Active unit system: %s\n", cfg.unitSystem);
    fprintf("(values below are stated assuming SI mode)\n");

    % -------------------------------------------------------------------------
    % 1. Single-phase (T,P) lookups across the surface.
    %    Columns: label, T [K], P [Pa].
    % -------------------------------------------------------------------------
    singlePhase = {
        "Ambient air (1 atm)",                  300,   101325
        "Compressed ambient air",               300,    1.0e6
        "Hot gas (combustor/turbine side)",     800,    1.0e6
        "Hot high-pressure gas",               1000,   10.0e6
        "High-pressure gas, room T",            300,   50.0e6
        "Cold gas near the dew side",           130,    1.0e6
        "Compressed liquid air",                100,    5.0e6
        "Compressed liquid air, deeper",        110,   10.0e6
        "Liquid near solidification (60 K)",     60,    1.0e6
        "Supercritical (above 132.63 K)",       140,   10.0e6
        "Near-maxcondentherm, steep cp",        135,    5.0e6
        "Envelope corner, hot",                2000,  100.0e6
        "Envelope corner, deep compression",    300, 1000.0e6
        "Envelope corner, extreme",            2000, 2000.0e6
    };

    fprintf("\n--- Single-phase lookups: FluidProps(out,'T',T,'P',P,'Air') ---\n");
    fprintf("  %-36s %8s %10s %10s %12s %12s %12s %10s\n", ...
            "state", "T [K]", "P [Pa]", "rho", "h [J/kg]", ...
            "s [J/kgK]", "u [J/kg]", "cp [J/kgK]");
    for k = 1:size(singlePhase,1)
        label = singlePhase{k,1};
        T = singlePhase{k,2};
        P = singlePhase{k,3};
        try
            D = FluidProps("D", "T", T, "P", P, "Air");
            H = FluidProps("H", "T", T, "P", P, "Air");
            S = FluidProps("S", "T", T, "P", P, "Air");
            U = FluidProps("U", "T", T, "P", P, "Air");
            C = FluidProps("C", "T", T, "P", P, "Air");
            fprintf("  %-36s %8.2f %10.4g %10.4f %12.5g %12.5g %12.5g %10.5g\n", ...
                    label, T, P, D, H, S, U, C);
        catch err
            fprintf("  %-36s  -> %s: %s\n", label, err.identifier, err.message);
        end
    end

    % -------------------------------------------------------------------------
    % 2. Bubble/dew ancillary curves (phase classification boundaries).
    %    These are the fitted publication curves (Eqs. (1)-(3)) used for
    %    two-phase wedge detection — informational, not property output.
    % -------------------------------------------------------------------------
    fprintf("\n--- Bubble/dew classification boundaries (ancillary curves) ---\n");
    fprintf("  %-10s %14s %14s\n", "T [K]", "p_bubble [Pa]", "p_dew [Pa]");
    dataAir = thermoprops.fluids.airData();
    for T = [70, 90, 100, 110, 120, 130, 132]
        anc = thermoprops.helmholtz.ancillaries(dataAir, T);
        fprintf("  %-10g %14.6g %14.6g\n", T, anc.pBubble_Pa, anc.pDew_Pa);
    end

    % -------------------------------------------------------------------------
    % 3. Expected-error demonstrations (so you can see the failure contract).
    % -------------------------------------------------------------------------
    fprintf("\n--- Deliberate out-of-contract calls (errors are expected) ---\n");
    showError("Two-phase wedge (100 K, 0.6 MPa)", ...
              @() FluidProps("D", "T", 100, "P", 0.6e6, "Air"));
    showError("Quality output (pseudo-pure)", ...
              @() FluidProps("Q", "T", 300, "P", 1e6, "Air"));
    showError("Quality input pair (P,Q)", ...
              @() FluidProps("D", "P", 1e5, "Q", 0.5, "Air"));
    showError("Inversion pair (P,H) — TASK-011", ...
              @() FluidProps("T", "P", 1e6, "H", 4e5, "Air"));
    showError("Below temperature range (50 K)", ...
              @() FluidProps("D", "T", 50, "P", 1e6, "Air"));
    showError("Solid region (65 K, 50 MPa)", ...
              @() FluidProps("D", "T", 65, "P", 50e6, "Air"));
    showError("Above pressure ceiling (2500 MPa)", ...
              @() FluidProps("D", "T", 300, "P", 2500e6, "Air"));

    fprintf("\n=== end of sampler ===\n\n");
end

% =========================================================================
% Local print helpers
% =========================================================================
function showError(label, fn)
    try
        fn();
        fprintf("  %-40s -> NO ERROR (unexpected)\n", label);
    catch err
        fprintf("  %-40s -> %s\n", label, err.identifier);
    end
end
