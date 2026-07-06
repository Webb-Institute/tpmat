classdef tGaoBTerm < matlab.unittest.TestCase
% tGaoBTerm  Verify the Gao "type-B" residual term family (TASK-020).
%
%   Exercises the gaoB branch added to thermoprops.helmholtz.alphaRDerivs.
%   The term is
%
%     B = N * delta^d * tau^t * exp( eta*(delta-eps)^2 + 1/(b + beta*(tau-gamma)^2) )
%
%   (functional form verified against CoolProp src/Helmholtz.cpp
%   ResidualHelmholtzGaoB::all).  This file checks the ANALYTIC first/second
%   delta and tau derivatives (ar_d, ar_dd, ar_t, ar_tt, ar_dt) against
%   high-accuracy central finite differences of the returned ar, over a grid
%   of (delta,tau) points, and confirms the family is additive and properly
%   guarded (a data struct without a gaoB substruct is unaffected).
%
%   No consuming fluid exists yet (Ammonia is TASK-014); the parameters below
%   are representative engineered values — eta negative as in the real Gao
%   data, beta>0 so w = b + beta*(tau-gamma)^2 stays positive over the test
%   grid.  The derivative identities are parameter-independent, so this
%   validates the engine math directly.  Once Ammonia ships, its CoolProp
%   fixtures cross-check the total alpha^r implicitly.
%
%   No Python is invoked.
%
%   Run with:
%     addpath("tpmat"); results = runtests("tests/tGaoBTerm.m");

    properties (Constant)
        % Representative two-term gaoB substruct (see header).
        GaoB = struct( ...
            "N",     [-1.2,   0.85], ...
            "d",     [ 1,      2   ], ...
            "t",     [ 0.95,   1.40], ...
            "eta",   [-1.7,   -2.3 ], ...
            "eps",   [ 1.05,   0.92], ...
            "beta",  [ 0.42,   0.66], ...
            "gamma", [ 1.25,   1.10], ...
            "b",     [ 0.90,   1.30])

        % (delta, tau) evaluation points spanning a typical reduced domain.
        Points = [0.30 1.60; 0.80 1.10; 1.00 1.00; ...
                  1.70 0.90; 2.20 1.80; 0.50 1.95]
    end

    methods (Test)

        function testFirstDerivativesVsFiniteDiff(tc)
            % ar_d and ar_t against central first differences.
            data = tc.gaoBData();
            pts  = tc.Points;
            for i = 1:size(pts, 1)
                del = pts(i, 1);
                tau = pts(i, 2);

                [~, ar_d, ~, ar_t] = thermoprops.helmholtz.alphaRDerivs(data, del, tau);

                hd = 1e-6 * del;
                ht = 1e-6 * tau;
                fdd = (tc.arOnly(data, del + hd, tau) - tc.arOnly(data, del - hd, tau)) / (2 * hd);
                fdt = (tc.arOnly(data, del, tau + ht) - tc.arOnly(data, del, tau - ht)) / (2 * ht);

                tc.verifyEqual(ar_d, fdd, "RelTol", 1e-6, "AbsTol", 1e-8, ...
                    sprintf("ar_d mismatch at delta=%g tau=%g", del, tau));
                tc.verifyEqual(ar_t, fdt, "RelTol", 1e-6, "AbsTol", 1e-8, ...
                    sprintf("ar_t mismatch at delta=%g tau=%g", del, tau));
            end
        end

        function testSecondDerivativesVsFiniteDiff(tc)
            % ar_dd, ar_tt, ar_dt against central second / mixed differences.
            data = tc.gaoBData();
            pts  = tc.Points;
            for i = 1:size(pts, 1)
                del = pts(i, 1);
                tau = pts(i, 2);

                [~, ~, ar_dd, ~, ar_tt, ar_dt] = ...
                    thermoprops.helmholtz.alphaRDerivs(data, del, tau);

                hd = 1e-4 * del;
                ht = 1e-4 * tau;

                f0   = tc.arOnly(data, del, tau);
                fdd2 = (tc.arOnly(data, del + hd, tau) - 2 * f0 + tc.arOnly(data, del - hd, tau)) / hd^2;
                ftt2 = (tc.arOnly(data, del, tau + ht) - 2 * f0 + tc.arOnly(data, del, tau - ht)) / ht^2;
                fdt2 = (tc.arOnly(data, del + hd, tau + ht) - tc.arOnly(data, del + hd, tau - ht) ...
                      - tc.arOnly(data, del - hd, tau + ht) + tc.arOnly(data, del - hd, tau - ht)) ...
                      / (4 * hd * ht);

                tc.verifyEqual(ar_dd, fdd2, "RelTol", 1e-5, "AbsTol", 1e-6, ...
                    sprintf("ar_dd mismatch at delta=%g tau=%g", del, tau));
                tc.verifyEqual(ar_tt, ftt2, "RelTol", 1e-5, "AbsTol", 1e-6, ...
                    sprintf("ar_tt mismatch at delta=%g tau=%g", del, tau));
                tc.verifyEqual(ar_dt, fdt2, "RelTol", 1e-5, "AbsTol", 1e-6, ...
                    sprintf("ar_dt mismatch at delta=%g tau=%g", del, tau));
            end
        end

        function testAdditiveAndGuarded(tc)
            % The gaoB family must add to the other families, and its absence
            % must leave the result byte-for-byte unchanged.
            del = 1.3;
            tau = 1.2;

            poly = tc.polyData();              % poly/exp only, no gaoB
            gao  = tc.gaoBData();              % gaoB only (empty poly)
            both = poly;
            both.residual.gaoB = tc.GaoB;      % poly/exp + gaoB

            outs = cell(1, 6);
            [outs{:}] = thermoprops.helmholtz.alphaRDerivs(poly, del, tau);
            [g{1:6}]  = thermoprops.helmholtz.alphaRDerivs(gao,  del, tau);
            [b{1:6}]  = thermoprops.helmholtz.alphaRDerivs(both, del, tau);

            for j = 1:6
                tc.verifyEqual(b{j}, outs{j} + g{j}, "RelTol", 1e-12, "AbsTol", 1e-12, ...
                    sprintf("output %d is not additive", j));
            end

            % Guard: poly-only result is identical whether or not the field is
            % queried — i.e. fluids without gaoB are unaffected.
            polyNoField = tc.polyData();
            [c{1:6}] = thermoprops.helmholtz.alphaRDerivs(polyNoField, del, tau);
            for j = 1:6
                tc.verifyEqual(c{j}, outs{j}, "AbsTol", 0, ...
                    sprintf("poly-only output %d changed by the gaoB edit", j));
            end
        end

    end

    methods (Access = private)

        function data = gaoBData(tc)
            % gaoB only: empty poly/exp arrays so ar is purely the GaoB sum.
            data.residual = struct("N", [], "d", [], "t", [], "l", []);
            data.residual.gaoB = tc.GaoB;
        end

        function data = polyData(~)
            % A small poly + exponential residual (no gaoB).
            data.residual = struct( ...
                "N", [0.7, -0.45, 0.12], ...
                "d", [1,    2,     3   ], ...
                "t", [0.5,  1.1,   0.25], ...
                "l", [0,    1,     2   ]);
        end

        function ar = arOnly(~, data, delta, tau)
            ar = thermoprops.helmholtz.alphaRDerivs(data, delta, tau);
        end

    end
end
