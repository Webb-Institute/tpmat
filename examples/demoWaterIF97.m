function demoWaterIF97()
% demoWaterIF97  Manual sampler for the native Water/IF97 model (TASK-004).
%
%   A hands-on script that exercises FluidProps for Water across every major
%   region of the IAPWS-IF97 surface.  It is NOT a unit test (no pass/fail
%   assertions); it just prints property lookups so you can eyeball the
%   numbers, tweak state points, and explore behavior interactively.
%
%   Usage:
%     addpath("tpmat");
%     demoWaterIF97
%
%   Supported input pairs (per fluidRegistry): (T,P) single phase, (P,Q)
%   saturation/two-phase.  Single-phase validity: 273.15 <= T <= 1073.15 K,
%   0 < P <= 100 MPa.  Two-phase via (P,Q) is limited to Tsat <= 623.15 K
%   (P up to ~16.529 MPa); above that the saturated endpoints are out of the
%   TASK-004 scope.
%
%   Output units are SI (K, Pa, kg/m^3, J/kg, J/(kg*K)).  The calls below
%   omit the optional unitSystem argument, so they always use SI;
%   PropsConfig("setUnitSystem","US") does not change them.  For US customary
%   (USCS) units, pass "US" as the 7th argument of each FluidProps call and
%   give the inputs in degR and psia.

    fprintf("\n=== ThermoPropsMAT Water/IF97 manual sampler ===\n");
    cfg = thermoprops.getConfig();
    fprintf("Active unit system: %s\n", cfg.unitSystem);
    fprintf("(values below are stated assuming SI mode)\n");

    % -------------------------------------------------------------------------
    % 1. Single-phase (T,P) lookups, one per major region.
    %    Columns: label, T [K], P [Pa].
    % -------------------------------------------------------------------------
    singlePhase = {
        "Compressed liquid (Region 1)",        300,    3.0e6
        "Compressed liquid, high P (Region 1)",300,    80e6
        "Hot compressed liquid (Region 1)",    500,    3.0e6
        "Superheated vapor (Region 2)",        500,    1.0e6
        "Low-pressure steam (Region 2)",       700,    0.0035e6
        "High-T steam (Region 2)",             1000,   30e6
        "Supercritical dense (Region 3)",      650,    25.0e6
        "Supercritical, hot (Region 3)",       750,    78e6
        "Near critical point (Region 3)",      647.2,  22.1e6
        "Near triple point liquid (Region 1)", 273.20, 1.0e3
    };

    fprintf("\n--- Single-phase lookups: FluidProps(out,'T',T,'P',P,'Water') ---\n");
    printSingleHeader();
    for k = 1:size(singlePhase,1)
        label = singlePhase{k,1};
        T = singlePhase{k,2};
        P = singlePhase{k,3};
        try
            D = FluidProps("D", "T", T, "P", P, "Water");
            H = FluidProps("H", "T", T, "P", P, "Water");
            S = FluidProps("S", "T", T, "P", P, "Water");
            U = FluidProps("U", "T", T, "P", P, "Water");
            C = FluidProps("C", "T", T, "P", P, "Water");
            printSingleRow(label, T, P, D, H, S, U, C);
        catch err
            fprintf("  %-38s  -> %s: %s\n", label, err.identifier, err.message);
        end
    end

    % -------------------------------------------------------------------------
    % 2. Saturation line: FluidProps("T","P",P,"Q",0,...) recovers Tsat(P);
    %    saturated-liquid (Q=0) and saturated-vapor (Q=1) endpoints.
    % -------------------------------------------------------------------------
    satP = [0.0035e6, 101325, 1.0e6, 10e6, 16.0e6];

    fprintf("\n--- Saturation line: Q=0 (liquid) and Q=1 (vapor) endpoints ---\n");
    fprintf("  %-14s %12s %12s %12s %12s %14s\n", ...
            "P [Pa]", "Tsat [K]", "rho_f", "rho_g", "h_f [J/kg]", "h_g [J/kg]");
    for P = satP
        try
            Tsat = FluidProps("T", "P", P, "Q", 0, "Water");
            rhoF = FluidProps("D", "P", P, "Q", 0, "Water");
            rhoG = FluidProps("D", "P", P, "Q", 1, "Water");
            hF   = FluidProps("H", "P", P, "Q", 0, "Water");
            hG   = FluidProps("H", "P", P, "Q", 1, "Water");
            fprintf("  %-14.6g %12.4f %12.4f %12.5f %12.5g %14.5g\n", ...
                    P, Tsat, rhoF, rhoG, hF, hG);
        catch err
            fprintf("  %-14.6g -> %s: %s\n", P, err.identifier, err.message);
        end
    end

    % -------------------------------------------------------------------------
    % 3. Two-phase mixtures: FluidProps(out,'P',P,'Q',x,'Water'), 0<x<1.
    %    Mixed properties (v,h,u,s) interpolate on quality; cp is undefined
    %    on the dome and is not requested here.
    % -------------------------------------------------------------------------
    twoPhase = {
        "Wet steam, 1 atm, x=0.5",   101325, 0.5
        "Wet steam, 1 atm, x=0.1",   101325, 0.1
        "Wet steam, 1 MPa, x=0.2",   1.0e6,  0.2
        "Wet steam, 10 MPa, x=0.9",  10e6,   0.9
    };

    fprintf("\n--- Two-phase mixtures: FluidProps(out,'P',P,'Q',x,'Water') ---\n");
    fprintf("  %-30s %10s %12s %14s %14s\n", ...
            "state", "x", "rho", "h [J/kg]", "s [J/kgK]");
    for k = 1:size(twoPhase,1)
        label = twoPhase{k,1};
        P = twoPhase{k,2};
        x = twoPhase{k,3};
        try
            D = FluidProps("D", "P", P, "Q", x, "Water");
            H = FluidProps("H", "P", P, "Q", x, "Water");
            S = FluidProps("S", "P", P, "Q", x, "Water");
            fprintf("  %-30s %10.3f %12.5f %14.5g %14.5g\n", label, x, D, H, S);
        catch err
            fprintf("  %-30s -> %s: %s\n", label, err.identifier, err.message);
        end
    end

    % -------------------------------------------------------------------------
    % 4. Expected-error demonstrations (so you can see the failure contract).
    % -------------------------------------------------------------------------
    fprintf("\n--- Deliberate out-of-contract calls (errors are expected) ---\n");
    showError("Unsupported input pair (H,P)", ...
              @() FluidProps("S", "H", 2.0e6, "P", 1e6, "Water"));
    showError("Temperature above IF97 range (2000 K)", ...
              @() FluidProps("H", "T", 2000, "P", 1e6, "Water"));
    showError("Unknown fluid", ...
              @() FluidProps("H", "T", 400, "P", 1e6, "Unobtanium"));

    fprintf("\n=== end of sampler ===\n\n");
end

% =========================================================================
% Local print helpers
% =========================================================================
function printSingleHeader()
    fprintf("  %-38s %8s %10s %10s %12s %12s %12s %10s\n", ...
            "state", "T [K]", "P [Pa]", "rho", "h [J/kg]", ...
            "s [J/kgK]", "u [J/kg]", "cp [J/kgK]");
end

function printSingleRow(label, T, P, D, H, S, U, C)
    fprintf("  %-38s %8.2f %10.4g %10.4f %12.5g %12.5g %12.5g %10.5g\n", ...
            label, T, P, D, H, S, U, C);
end

function showError(label, fn)
    try
        fn();
        fprintf("  %-40s -> NO ERROR (unexpected)\n", label);
    catch err
        fprintf("  %-40s -> %s\n", label, err.identifier);
    end
end
