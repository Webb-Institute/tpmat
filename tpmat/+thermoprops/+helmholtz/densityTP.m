function rhoMol = densityTP(data, T, P)
% thermoprops.helmholtz.densityTP  Phase-aware molar density solve rho(T,P).
%
%   rhoMol = thermoprops.helmholtz.densityTP(data, T, P)
%
%   Solves p(rho,T) = P for the molar density (mol/m^3) of a Helmholtz-EOS
%   fluid.  The Helmholtz form is (T,rho)-explicit, so a (T,P) query requires
%   a 1-D root find on the pressure identity (Eq. (27) of the air publication).
%
%   Phase-aware root selection (lesson from the Water Region-3 root defect):
%   below the maxcondentherm temperature a sub-saturation isotherm p(rho) is
%   non-monotonic (van der Waals loop), so p(rho)=P can have multiple roots.
%   The physical branch is chosen with the publication's own ancillary
%   equations (Eqs. (1)-(3)):
%     P >= bubble pressure  -> liquid root, bracketed above the ancillary
%                              bubble density;
%     P <= dew pressure     -> vapor root, bracketed below the ancillary
%                              dew density;
%     dew < P < bubble      -> two-phase wedge: not a single-phase state.
%                              Raises ThermoPropsMAT:OutOfRange (pseudo-pure
%                              fluids such as Air have no defined quality).
%   At or above the maxcondentherm temperature the isotherm is monotonic and a
%   single full-range bracket is used.  (For air the sliver between the
%   critical temperature 132.5306 K and the maxcondentherm 132.6312 K is
%   classified with the same ancillary pair; the wedge there is < 10 kPa wide
%   and closes at the maxcondentherm.)
%
%   The root itself is found with bracketed fzero (base MATLAB, Brent-type,
%   safeguarded within the bracket) — same pattern proven for Water.
%
%   See also thermoprops.helmholtz.propsTRho, thermoprops.helmholtz.ancillaries

    f = @(rho) pressureOf(data, T, rho) - P;
    rhoMax = data.rhoMax_molm3;

    if T < data.T_reducing_K
        anc = thermoprops.helmholtz.ancillaries(data, T);
        wedgeLo = min(anc.pDew_Pa, anc.pBubble_Pa);
        wedgeHi = max(anc.pDew_Pa, anc.pBubble_Pa);

        if P > wedgeHi
            % --- Liquid branch: bracket above the ancillary bubble density ---
            lo = 0.95 * anc.rhoBubble_molm3;
            % Guard against ancillary fit error very near the bubble curve:
            % walk lo down until f(lo) < 0 (p(lo) below the target P).
            nGuard = 0;
            while f(lo) > 0 && nGuard < 10
                lo = 0.97 * lo;
                nGuard = nGuard + 1;
            end
            if f(lo) > 0
                outOfRangeWedge(data, T, P, anc);
            end
            hi = expandUp(f, 1.05 * anc.rhoBubble_molm3, rhoMax);

        elseif P < wedgeLo
            % --- Vapor branch: bracket below the ancillary dew density -------
            lo = 1e-9;                       % p -> 0 as rho -> 0, so f(lo) < 0
            hi = 1.05 * anc.rhoDew_molm3;
            nGuard = 0;
            while f(hi) < 0 && nGuard < 10   % ancillary fit-error guard
                hi = 1.03 * hi;
                nGuard = nGuard + 1;
            end
            if f(hi) < 0
                outOfRangeWedge(data, T, P, anc);
            end

        else
            outOfRangeWedge(data, T, P, anc);
        end
    else
        % --- At/above the maxcondentherm: monotonic isotherm, single root ----
        % Two-sided seed bracket (TASK-033): a narrow sign-changing bracket
        % around the ideal-gas density seed P/(R*T) instead of the former wide
        % [1e-9, hi], which placed the lower bound far below the root for dense
        % supercritical states.  The root is unchanged (isotherm is monotonic).
        [lo, hi] = bracketSeed(f, P / (data.R_JmolK * T), rhoMax);
    end

    rhoMol = fzero(f, [lo, hi]);
end

% =========================================================================
function p = pressureOf(data, T, rhoMol)
    % Pressure identity, Eq. (27): p = rho*R*T*(1 + delta*ar_d).
    delta = rhoMol / data.rho_reducing_molm3;
    tau   = data.T_reducing_K / T;
    [~, ar_d] = thermoprops.helmholtz.alphaRDerivs(data, delta, tau);
    p = rhoMol * data.R_JmolK * T * (1 + delta * ar_d);
end

function hi = expandUp(f, hi0, rhoMax)
    % Expand the upper bracket bound until f(hi) >= 0 or the cap is reached.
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

function outOfRangeWedge(data, T, P, anc)
    error("ThermoPropsMAT:OutOfRange", ...
        "(%s) T = %.6g K, P = %.6g Pa lies in the two-phase (bubble/dew) " + ...
        "region.\n  At this temperature the single-phase model requires " + ...
        "P >= %.6g Pa (bubble) or P <= %.6g Pa (dew).\n  %s is a pseudo-pure " + ...
        "fluid: two-phase states and vapor quality are not defined and are " + ...
        "not supported.", ...
        data.name, T, P, anc.pBubble_Pa, anc.pDew_Pa, data.name);
end
