function rhoMol = densityTPsat(data, T, P)
% thermoprops.helmholtz.densityTPsat  Phase-aware density rho(T,P) for a pure fluid.
%
%   rhoMol = thermoprops.helmholtz.densityTPsat(data, T, P)
%
%   Solves p(rho,T) = P for the molar density (mol/m^3) of a pure
%   Helmholtz-EOS fluid that has a true saturation line (e.g. nitrogen),
%   choosing the physically correct root by comparing P to the EOS-consistent
%   saturation pressure psat(T) from thermoprops.helmholtz.saturationT:
%     T  >= Tc            : isotherm monotonic -> single full-range root.
%     T  <  Tc, P >= psat : compressed liquid -> root on the high-density
%                           branch (rho >= rho_liquid_saturation).
%     T  <  Tc, P <  psat : superheated vapor -> root on the low-density
%                           branch (rho <= rho_vapor_saturation).
%   Each branch is monotonic in rho, so a bracketed fzero (base MATLAB,
%   Brent-type) is safeguarded within the bracket.  A (T,P) query exactly on
%   psat is single-phase-ambiguous and is resolved to the liquid branch
%   (measure-zero case).
%
%   Unlike thermoprops.helmholtz.densityTP (pseudo-pure Air, bubble/dew wedge),
%   this routine uses the real saturation curve, so a sub-critical (T,P) point
%   is always single phase: the two-phase locus is the curve P = psat(T), not a
%   finite-width pressure band.
%
%   See also thermoprops.helmholtz.saturationT, thermoprops.helmholtz.propsTRho

    f      = @(rho) pressureOf(data, T, rho) - P;
    rhoMax = data.rhoMax_molm3;

    if T >= data.Tc_K
        % Supercritical isotherm is monotonic in rho, so the root is unique and
        % any bracket containing it yields the same fzero result.  Two-sided
        % geometric expansion around the ideal-gas seed P/(R*T) keeps the
        % bracket narrow (TASK-033), cutting fzero iterations relative to the
        % former wide [1e-9, hi] bracket whose lower bound sat far below the
        % root for dense supercritical states.
        [lo, hi] = bracketSeed(f, P / (data.R_JmolK * T), rhoMax);
        rhoMol = fzero(f, [lo, hi]);
        return
    end

    % Sub-critical: classify against the EOS saturation pressure.
    try
        sat  = thermoprops.helmholtz.saturationT(data, T);
        psat = sat.psat_Pa;
    catch
        % Immediate near-critical region (saturation roots merged): fall back
        % to a solve over the seed bracket.  The van der Waals loop is
        % negligibly shallow here, so a single bracket recovers the physical
        % root (TASK-033 seed bracketing applied here too).
        [lo, hi] = bracketSeed(f, P / (data.R_JmolK * T), rhoMax);
        rhoMol = fzero(f, [lo, hi]);
        return
    end

    if P >= psat
        % Compressed-liquid branch: rho >= saturated-liquid density.
        lo = sat.rhoLiq_molm3;            % f(lo) = psat - P <= 0
        if f(lo) >= 0
            % P equals psat to round-off, so the sign of f(lo) is noise and
            % [lo, hi] may not bracket: the root is the saturated liquid.
            rhoMol = lo;
            return
        end
        hi = expandUp(f, 1.01 * sat.rhoLiq_molm3, rhoMax);
    else
        % Superheated-vapor branch: rho <= saturated-vapor density.
        lo = 1e-9;                        % f(lo) < 0  (p -> 0 as rho -> 0)
        hi = sat.rhoVap_molm3;            % f(hi) = psat - P > 0
        if f(hi) <= 0
            rhoMol = hi;                  % P equals psat to round-off (as above)
            return
        end
    end

    rhoMol = fzero(f, [lo, hi]);
end

% =========================================================================
function p = pressureOf(data, T, rhoMol)
    delta = rhoMol / data.rho_reducing_molm3;
    tau   = data.T_reducing_K / T;
    [~, ar_d] = thermoprops.helmholtz.alphaRDerivs(data, delta, tau);
    p = rhoMol * data.R_JmolK * T * (1 + delta * ar_d);
end

function hi = expandUp(f, hi0, rhoMax)
    hi = max(hi0, 1e-6);
    while f(hi) < 0
        if hi >= rhoMax
            error("ThermoPropsMAT:OutOfRange", ...
                "No density root found below the solver cap (%.4g mol/m^3); " + ...
                "the requested state is outside the implemented model domain.", ...
                rhoMax);
        end
        hi = min(1.4 * hi, rhoMax);
    end
end

function [lo, hi] = bracketSeed(f, seed, rhoMax)
    % Two-sided geometric expansion around an ideal-gas density seed for a
    % monotonic (supercritical) isotherm.  The root is unique, so this returns
    % a tight sign-changing bracket: when the seed underestimates density
    % (f<0) it expands upward, tracking the last too-low value as the lower
    % bound; when the seed overestimates density (f>0, the common dense
    % supercritical case where Z>1) it expands downward toward rho -> 0, where
    % p -> 0 guarantees a sign change.  Same OutOfRange cap behaviour as
    % expandUp.  Yields the identical fzero root as the former [1e-9, hi]
    % bracket in fewer iterations (TASK-033).
    seed = min(max(seed, 1e-9), rhoMax);
    fs = f(seed);
    if fs < 0
        lo = seed;
        hi = seed;
        while f(hi) < 0
            if hi >= rhoMax
                error("ThermoPropsMAT:OutOfRange", ...
                    "No density root found below the solver cap (%.4g mol/m^3); " + ...
                    "the requested state is outside the implemented model domain.", ...
                    rhoMax);
            end
            lo = hi;
            hi = min(1.4 * hi, rhoMax);
        end
    elseif fs > 0
        hi = seed;
        lo = seed;
        while f(lo) > 0
            hi = lo;
            lo = 0.7 * lo;
            if lo <= 1e-9
                lo = 1e-9;
                break
            end
        end
    else
        % Seed sits on the root (measure-zero); return a hair-width bracket.
        lo = max(0.999 * seed, 1e-9);
        hi = min(1.001 * seed, rhoMax);
    end
end
