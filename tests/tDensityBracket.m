function tests = tDensityBracket
% tDensityBracket  TASK-033 regression: the tightened supercritical density
% bracket (two-sided seed expansion in thermoprops.helmholtz.densityTPsat /
% densityTP) must recover the IDENTICAL molar-density root as a full-range
% [1e-9, rhoMax] bracket.  The supercritical isotherm p(rho) is monotonic, so
% the root is unique; this guards that the narrower bracket has not shifted the
% answer for any registered fluid.
    tests = functiontests(localfunctions);
end

function setupOnce(tc)
    here = fileparts(mfilename("fullpath"));
    tc.TestData.matlabDir = fullfile(here, "..", "tpmat");
    addpath(tc.TestData.matlabDir);
end

function testSeedBracketMatchesFullRange_satFluids(tc)
    % Framework fluids (true saturation line) use densityTPsat.  Each case is a
    % supercritical state (T > Tc).
    cases = { ...
        "nitrogenData", 200, 50e6; ...
        "co2Data",      350, 50e6; ...
        "ammoniaData",  450, 50e6; ...
        "propaneData",  400, 30e6; ...
        "isobutaneData",450, 20e6; ...
        "nitrogenData", 300, 0.2e6; ...   % low-density supercritical (seed ~ root)
        "co2Data",      320, 1.0e6 };      % near-critical-T supercritical
    for i = 1:size(cases, 1)
        d = thermoprops.fluids.(cases{i,1})();
        T = cases{i,2};  P = cases{i,3};
        rhoNew  = thermoprops.helmholtz.densityTPsat(d, T, P);
        rhoFull = fzero(@(r) pressureOf(d, T, r) - P, [1e-9, d.rhoMax_molm3]);
        verifyEqual(tc, rhoNew, rhoFull, "RelTol", 1e-9, ...
            sprintf("%s T=%g P=%g: seed bracket root differs from full-range root", ...
                    cases{i,1}, T, P));
    end
end

function testSeedBracketMatchesFullRange_air(tc)
    % Air (pseudo-pure) uses densityTP; above the maxcondentherm the same seed
    % bracket applies.
    d = thermoprops.fluids.airData();
    cases = { 200, 50e6; 300, 2.0e6 };
    for i = 1:size(cases, 1)
        T = cases{i,1};  P = cases{i,2};
        rhoNew  = thermoprops.helmholtz.densityTP(d, T, P);
        rhoFull = fzero(@(r) pressureOf(d, T, r) - P, [1e-9, d.rhoMax_molm3]);
        verifyEqual(tc, rhoNew, rhoFull, "RelTol", 1e-9, ...
            sprintf("Air T=%g P=%g: seed bracket root differs from full-range root", T, P));
    end
end

function p = pressureOf(d, T, rhoMol)
    % Pressure identity p = rho*R*T*(1 + delta*ar_delta); independent of the
    % engine's private helper so this is a genuine cross-check.
    delta = rhoMol / d.rho_reducing_molm3;
    tau   = d.T_reducing_K / T;
    [~, ar_d] = thermoprops.helmholtz.alphaRDerivs(d, delta, tau);
    p = rhoMol * d.R_JmolK * T * (1 + delta * ar_d);
end
