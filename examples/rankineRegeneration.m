function rankineRegeneration()
% rankineRegeneration  Rankine cycle with vs. without an open feedwater heater.
%
%   Compares a plain superheated Rankine cycle against the same cycle with one
%   open (direct-contact) feedwater heater fed by turbine bleed steam.  Shows
%   how regeneration raises the average heat-addition temperature and the
%   thermal efficiency.  Uses only the public ThermoPropsMAT API (Water/IF97).
%
%   Usage:
%     addpath("tpmat");
%     rankineRegeneration
%
%   Open-FWH plant states (per unit mass of boiler flow):
%     1  sat. liquid leaving condenser            (P_cond,  Q=0)
%     2  pump-1 exit (to extraction pressure)     (P_ext,   s2=s1)
%     3  sat. liquid leaving the FWH              (P_ext,   Q=0)
%     4  pump-2 exit (to boiler pressure)         (P_boiler,s4=s3)
%     5  boiler/superheater exit                  (P_boiler,T_max)
%     6  turbine bleed to the FWH                 (P_ext,   s6=s5)
%     7  turbine exhaust to the condenser         (P_cond,  s7=s5)
%   Extraction fraction y from the FWH energy balance.

    fluid    = "Water";
    P_cond   = 10e3;      % condenser pressure   [Pa]
    P_ext    = 0.5e6;     % FWH / bleed pressure [Pa]
    P_boiler = 8e6;       % boiler pressure      [Pa]
    T_max    = 773.15;    % turbine inlet temp   [K] (500 C)

    fprintf("\n=== Rankine with vs. without regeneration (Water/IF97) ===\n");
    fprintf("P_cond = %.4g kPa,  P_ext = %.4g MPa,  P_boiler = %.4g MPa,  T_max = %.1f C\n", ...
            P_cond/1e3, P_ext/1e6, P_boiler/1e6, T_max-273.15);
    fprintf("(turbine and pumps modelled as isentropic for a clean comparison)\n");

    % ---- Common boiler-exit state ------------------------------------------
    h5 = FluidProps("H", "T", T_max, "P", P_boiler, fluid);
    s5 = FluidProps("S", "T", T_max, "P", P_boiler, fluid);

    % ===== Plain Rankine (no FWH) ===========================================
    h1 = FluidProps("H", "P", P_cond, "Q", 0, fluid);
    s1 = FluidProps("S", "P", P_cond, "Q", 0, fluid);
    h2p = FluidProps("H", "P", P_boiler, "S", s1, fluid);    % pump straight to boiler
    h_exh = FluidProps("H", "P", P_cond, "S", s5, fluid);    % full expansion
    w_turb_plain = h5 - h_exh;
    w_pump_plain = h2p - h1;
    q_in_plain   = h5 - h2p;
    eta_plain    = (w_turb_plain - w_pump_plain) / q_in_plain;

    % ===== Regenerative Rankine (one open FWH) ==============================
    % State 2: pump-1 from condenser to extraction pressure.
    h2 = FluidProps("H", "P", P_ext, "S", s1, fluid);
    % State 3: saturated liquid leaving the FWH at P_ext.
    h3 = FluidProps("H", "P", P_ext, "Q", 0, fluid);
    s3 = FluidProps("S", "P", P_ext, "Q", 0, fluid);
    % State 4: pump-2 from FWH to boiler pressure.
    h4 = FluidProps("H", "P", P_boiler, "S", s3, fluid);
    % Turbine bleed (6) at P_ext and exhaust (7) at P_cond, both isentropic.
    h6 = FluidProps("H", "P", P_ext,  "S", s5, fluid);
    h7 = FluidProps("H", "P", P_cond, "S", s5, fluid);
    % FWH energy balance:  y*h6 + (1-y)*h2 = h3  ->  y = (h3-h2)/(h6-h2).
    y  = (h3 - h2) / (h6 - h2);

    w_turb_reg = (h5 - h6) + (1 - y) * (h6 - h7);
    w_pump_reg = (1 - y) * (h2 - h1) + (h4 - h3);
    q_in_reg   = h5 - h4;
    eta_reg    = (w_turb_reg - w_pump_reg) / q_in_reg;

    % ---- Report ------------------------------------------------------------
    fprintf("\n  Plain Rankine (no FWH):\n");
    fprintf("    w_turb = %8.4g  w_pump = %8.4g  q_in = %8.4g J/kg\n", ...
            w_turb_plain, w_pump_plain, q_in_plain);
    fprintf("    thermal efficiency = %.2f %%\n", 100*eta_plain);

    fprintf("\n  Regenerative Rankine (open FWH @ %.3g MPa):\n", P_ext/1e6);
    fprintf("    extraction fraction y = %.4f\n", y);
    fprintf("    w_turb = %8.4g  w_pump = %8.4g  q_in = %8.4g J/kg\n", ...
            w_turb_reg, w_pump_reg, q_in_reg);
    fprintf("    thermal efficiency = %.2f %%\n", 100*eta_reg);

    fprintf("\n  Efficiency gain from regeneration: %+.2f percentage points\n", ...
            100*(eta_reg - eta_plain));

    % ---- Bar chart comparison ----------------------------------------------
    figure("Name", "Rankine regeneration — efficiency", "Color", "w");
    bar([100*eta_plain, 100*eta_reg]);
    set(gca, "XTickLabel", ["plain", "1 open FWH"]);
    ylabel("thermal efficiency  [%]");
    title("Effect of one open feedwater heater (Water Rankine)");
    grid on;
    text(1, 100*eta_plain, sprintf("%.1f%%", 100*eta_plain), ...
         "HorizontalAlignment", "center", "VerticalAlignment", "bottom");
    text(2, 100*eta_reg, sprintf("%.1f%%", 100*eta_reg), ...
         "HorizontalAlignment", "center", "VerticalAlignment", "bottom");

    fprintf("\n=== end ===\n\n");
end
