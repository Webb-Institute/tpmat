function rankineSuperheated()
% rankineSuperheated  Superheated Rankine power cycle using real Water/IF97 properties.
%
%   A steam power plant: feed pump -> boiler/superheater -> turbine ->
%   condenser, computed entirely from the public ThermoPropsMAT API
%   (FluidProps with the Water/IF97 model).  Demonstrates two-phase
%   saturation endpoints, superheated-vapor states, isentropic device
%   modelling, and an isentropic turbine efficiency.
%
%   Usage:
%     addpath("tpmat");
%     rankineSuperheated
%
%   States (steady-flow, per unit mass):
%     1  saturated liquid leaving the condenser   (P_cond, Q=0)
%     2  compressed liquid leaving the pump        (P_boiler, s2=s1)
%     3  superheated steam leaving the boiler      (P_boiler, T_max)
%     4  wet/dry steam leaving the turbine         (P_cond,  s4=s3 ideal)
%
%   All values are SI: T [K], P [Pa], h [J/kg], s [J/(kg*K)].

    fluid    = "Water";
    P_cond   = 10e3;      % condenser pressure  [Pa]  (~10 kPa, 45.8 C)
    P_boiler = 8e6;       % boiler pressure     [Pa]  (8 MPa)
    T_max    = 773.15;    % turbine inlet temp  [K]   (500 C superheat)
    eta_turb = 0.85;      % turbine isentropic efficiency [-]

    fprintf("\n=== Superheated Rankine cycle (Water/IF97) ===\n");
    fprintf("P_condenser = %.4g kPa,  P_boiler = %.4g MPa,  T_max = %.2f K (%.1f C)\n", ...
            P_cond/1e3, P_boiler/1e6, T_max, T_max-273.15);
    fprintf("Turbine isentropic efficiency = %.0f %%\n", 100*eta_turb);

    % -- State 1: saturated liquid at the condenser pressure ------------------
    h1 = FluidProps("H", "P", P_cond, "Q", 0, fluid);
    s1 = FluidProps("S", "P", P_cond, "Q", 0, fluid);
    T1 = FluidProps("T", "P", P_cond, "Q", 0, fluid);

    % -- State 2: isentropic pump to boiler pressure -------------------------
    % Solve the compressed-liquid state at (P_boiler, s = s1) by inversion.
    h2 = FluidProps("H", "P", P_boiler, "S", s1, fluid);
    T2 = FluidProps("T", "P", P_boiler, "S", s1, fluid);
    s2 = s1;
    w_pump = h2 - h1;                 % pump work input [J/kg]

    % -- State 3: superheated steam leaving the boiler -----------------------
    h3 = FluidProps("H", "T", T_max, "P", P_boiler, fluid);
    s3 = FluidProps("S", "T", T_max, "P", P_boiler, fluid);
    T3 = T_max;

    % -- State 4: turbine expansion to the condenser pressure ----------------
    % Ideal (isentropic) exit, then apply the isentropic efficiency on enthalpy.
    h4s = FluidProps("H", "P", P_cond, "S", s3, fluid);   % two-phase handoff is automatic
    h4  = h3 - eta_turb * (h3 - h4s);
    % Real exit state from (P_cond, h4): temperature and quality.
    T4  = FluidProps("T", "P", P_cond, "H", h4, fluid);
    x4  = FluidProps("Q", "P", P_cond, "H", h4, fluid);   % NaN if it lands superheated
    s4  = FluidProps("S", "P", P_cond, "H", h4, fluid);
    w_turb = h3 - h4;                 % turbine work output [J/kg]

    % -- Cycle performance ---------------------------------------------------
    q_in    = h3 - h2;
    q_out   = h4 - h1;
    w_net   = w_turb - w_pump;
    eta_th  = w_net / q_in;
    bwr     = w_pump / w_turb;        % back-work ratio

    states = {
        "1 sat.liq @ cond",  T1, P_cond,   h1, s1
        "2 pump exit",       T2, P_boiler, h2, s2
        "3 boiler exit",     T3, P_boiler, h3, s3
        "4 turbine exit",    T4, P_cond,   h4, s4
    };
    fprintf("\n  %-20s %9s %12s %14s %14s\n", "state", "T [K]", "P [Pa]", "h [J/kg]", "s [J/kgK]");
    for k = 1:size(states,1)
        fprintf("  %-20s %9.2f %12.5g %14.6g %14.6g\n", states{k,:});
    end

    fprintf("\n  Pump work     w_pump = %10.4g J/kg\n", w_pump);
    fprintf("  Turbine work  w_turb = %10.4g J/kg\n", w_turb);
    fprintf("  Heat in       q_in   = %10.4g J/kg\n", q_in);
    fprintf("  Net work      w_net  = %10.4g J/kg\n", w_net);
    if isnan(x4)
        fprintf("  Turbine exit is superheated (dry) steam.\n");
    else
        fprintf("  Turbine exit quality x4 = %.4f (wet steam)\n", x4);
    end
    fprintf("  Back-work ratio        = %.4f %%\n", 100*bwr);
    fprintf("  Thermal efficiency     = %.2f %%\n", 100*eta_th);

    % -- T-s diagram: saturation dome + cycle path ---------------------------
    figure("Name", "Superheated Rankine — T-s", "Color", "w");
    hold on; grid on;
    [sdf, sdg, Tdome] = saturationDome(fluid);
    plot(sdf, Tdome, "b-", "LineWidth", 1.2);
    plot(sdg, Tdome, "b-", "LineWidth", 1.2);
    sCycle = [s1, s2, s3, s4, s1];
    TCycle = [T1, T2, T3, T4, T1];
    plot(sCycle, TCycle, "r-o", "LineWidth", 1.5, "MarkerFaceColor", "r");
    text(s3, T3, "  3", "Color", "r");
    text(s4, T4, "  4", "Color", "r");
    text(s1, T1, "  1", "Color", "r");
    xlabel("specific entropy  s  [J/(kg K)]");
    ylabel("temperature  T  [K]");
    title(sprintf("Superheated Rankine (Water): \\eta_{th} = %.1f%%", 100*eta_th));
    legend("sat. dome", "", "cycle 1-2-3-4-1", "Location", "northwest");
    hold off;

    fprintf("\n=== end ===\n\n");
end

% =========================================================================
% Build a saturation dome (T vs s_f and s_g) from the public (T,Q) interface.
% =========================================================================
function [s_f, s_g, Tgrid] = saturationDome(fluid)
    Tgrid = linspace(280, 645, 60);   % below the IF97 critical (647.096 K)
    s_f = nan(size(Tgrid));
    s_g = nan(size(Tgrid));
    for i = 1:numel(Tgrid)
        try
            s_f(i) = FluidProps("S", "T", Tgrid(i), "Q", 0, fluid);
            s_g(i) = FluidProps("S", "T", Tgrid(i), "Q", 1, fluid);
        catch
            % near-critical points may not resolve; leave as NaN
        end
    end
end
