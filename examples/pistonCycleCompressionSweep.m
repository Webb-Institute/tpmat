function pistonCycleCompressionSweep()
% pistonCycleCompressionSweep  Thermal efficiency vs compression ratio.
%
%   Sweeps the compression ratio for the Otto, Diesel and Dual air-standard
%   cycles and plots thermal efficiency against it, using the real Air EOS
%   through the public ThermoPropsMAT API.  Isentropic and constant-volume
%   strokes are resolved with a 1-D root find (fzero) over the robust (T,D)
%   property evaluator (see airStandardPistonCycles for the same technique).
%   All three cycles share the same inlet state and heat input at every ratio,
%   so the curves are directly comparable.  The heat input is kept modest so
%   peak temperatures stay inside the Air EOS validity range (T <= 2000 K).
%
%   Usage:
%     addpath("tpmat");
%     pistonCycleCompressionSweep

    fluid = "Air";
    T1   = 300;        % intake temperature [K]
    P1   = 101325;     % intake pressure    [Pa]
    q_in = 600e3;      % heat added         [J/kg]
    fDual = 0.5;       % const-V fraction for the Dual cycle
    rList = 6:2:18;    % compression ratios to sweep

    fprintf("\n=== Efficiency vs compression ratio (real Air EOS) ===\n");
    fprintf("T1 = %.0f K, P1 = %.4g kPa, q_in = %.0f kJ/kg\n", T1, P1/1e3, q_in/1e3);

    etaOtto   = nan(size(rList));
    etaDiesel = nan(size(rList));
    etaDual   = nan(size(rList));

    for i = 1:numel(rList)
        r = rList(i);
        try, etaOtto(i)   = ottoEff(T1, P1, r, q_in, fluid);          catch, end
        try, etaDiesel(i) = dieselEff(T1, P1, r, q_in, fluid);        catch, end
        try, etaDual(i)   = dualEff(T1, P1, r, q_in, fDual, fluid);   catch, end
    end

    fprintf("\n  %-6s %10s %10s %10s\n", "r", "Otto[%]", "Diesel[%]", "Dual[%]");
    for i = 1:numel(rList)
        fprintf("  %-6.0f %10.2f %10.2f %10.2f\n", rList(i), ...
                100*etaOtto(i), 100*etaDiesel(i), 100*etaDual(i));
    end

    figure("Name", "Efficiency vs compression ratio", "Color", "w");
    hold on; grid on;
    plot(rList, 100*etaOtto,   "r-o", "LineWidth", 1.5);
    plot(rList, 100*etaDiesel, "b-s", "LineWidth", 1.5);
    plot(rList, 100*etaDual,   "k-^", "LineWidth", 1.5);
    xlabel("compression ratio  r = v_1/v_2");
    ylabel("thermal efficiency  [%]");
    title("Air-standard cycle efficiency vs compression ratio");
    legend("Otto", "Diesel", "Dual", "Location", "southeast");
    hold off;

    fprintf("\n  Efficiency rises with compression ratio for all three; at equal r\n");
    fprintf("  and q_in the Otto cycle leads, the Diesel trails, Dual is between.\n");
    fprintf("\n=== end ===\n\n");
end

% =========================================================================
% Air-standard cycle efficiencies (real Air EOS, isentropic strokes via fzero).
% =========================================================================
function T = solveTatD(fluid, Dfixed, propKey, target, Tlo, Thi)
    f = @(T) FluidProps(propKey, "T", T, "D", Dfixed, fluid) - target;
    T = fzero(f, [Tlo, Thi]);
end

function eta = ottoEff(T1, P1, r, q_in, fluid)
    D1 = FluidProps("D", "T", T1, "P", P1, fluid);
    s1 = FluidProps("S", "T", T1, "P", P1, fluid);
    u1 = FluidProps("U", "T", T1, "P", P1, fluid);
    D2 = D1 * r;
    T2 = solveTatD(fluid, D2, "S", s1, T1, 2000);
    u2 = FluidProps("U", "T", T2, "D", D2, fluid);
    u3 = u2 + q_in;
    T3 = solveTatD(fluid, D2, "U", u3, T2, 2000);
    s3 = FluidProps("S", "T", T3, "D", D2, fluid);
    T4 = solveTatD(fluid, D1, "S", s3, T1, T3);
    u4 = FluidProps("U", "T", T4, "D", D1, fluid);
    eta = 1 - (u4 - u1) / q_in;
end

function eta = dieselEff(T1, P1, r, q_in, fluid)
    D1 = FluidProps("D", "T", T1, "P", P1, fluid);
    s1 = FluidProps("S", "T", T1, "P", P1, fluid);
    u1 = FluidProps("U", "T", T1, "P", P1, fluid);
    D2 = D1 * r;
    T2 = solveTatD(fluid, D2, "S", s1, T1, 2000);
    P2 = FluidProps("P", "T", T2, "D", D2, fluid);
    h2 = FluidProps("H", "T", T2, "D", D2, fluid);
    h3 = h2 + q_in;
    T3 = FluidProps("T", "P", P2, "H", h3, fluid);
    s3 = FluidProps("S", "P", P2, "H", h3, fluid);
    T4 = solveTatD(fluid, D1, "S", s3, T1, T3);
    u4 = FluidProps("U", "T", T4, "D", D1, fluid);
    eta = 1 - (u4 - u1) / q_in;
end

function eta = dualEff(T1, P1, r, q_in, fDual, fluid)
    D1 = FluidProps("D", "T", T1, "P", P1, fluid);
    s1 = FluidProps("S", "T", T1, "P", P1, fluid);
    u1 = FluidProps("U", "T", T1, "P", P1, fluid);
    D2 = D1 * r;
    T2 = solveTatD(fluid, D2, "S", s1, T1, 2000);
    u2 = FluidProps("U", "T", T2, "D", D2, fluid);
    u3 = u2 + fDual * q_in;
    T3 = solveTatD(fluid, D2, "U", u3, T2, 2000);
    P3 = FluidProps("P", "T", T3, "D", D2, fluid);
    h3 = FluidProps("H", "T", T3, "D", D2, fluid);
    h4 = h3 + (1 - fDual) * q_in;
    T4 = FluidProps("T", "P", P3, "H", h4, fluid);
    s4 = FluidProps("S", "P", P3, "H", h4, fluid);
    T5 = solveTatD(fluid, D1, "S", s4, T1, T4);
    u5 = FluidProps("U", "T", T5, "D", D1, fluid);
    eta = 1 - (u5 - u1) / q_in;
end
