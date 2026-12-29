function outPath = export_native_grid(fluidKey, opts)
% export_native_grid  Dev-only: dump the raw native EOS surface for an audit.
%
%   outPath = export_native_grid(fluidKey)
%   outPath = export_native_grid(fluidKey, Name=Value)
%
%   Sweeps a (T,P) grid for one Helmholtz framework fluid and writes the native
%   mass-basis properties (D,H,S,U,C) at each node to a JSON file, for the
%   companion deviation audit tests/audit_native_vs_coolprop.py (TASK-023).
%
%   This is DEVELOPMENT-ONLY tooling.  It is NOT called by any ordinary MATLAB
%   test and contains no runtime dependency.  It deliberately evaluates the
%   Helmholtz engine DIRECTLY (a thermoprops.helmholtz density solve +
%   thermoprops.helmholtz.propsTRho) rather than through the fluid wrapper, so
%   the exported surface is the RAW EOS — any near-critical exclusion band and
%   the melting-line guard in the wrapper are intentionally bypassed.  That is
%   what lets the audit measure deviation INSIDE a candidate band and so
%   size/justify it.
%
%   Scope: every registered Helmholtz fluid, by any registry name or alias.
%   Water/IF97 uses a different engine and is not supported.  Air is pseudo-pure,
%   so nodes inside its bubble/dew wedge have no single-phase density and are
%   exported with ok = false.
%
%   Name-Value options
%     Tgrid   – temperature nodes, K   (default: linspace(0.9*Tc, 1.1*Tc, 21),
%                                       capped at the fluid's maximum temperature)
%     Pgrid   – pressure nodes, Pa     (default: linspace(0.85*pc, 1.45*pc, 21))
%     OutPath – output JSON path       (default: fullfile(tempdir,
%                                       "native_grid_<fluid>.json"))
%
%   The default grid surrounds the critical point (the maxcondentherm for Air),
%   where omitted/optional term families and the near-critical ridge make
%   deviation most likely.
%
%   Example:
%     addpath("tpmat");
%     f = export_native_grid("co2");
%     % then:  python tests/audit_native_vs_coolprop.py --native <f>
%
%   See also tests/audit_native_vs_coolprop.py,
%            thermoprops.helmholtz.densityTPsat, thermoprops.helmholtz.densityTP,
%            thermoprops.helmholtz.propsTRho

    arguments
        fluidKey (1,1) string
        opts.Tgrid (1,:) double = []
        opts.Pgrid (1,:) double = []
        opts.OutPath (1,1) string = ""
    end

    [dataFn, backend, canonical] = resolveFluid(fluidKey);
    data = dataFn();

    if canonical == "Air"
        % Pseudo-pure: bubble/dew-aware density solve, no single critical point.
        densityFn = @thermoprops.helmholtz.densityTP;
        Tcentre   = data.T_reducing_K;
        Pcentre   = data.p_reducing_Pa;
    else
        densityFn = @thermoprops.helmholtz.densityTPsat;
        Tcentre   = data.Tc_K;
        Pcentre   = data.pc_Pa;
    end

    Tgrid = opts.Tgrid;
    Pgrid = opts.Pgrid;
    if isempty(Tgrid)
        Tgrid = linspace(0.90 * Tcentre, min(1.10 * Tcentre, data.Tmax_K), 21);
    end
    if isempty(Pgrid)
        Pgrid = linspace(0.85 * Pcentre, 1.45 * Pcentre, 21);
    end

    cases = struct("T_K", {}, "P_Pa", {}, ...
                   "D", {}, "H", {}, "S", {}, "U", {}, "C", {}, "ok", {});
    for T = Tgrid
        for P = Pgrid
            c = struct("T_K", T, "P_Pa", P, ...
                       "D", NaN, "H", NaN, "S", NaN, "U", NaN, "C", NaN, "ok", false);
            try
                rhoMol = densityFn(data, T, P);
                pr     = thermoprops.helmholtz.propsTRho(data, T, rhoMol);
                c.D = pr.D;  c.H = pr.H;  c.S = pr.S;  c.U = pr.U;  c.C = pr.C;
                c.ok = isfinite(pr.D) && isfinite(pr.C);
            catch
                c.ok = false;                  % leave NaNs; audit skips the node
            end
            cases(end+1) = c; %#ok<AGROW>
        end
    end

    out.fluid        = canonical;
    out.backend      = backend;
    out.generatedBy  = "export_native_grid.m (TASK-023)";
    out.note         = "Raw native Helmholtz EOS surface (wrapper band/melting " + ...
                       "guards bypassed) for tests/audit_native_vs_coolprop.py.";
    out.unitSystem   = "SI";
    out.outputs      = ["D", "H", "S", "U", "C"];
    out.nT           = numel(Tgrid);
    out.nP           = numel(Pgrid);
    out.cases        = cases;

    outPath = opts.OutPath;
    if outPath == ""
        outPath = string(fullfile(tempdir, "native_grid_" + ...
            regexprep(lower(canonical), "[^a-z0-9]", "") + ".json"));
    end
    fid = fopen(outPath, "w");
    if fid < 0
        error("ThermoPropsMAT:ConfigReadFailure", ...
            "export_native_grid: cannot open %s for writing.", outPath);
    end
    cleanup = onCleanup(@() fclose(fid));
    fwrite(fid, jsonencode(out, "PrettyPrint", true), "char");
    fprintf("Wrote %d nodes (%dx%d grid) for %s -> %s\n", ...
        numel(cases), numel(Tgrid), numel(Pgrid), canonical, outPath);
end

function [dataFn, backend, canonical] = resolveFluid(fluidKey)
% Names, aliases and the CoolProp backend come from the fluid registry; only the
% coefficient-data function has to be listed here.
    canonical = "";
    for entry = reshape(thermoprops.fluidRegistry(), 1, [])
        if any(upper(entry.aliases) == upper(fluidKey))
            canonical = entry.canonicalName;
            backend   = entry.referenceBackend;
            break
        end
    end

    switch canonical
        case "Air",           dataFn = @thermoprops.fluids.airData;
        case "Nitrogen",      dataFn = @thermoprops.fluids.nitrogenData;
        case "CarbonDioxide", dataFn = @thermoprops.fluids.co2Data;
        case "Ammonia",       dataFn = @thermoprops.fluids.ammoniaData;
        case "Propane",       dataFn = @thermoprops.fluids.propaneData;
        case "Isobutane",     dataFn = @thermoprops.fluids.isobutaneData;
        case "R134a",         dataFn = @thermoprops.fluids.r134aData;
        case "R32",           dataFn = @thermoprops.fluids.r32Data;
        case "R1234yf",       dataFn = @thermoprops.fluids.r1234yfData;
        case "R22",           dataFn = @thermoprops.fluids.r22Data;
        case "R12",           dataFn = @thermoprops.fluids.r12Data;
        case "R143a",         dataFn = @thermoprops.fluids.r143aData;
        case "R152a",         dataFn = @thermoprops.fluids.r152aData;
        case "R1234ze(E)",    dataFn = @thermoprops.fluids.r1234zeData;
        case "R23",           dataFn = @thermoprops.fluids.r23Data;
        otherwise
            error("ThermoPropsMAT:UnsupportedFluid", ...
                "export_native_grid: ""%s"" is not a registered Helmholtz fluid.\n" + ...
                "  Registered fluids: %s (Water is not supported here).", ...
                fluidKey, thermoprops.supportedFluidList());
    end
end
