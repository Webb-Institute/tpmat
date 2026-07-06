function lindeHampsonLiquefaction()
% lindeHampsonLiquefaction  Cryogenic Linde-Hampson nitrogen liquefier.
%
%   Computes the ideal liquid yield of a simple Linde-Hampson liquefaction
%   plant for nitrogen, and illustrates the Joule-Thomson expansion of cold
%   high-pressure gas into the two-phase dome — all from the public
%   ThermoPropsMAT API (real Nitrogen Helmholtz EOS).
%
%   Process (steady state, control volume around HX + throttle + separator):
%     make-up gas enters at (P_low, T_amb), is compressed (isothermally, ideal)
%     to P_high, cooled in a counterflow recuperator by the returning cold
%     vapor, throttled (h = const) into the receiver where liquid fraction y is
%     withdrawn as saturated liquid and the vapor returns through the HX.
%
%   First-law balance over that control volume (no heat leak, ideal HX):
%       h2 = y*hf + (1 - y)*h1
%       =>  y = (h1 - h2) / (h1 - hf)
%   with h1 at (P_low, T_amb), h2 at (P_high, T_amb), hf = sat. liquid at P_low.
%
%   Usage:
%     addpath("tpmat");
%     lindeHampsonLiquefaction

    fluid  = "Nitrogen";
    P_low  = 101325;     % receiver / return pressure  [Pa]  (1 atm)
    T_amb  = 300;        % ambient (make-up & HX warm end) [K]
    P_high = 20e6;       % compressor discharge pressure [Pa] (20 MPa)

    fprintf("\n=== Linde-Hampson nitrogen liquefaction (real N2 EOS) ===\n");
    Tsat = FluidProps("T", "P", P_low, "Q", 0, fluid);
    fprintf("P_low = %.4g kPa (Tsat = %.2f K),  T_amb = %.0f K,  P_high = %.3g MPa\n", ...
            P_low/1e3, Tsat, T_amb, P_high/1e6);

    % -- Key enthalpies for the yield balance --------------------------------
    h1 = FluidProps("H", "P", P_low,  "T", T_amb, fluid);   % warm low-P gas (return)
    h2 = FluidProps("H", "P", P_high, "T", T_amb, fluid);   % warm high-P gas (supply)
    hf = FluidProps("H", "P", P_low,  "Q", 0,     fluid);   % saturated liquid product
    hg = FluidProps("H", "P", P_low,  "Q", 1,     fluid);   % saturated vapor

    y = (h1 - h2) / (h1 - hf);

    fprintf("\n  h1 (warm, %.3g MPa) = %10.5g J/kg\n", P_low/1e6, h1);
    fprintf("  h2 (warm, %.3g MPa) = %10.5g J/kg\n", P_high/1e6, h2);
    fprintf("  hf (sat. liquid)     = %10.5g J/kg\n", hf);
    fprintf("  Isothermal J-T enthalpy drop h1 - h2 = %.5g J/kg\n", h1 - h2);
    fprintf("  Ideal liquid yield y = %.4f  (%.1f %% of the throughput liquefies)\n", ...
            y, 100*y);

    % -- Illustrate the J-T throttle of pre-cooled gas into the dome ---------
    % Cold high-pressure gas (cooled in the recuperator) throttled to P_low.
    fprintf("\n  Joule-Thomson throttle of pre-cooled %.3g MPa gas to %.3g kPa:\n", ...
            P_high/1e6, P_low/1e3);
    fprintf("    %-12s %14s %12s\n", "T_in [K]", "h [J/kg]", "exit quality");
    Tpre = [200, 160, 140, 130, 125, 120];
    for Tin = Tpre
        try
            h_in = FluidProps("H", "P", P_high, "T", Tin, fluid);
            x    = FluidProps("Q", "P", P_low,  "H", h_in, fluid);
            if isnan(x)
                note = "superheated (no liquid)";
                fprintf("    %-12.1f %14.5g   %s\n", Tin, h_in, note);
            else
                fprintf("    %-12.1f %14.5g %12.4f\n", Tin, h_in, x);
            end
        catch err
            fprintf("    %-12.1f  -> %s\n", Tin, err.identifier);
        end
    end

    % -- Yield vs supply pressure --------------------------------------------
    Phs = (5:2.5:30) * 1e6;
    yy  = nan(size(Phs));
    for i = 1:numel(Phs)
        h2i = FluidProps("H", "P", Phs(i), "T", T_amb, fluid);
        yy(i) = (h1 - h2i) / (h1 - hf);
    end

    figure("Name", "Linde-Hampson yield", "Color", "w");
    plot(Phs/1e6, 100*yy, "r-o", "LineWidth", 1.5);
    grid on;
    xlabel("supply pressure  P_{high}  [MPa]");
    ylabel("ideal liquid yield  y  [%]");
    title(sprintf("Linde-Hampson N_2 yield (T_{amb} = %.0f K)", T_amb));
    yline(0, "k:");

    fprintf("\n  Higher supply pressure -> larger isothermal enthalpy drop -> more yield.\n");
    fprintf("=== end ===\n\n");
end
