function vaporCompressionHeatPump()
% vaporCompressionHeatPump  R134a vapor-compression heat-pump cycle.
%
%   The same vapor-compression hardware as a refrigerator, but the useful
%   output is the heat REJECTED at the condenser (space heating).  Built on the
%   real R134a EOS through the public ThermoPropsMAT API.  Reports the heating
%   COP and illustrates the identity COP_heating = COP_cooling + 1.
%
%   Usage:
%     addpath("tpmat");
%     vaporCompressionHeatPump
%
%   States (per unit mass):
%     1  evaporator exit (slightly superheated vapor)  (P_evap)
%     2  compressor discharge                          (P_cond, via eta_comp)
%     3  condenser exit (saturated/subcooled liquid)   (P_cond)
%     4  throttle exit (two-phase)                     (P_evap, h4 = h3)

    fluid    = "R134a";
    T_evap   = 273.15;   % outdoor/source temperature  [K]  (0 C)
    T_cond   = 323.15;   % indoor delivery temperature [K]  (50 C)
    dT_sh    = 5;        % evaporator superheat        [K]
    dT_sc    = 3;        % condenser subcooling        [K]
    eta_comp = 0.80;     % compressor isentropic efficiency

    fprintf("\n=== R134a vapor-compression heat pump ===\n");
    fprintf("source T_evap = %.1f C, delivery T_cond = %.1f C\n", ...
            T_evap-273.15, T_cond-273.15);
    fprintf("superheat = %.0f K, subcool = %.0f K, eta_comp = %.0f %%\n", ...
            dT_sh, dT_sc, 100*eta_comp);

    P_evap = FluidProps("P", "T", T_evap, "Q", 1, fluid);
    P_cond = FluidProps("P", "T", T_cond, "Q", 1, fluid);
    fprintf("P_evap = %.4g kPa,  P_cond = %.4g kPa\n", P_evap/1e3, P_cond/1e3);

    % State 1: evaporator exit (superheated).
    T1 = T_evap + dT_sh;
    h1 = FluidProps("H", "T", T1, "P", P_evap, fluid);
    s1 = FluidProps("S", "T", T1, "P", P_evap, fluid);

    % State 2: compressor discharge.
    h2s = FluidProps("H", "P", P_cond, "S", s1, fluid);
    h2  = h1 + (h2s - h1) / eta_comp;
    T2  = FluidProps("T", "P", P_cond, "H", h2, fluid);

    % State 3: condenser exit (subcooled liquid).
    T3 = T_cond - dT_sc;
    h3 = FluidProps("H", "T", T3, "P", P_cond, fluid);

    % State 4: throttle exit.
    h4 = h3;
    x4 = FluidProps("Q", "P", P_evap, "H", h4, fluid);

    % Performance.
    q_L = h1 - h4;           % heat absorbed outdoors
    w_c = h2 - h1;           % compressor work
    q_H = h2 - h3;           % heat delivered indoors (useful output)
    COP_heat = q_H / w_c;
    COP_cool = q_L / w_c;

    fprintf("\n  Compressor discharge T2 = %.2f K (%.1f C)\n", T2, T2-273.15);
    fprintf("  Throttle-exit quality x4 = %.4f\n", x4);
    fprintf("  Heat delivered  q_H = %8.4g J/kg\n", q_H);
    fprintf("  Heat absorbed   q_L = %8.4g J/kg\n", q_L);
    fprintf("  Compressor work w_c = %8.4g J/kg\n", w_c);
    fprintf("  Heating COP = %.3f\n", COP_heat);
    fprintf("  Cooling COP = %.3f   (check: COP_heat - COP_cool = %.3f)\n", ...
            COP_cool, COP_heat - COP_cool);

    % Bar chart of the energy split per unit compressor work.
    figure("Name", "Heat pump — energy split", "Color", "w");
    bar([q_L, w_c, q_H] / 1e3);
    set(gca, "XTickLabel", ["q_L absorbed", "w_c input", "q_H delivered"]);
    ylabel("specific energy  [kJ/kg]");
    title(sprintf("R134a heat pump: heating COP = %.2f", COP_heat));
    grid on;

    fprintf("\n=== end ===\n\n");
end
