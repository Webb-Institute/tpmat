function airStandardPistonCycles()
% airStandardPistonCycles  Otto, Diesel and Dual air-standard cycles, real Air EOS.
%
%   Computes the three classic reciprocating-engine air-standard cycles from a
%   common inlet state, compression ratio, and heat input, using the native Air
%   Helmholtz EOS through the public ThermoPropsMAT API.  Isentropic and
%   constant-volume strokes are resolved by a small 1-D root find (fzero, base
%   MATLAB) over the robust (T,D) property evaluator FluidProps("S"/"U",...,
%   "T",T,"D",D,...): hold the known density (volume) fixed and solve for the
%   temperature that matches the target entropy or internal energy.  Because
%   real-gas internal energy/enthalpy are used (temperature-dependent cp), the
%   efficiencies differ slightly from the constant-cp ideal-gas textbook
%   formulas.
%
%   The heat input is chosen so every peak temperature stays inside the Air EOS
%   validity range (T <= 2000 K).
%
%   Cycles (per unit mass):
%     Otto    1-2 isentropic compr.; 2-3 const-V heat add; 3-4 isentropic exp.;
%             4-1 const-V heat reject.
%     Diesel  1-2 isentropic compr.; 2-3 const-P heat add; 3-4 isentropic exp.;
%             4-1 const-V heat reject.
%     Dual    1-2 isentropic compr.; 2-3 const-V then 3-4 const-P heat add;
%             4-5 isentropic exp.; 5-1 const-V heat reject.
%
%   Usage:
%     addpath("tpmat");
%     airStandardPistonCycles

    fluid = "Air";
    T1   = 300;        % intake temperature   [K]
    P1   = 101325;     % intake pressure      [Pa]
    r    = 9;          % compression ratio v1/v2 [-]
    q_in = 700e3;      % total heat added     [J/kg]  (keeps peak T < 2000 K)
    fDual = 0.5;       % fraction of q_in added at constant volume (Dual cycle)

    fprintf("\n=== Air-standard piston cycles (real Air EOS) ===\n");
    fprintf("T1 = %.0f K, P1 = %.4g kPa, compression ratio r = %.0f, q_in = %.0f kJ/kg\n", ...
            T1, P1/1e3, r, q_in/1e3);
    fprintf("(same r and q_in for all three so the cycles compare fairly)\n");

    % ---- Shared state 1 and isentropic compression to state 2 --------------
    D1 = FluidProps("D", "T", T1, "P", P1, fluid);
    s1 = FluidProps("S", "T", T1, "P", P1, fluid);
    u1 = FluidProps("U", "T", T1, "P", P1, fluid);
    D2 = D1 * r;                                        % v2 = v1/r
    T2 = solveTatD(fluid, D2, "S", s1, T1, 2000);      % isentropic compression
    u2 = FluidProps("U", "T", T2, "D", D2, fluid);
    P2 = FluidProps("P", "T", T2, "D", D2, fluid);
    h2 = FluidProps("H", "T", T2, "D", D2, fluid);
    s2 = FluidProps("S", "T", T2, "D", D2, fluid);

    % ===================== Otto =============================================
    u3o = u2 + q_in;                                   % const-V heat addition
    T3o = solveTatD(fluid, D2, "U", u3o, T2, 2000);
    s3o = FluidProps("S", "T", T3o, "D", D2, fluid);
    T4o = solveTatD(fluid, D1, "S", s3o, T1, T3o);     % isentropic expansion to v1
    u4o = FluidProps("U", "T", T4o, "D", D1, fluid);
    qout_o = u4o - u1;
    eta_o  = 1 - qout_o / q_in;
    otto.s = [s1, s2, s3o, FluidProps("S","T",T4o,"D",D1,fluid), s1];
    otto.T = [T1, T2, T3o, T4o, T1];

    % ===================== Diesel ==========================================
    h3d = h2 + q_in;                                   % const-P heat addition
    T3d = FluidProps("T", "P", P2, "H", h3d, fluid);
    s3d = FluidProps("S", "P", P2, "H", h3d, fluid);
    T4d = solveTatD(fluid, D1, "S", s3d, T1, T3d);     % isentropic expansion to v1
    u4d = FluidProps("U", "T", T4d, "D", D1, fluid);
    qout_d = u4d - u1;
    eta_d  = 1 - qout_d / q_in;
    diesel.s = [s1, s2, s3d, FluidProps("S","T",T4d,"D",D1,fluid), s1];
    diesel.T = [T1, T2, T3d, T4d, T1];

    % ===================== Dual ============================================
    u3x = u2 + fDual * q_in;                           % const-V part
    T3x = solveTatD(fluid, D2, "U", u3x, T2, 2000);
    P3x = FluidProps("P", "T", T3x, "D", D2, fluid);
    h3x = FluidProps("H", "T", T3x, "D", D2, fluid);
    s3x = FluidProps("S", "T", T3x, "D", D2, fluid);
    h4x = h3x + (1 - fDual) * q_in;                    % const-P part
    T4x = FluidProps("T", "P", P3x, "H", h4x, fluid);
    s4x = FluidProps("S", "P", P3x, "H", h4x, fluid);
    T5x = solveTatD(fluid, D1, "S", s4x, T1, T4x);     % isentropic expansion to v1
    u5x = FluidProps("U", "T", T5x, "D", D1, fluid);
    qout_x = u5x - u1;
    eta_x  = 1 - qout_x / q_in;
    dual.s = [s1, s2, s3x, s4x, FluidProps("S","T",T5x,"D",D1,fluid), s1];
    dual.T = [T1, T2, T3x, T4x, T5x, T1];

    % ---- Report ------------------------------------------------------------
    fprintf("\n  %-8s %10s %10s %10s %12s\n", ...
            "cycle", "T_peak[K]", "qout[kJ]", "wnet[kJ]", "eta_th[%]");
    printRow("Otto",   T3o, qout_o, q_in, eta_o);
    printRow("Diesel", T3d, qout_d, q_in, eta_d);
    printRow("Dual",   T4x, qout_x, q_in, eta_x);

    fprintf("\n  At equal compression ratio and equal heat input, Otto is most\n");
    fprintf("  efficient, Diesel least, and Dual in between — as theory predicts.\n");

    % ---- T-s overlay -------------------------------------------------------
    figure("Name", "Otto / Diesel / Dual — T-s", "Color", "w");
    hold on; grid on;
    plot(otto.s,   otto.T,   "r-o", "LineWidth", 1.3);
    plot(diesel.s, diesel.T, "b-s", "LineWidth", 1.3);
    plot(dual.s,   dual.T,   "k-^", "LineWidth", 1.3);
    xlabel("specific entropy  s  [J/(kg K)]");
    ylabel("temperature  T  [K]");
    title("Air-standard piston cycles (real Air EOS)");
    legend(sprintf("Otto  (%.1f%%)",   100*eta_o), ...
           sprintf("Diesel (%.1f%%)",  100*eta_d), ...
           sprintf("Dual  (%.1f%%)",   100*eta_x), "Location", "southeast");
    hold off;

    fprintf("\n=== end ===\n\n");
end

% =========================================================================
% Local helpers
% =========================================================================
function T = solveTatD(fluid, Dfixed, propKey, target, Tlo, Thi)
    % Solve for temperature at fixed density Dfixed such that the chosen
    % property (S or U) equals target, via fzero over the robust (T,D)
    % evaluator.  S and U are monotone increasing in T at fixed D, so the
    % bracket [Tlo, Thi] is reliable.
    f = @(T) FluidProps(propKey, "T", T, "D", Dfixed, fluid) - target;
    T = fzero(f, [Tlo, Thi]);
end

function printRow(name, Tpeak, qout, qin, eta)
    fprintf("  %-8s %10.1f %10.1f %10.1f %12.2f\n", ...
            name, Tpeak, qout/1e3, (qin - qout)/1e3, 100*eta);
end
