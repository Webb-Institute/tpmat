function vaporCompressionRefrigeration()
% vaporCompressionRefrigeration  R134a vapor-compression refrigeration cycle.
%
%   Models a household-style refrigerator on R134a using the public
%   ThermoPropsMAT API: evaporator (two-phase) -> compressor (superheated
%   discharge) -> condenser -> throttle.  Demonstrates saturation pressures
%   from temperatures, superheat and subcooling, an isentropic compressor
%   efficiency, throttle (isenthalpic) quality, and the cooling COP.
%
%   Usage:
%     addpath("tpmat");
%     vaporCompressionRefrigeration
%
%   States (per unit mass):
%     1  evaporator exit (superheated vapor)   (P_evap, T_evap + superheat)
%     2  compressor discharge                  (P_cond, real, via eta_comp)
%     3  condenser exit (subcooled liquid)     (P_cond, T_cond - subcool)
%     4  throttle exit (two-phase)             (P_evap, h4 = h3)

    fluid    = "R134a";
    T_evap   = 263.15;   % evaporating temperature  [K]  (-10 C)
    T_cond   = 313.15;   % condensing temperature   [K]  (40 C)
    dT_sh    = 5;        % evaporator superheat     [K]
    dT_sc    = 5;        % condenser subcooling     [K]
    eta_comp = 0.80;     % compressor isentropic efficiency

    fprintf("\n=== R134a vapor-compression refrigeration cycle ===\n");
    fprintf("T_evap = %.1f C, T_cond = %.1f C, superheat = %.0f K, subcool = %.0f K\n", ...
            T_evap-273.15, T_cond-273.15, dT_sh, dT_sc);
    fprintf("Compressor isentropic efficiency = %.0f %%\n", 100*eta_comp);

    % Saturation pressures from the dome.
    P_evap = FluidProps("P", "T", T_evap, "Q", 1, fluid);
    P_cond = FluidProps("P", "T", T_cond, "Q", 1, fluid);
    fprintf("P_evap = %.4g kPa,  P_cond = %.4g kPa\n", P_evap/1e3, P_cond/1e3);

    % -- State 1: evaporator exit (superheated) ------------------------------
    T1 = T_evap + dT_sh;
    h1 = FluidProps("H", "T", T1, "P", P_evap, fluid);
    s1 = FluidProps("S", "T", T1, "P", P_evap, fluid);

    % -- State 2: compressor discharge ---------------------------------------
    h2s = FluidProps("H", "P", P_cond, "S", s1, fluid);
    h2  = h1 + (h2s - h1) / eta_comp;
    T2  = FluidProps("T", "P", P_cond, "H", h2, fluid);
    s2  = FluidProps("S", "P", P_cond, "H", h2, fluid);

    % -- State 3: condenser exit (subcooled) ---------------------------------
    T3 = T_cond - dT_sc;
    h3 = FluidProps("H", "T", T3, "P", P_cond, fluid);
    s3 = FluidProps("S", "T", T3, "P", P_cond, fluid);

    % -- State 4: throttle exit (isenthalpic) --------------------------------
    h4 = h3;
    x4 = FluidProps("Q", "P", P_evap, "H", h4, fluid);
    s4 = FluidProps("S", "P", P_evap, "H", h4, fluid);
    T4 = T_evap;

    % -- Performance ---------------------------------------------------------
    q_L = h1 - h4;          % refrigeration effect [J/kg]
    w_c = h2 - h1;          % compressor work      [J/kg]
    q_H = h2 - h3;          % heat rejected        [J/kg]
    COP = q_L / w_c;

    states = {
        "1 evap. exit",   T1, P_evap, h1, s1
        "2 compr. disch", T2, P_cond, h2, s2
        "3 cond. exit",   T3, P_cond, h3, s3
        "4 throttle exit",T4, P_evap, h4, s4
    };
    fprintf("\n  %-16s %9s %12s %14s %14s\n", "state", "T [K]", "P [Pa]", "h [J/kg]", "s [J/kgK]");
    for k = 1:size(states,1)
        fprintf("  %-16s %9.2f %12.5g %14.6g %14.6g\n", states{k,:});
    end

    fprintf("\n  Refrigeration effect q_L = %8.4g J/kg\n", q_L);
    fprintf("  Compressor work     w_c  = %8.4g J/kg\n", w_c);
    fprintf("  Heat rejected       q_H  = %8.4g J/kg\n", q_H);
    fprintf("  Throttle-exit quality x4 = %.4f\n", x4);
    fprintf("  Cooling COP              = %.3f\n", COP);

    % -- T-s diagram with the R134a dome -------------------------------------
    figure("Name", "R134a refrigeration — T-s", "Color", "w");
    hold on; grid on;
    [sf, sg, Tdome] = saturationDome(fluid);
    plot(sf, Tdome, "b-", "LineWidth", 1.2);
    plot(sg, Tdome, "b-", "LineWidth", 1.2);
    plot([s1 s2 s3 s4 s1], [T1 T2 T3 T4 T1], "r-o", ...
         "LineWidth", 1.5, "MarkerFaceColor", "r");
    text(s1, T1, "  1"); text(s2, T2, "  2");
    text(s3, T3, "  3"); text(s4, T4, "  4");
    xlabel("specific entropy  s  [J/(kg K)]");
    ylabel("temperature  T  [K]");
    title(sprintf("R134a refrigeration cycle: COP = %.2f", COP));
    legend("sat. dome", "", "cycle", "Location", "northwest");
    hold off;

    fprintf("\n=== end ===\n\n");
end

% =========================================================================
% Saturation dome (T vs s_f and s_g) from the public (T,Q) interface.
% =========================================================================
function [s_f, s_g, Tgrid] = saturationDome(fluid)
    Tgrid = linspace(180, 372, 60);   % below the R134a operational cap (373.8 K)
    s_f = nan(size(Tgrid));
    s_g = nan(size(Tgrid));
    for i = 1:numel(Tgrid)
        try
            s_f(i) = FluidProps("S", "T", Tgrid(i), "Q", 0, fluid);
            s_g(i) = FluidProps("S", "T", Tgrid(i), "Q", 1, fluid);
        catch
        end
    end
end
