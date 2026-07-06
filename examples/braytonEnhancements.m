function braytonEnhancements()
% braytonEnhancements  Brayton cycle with regeneration, intercooling, reheat.
%
%   Builds a simple air-standard Brayton cycle and four enhanced variants from
%   the same compressor pressure ratio and turbine inlet temperature, using the
%   real Air EOS through the public ThermoPropsMAT API.  Components are modelled
%   as ideal (isentropic compression/expansion, ideal regenerator) so the
%   thermodynamic effect of each enhancement is isolated.
%
%   Variants compared:
%     1  simple
%     2  + regeneration            (ideal recuperator)
%     3  + intercooling            (two-stage compression, intercool to T1)
%     4  + reheat                  (two-stage expansion, reheat to T3)
%     5  + intercool + reheat + regeneration
%
%   Intercool and reheat both use the optimal intermediate pressure
%   sqrt(P1*P2).  Usage:
%     addpath("tpmat");
%     braytonEnhancements

    fluid = "Air";
    T1 = 300;  P1 = 101325;   % compressor inlet
    rp = 10;   P2 = rp * P1;  % top pressure
    T3 = 1400;                % turbine inlet
    Pmid = sqrt(P1 * P2);     % optimal intercool/reheat pressure

    fprintf("\n=== Brayton enhancements (real Air EOS, ideal components) ===\n");
    fprintf("T1 = %.0f K, P1 = %.4g kPa, pressure ratio = %.0f, T3 = %.0f K\n", ...
            T1, P1/1e3, rp, T3);

    % ---- Shared anchor states ----------------------------------------------
    h1 = FluidProps("H", "T", T1, "P", P1, fluid);
    s1 = FluidProps("S", "T", T1, "P", P1, fluid);
    h3 = FluidProps("H", "T", T3, "P", P2, fluid);
    s3 = FluidProps("S", "T", T3, "P", P2, fluid);

    % ---- Single-stage compression / expansion ------------------------------
    h2  = FluidProps("H", "P", P2, "S", s1, fluid);   % compressor exit
    T2  = FluidProps("T", "P", P2, "H", h2, fluid);
    wc1 = h2 - h1;
    h4  = FluidProps("H", "P", P1, "S", s3, fluid);   % turbine exit
    T4  = FluidProps("T", "P", P1, "H", h4, fluid);
    wt1 = h3 - h4;

    % ---- Intercooled two-stage compression (intercool back to T1 at Pmid) --
    ha   = FluidProps("H", "P", Pmid, "S", s1, fluid);
    hb   = FluidProps("H", "T", T1,   "P", Pmid, fluid);
    sb   = FluidProps("S", "T", T1,   "P", Pmid, fluid);
    h2ic = FluidProps("H", "P", P2,   "S", sb, fluid);
    T2ic = FluidProps("T", "P", P2,   "H", h2ic, fluid);
    wc2  = (ha - h1) + (h2ic - hb);

    % ---- Reheat two-stage expansion (reheat back to T3 at Pmid) ------------
    hc   = FluidProps("H", "P", Pmid, "S", s3, fluid);
    hd   = FluidProps("H", "T", T3,   "P", Pmid, fluid);
    sd   = FluidProps("S", "T", T3,   "P", Pmid, fluid);
    h4rh = FluidProps("H", "P", P1,   "S", sd, fluid);
    T4rh = FluidProps("T", "P", P1,   "H", h4rh, fluid);
    wt2  = (h3 - hc) + (hd - h4rh);
    q_reheat = hd - hc;

    % ---- Assemble the five configurations ----------------------------------
    % Each row: net work, heat input, efficiency.
    cfg = struct("name", {}, "wnet", {}, "qin", {}, "eta", {});

    % 1: simple
    cfg(1).name = "simple";
    cfg(1).wnet = wt1 - wc1;
    cfg(1).qin  = h3 - h2;

    % 2: regeneration only (ideal recuperator: preheat compressed air to T4)
    h_regen2 = FluidProps("H", "T", T4, "P", P2, fluid);   % cold side leaves at T4
    cfg(2).name = "+ regen";
    cfg(2).wnet = wt1 - wc1;
    cfg(2).qin  = h3 - h_regen2;

    % 3: intercooling only
    cfg(3).name = "+ intercool";
    cfg(3).wnet = wt1 - wc2;
    cfg(3).qin  = h3 - h2ic;

    % 4: reheat only
    cfg(4).name = "+ reheat";
    cfg(4).wnet = wt2 - wc1;
    cfg(4).qin  = (h3 - h2) + q_reheat;

    % 5: intercool + reheat + regeneration
    h_regen5 = FluidProps("H", "T", T4rh, "P", P2, fluid); % preheat IC-exit to T4rh
    cfg(5).name = "+ IC+RH+regen";
    cfg(5).wnet = wt2 - wc2;
    cfg(5).qin  = (h3 - h_regen5) + q_reheat;

    fprintf("\n  %-16s %12s %12s %12s\n", "configuration", "w_net[J/kg]", "q_in[J/kg]", "eta_th[%]");
    etas = zeros(1, numel(cfg));
    for k = 1:numel(cfg)
        cfg(k).eta = cfg(k).wnet / cfg(k).qin;
        etas(k) = 100 * cfg(k).eta;
        fprintf("  %-16s %12.5g %12.5g %12.2f\n", cfg(k).name, cfg(k).wnet, cfg(k).qin, etas(k));
    end

    fprintf("\n  Intercooling raises net work (less compressor work);\n");
    fprintf("  reheat raises net work (more turbine work);\n");
    fprintf("  regeneration raises efficiency (recovers exhaust heat).\n");

    % ---- Bar chart ---------------------------------------------------------
    figure("Name", "Brayton enhancements", "Color", "w");
    bar(etas);
    set(gca, "XTickLabel", {cfg.name});
    ylabel("thermal efficiency  [%]");
    title("Brayton enhancements (ideal components, real Air)");
    grid on;
    for k = 1:numel(cfg)
        text(k, etas(k), sprintf("%.1f", etas(k)), ...
             "HorizontalAlignment", "center", "VerticalAlignment", "bottom");
    end

    fprintf("\n=== end ===\n\n");
end
