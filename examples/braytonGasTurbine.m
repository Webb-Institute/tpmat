function braytonGasTurbine()
% braytonGasTurbine  Open air-standard Brayton (gas-turbine) cycle, real Air EOS.
%
%   Models a simple gas-turbine: compressor -> combustor (constant pressure
%   heat addition) -> turbine -> exhaust, using the native Air Helmholtz EOS
%   through the public ThermoPropsMAT API.  Because real-gas enthalpies are
%   used (temperature-dependent cp), the result differs from the classic
%   constant-cp ideal-gas Brayton formula — that difference is the point.
%
%   Usage:
%     addpath("tpmat");
%     braytonGasTurbine
%
%   States (steady-flow, per unit mass):
%     1  compressor inlet (ambient)        (T1, P1)
%     2  compressor exit                   (P2 = rp*P1, real, via eta_c)
%     3  turbine inlet (combustor exit)    (T3, P2)
%     4  turbine exit                      (P1, real, via eta_t)
%
%   SI units throughout: T [K], P [Pa], h [J/kg], s [J/(kg*K)].

    fluid    = "Air";
    T1       = 300;       % compressor inlet temperature [K]
    P1       = 101325;    % ambient pressure             [Pa]
    rp       = 12;        % compressor pressure ratio    [-]
    T3       = 1400;      % turbine inlet temperature    [K]
    eta_c    = 0.85;      % compressor isentropic efficiency
    eta_t    = 0.88;      % turbine isentropic efficiency
    P2       = rp * P1;

    fprintf("\n=== Open air-standard Brayton cycle (real Air EOS) ===\n");
    fprintf("T1 = %.1f K,  P1 = %.4g kPa,  pressure ratio = %.1f,  T3 = %.1f K\n", ...
            T1, P1/1e3, rp, T3);
    fprintf("eta_compressor = %.0f %%,  eta_turbine = %.0f %%\n", 100*eta_c, 100*eta_t);

    % -- State 1: compressor inlet -------------------------------------------
    h1 = FluidProps("H", "T", T1, "P", P1, fluid);
    s1 = FluidProps("S", "T", T1, "P", P1, fluid);

    % -- State 2: compressor exit (isentropic target, then efficiency) -------
    h2s = FluidProps("H", "P", P2, "S", s1, fluid);
    h2  = h1 + (h2s - h1) / eta_c;
    T2  = FluidProps("T", "P", P2, "H", h2, fluid);
    s2  = FluidProps("S", "P", P2, "H", h2, fluid);
    w_comp = h2 - h1;

    % -- State 3: turbine inlet ----------------------------------------------
    h3 = FluidProps("H", "T", T3, "P", P2, fluid);
    s3 = FluidProps("S", "T", T3, "P", P2, fluid);

    % -- State 4: turbine exit (isentropic target, then efficiency) ----------
    h4s = FluidProps("H", "P", P1, "S", s3, fluid);
    h4  = h3 - eta_t * (h3 - h4s);
    T4  = FluidProps("T", "P", P1, "H", h4, fluid);
    s4  = FluidProps("S", "P", P1, "H", h4, fluid);
    w_turb = h3 - h4;

    % -- Performance ---------------------------------------------------------
    q_in   = h3 - h2;
    w_net  = w_turb - w_comp;
    eta_th = w_net / q_in;
    bwr    = w_comp / w_turb;

    states = {
        "1 compressor in",  T1, P1, h1, s1
        "2 compressor out", T2, P2, h2, s2
        "3 turbine in",     T3, P2, h3, s3
        "4 turbine out",    T4, P1, h4, s4
    };
    fprintf("\n  %-18s %9s %12s %14s %14s\n", "state", "T [K]", "P [Pa]", "h [J/kg]", "s [J/kgK]");
    for k = 1:size(states,1)
        fprintf("  %-18s %9.2f %12.5g %14.6g %14.6g\n", states{k,:});
    end

    fprintf("\n  Compressor work w_comp = %10.4g J/kg\n", w_comp);
    fprintf("  Turbine work    w_turb = %10.4g J/kg\n", w_turb);
    fprintf("  Heat added      q_in   = %10.4g J/kg\n", q_in);
    fprintf("  Net work        w_net  = %10.4g J/kg\n", w_net);
    fprintf("  Back-work ratio        = %.2f %%  (compressor consumes this share of turbine work)\n", 100*bwr);
    fprintf("  Thermal efficiency     = %.2f %%\n", 100*eta_th);

    % -- T-s diagram ---------------------------------------------------------
    figure("Name", "Brayton — T-s", "Color", "w");
    plot([s1 s2 s3 s4 s1], [T1 T2 T3 T4 T1], "r-o", ...
         "LineWidth", 1.5, "MarkerFaceColor", "r");
    grid on;
    xlabel("specific entropy  s  [J/(kg K)]");
    ylabel("temperature  T  [K]");
    title(sprintf("Air-standard Brayton: \\eta_{th} = %.1f%%, BWR = %.1f%%", ...
                  100*eta_th, 100*bwr));
    text(s1, T1, "  1"); text(s2, T2, "  2");
    text(s3, T3, "  3"); text(s4, T4, "  4");

    fprintf("\n=== end ===\n\n");
end
