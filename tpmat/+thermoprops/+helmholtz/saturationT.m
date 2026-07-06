function sat = saturationT(data, T)
% thermoprops.helmholtz.saturationT  Pure-fluid phase equilibrium (Maxwell) at T.
%
%   sat = thermoprops.helmholtz.saturationT(data, T)
%
%   Solves the vapor-liquid phase-equilibrium conditions of a pure
%   Helmholtz-EOS fluid at temperature T (K), returning a struct:
%     psat_Pa          saturation pressure
%     rhoLiq_molm3     saturated-liquid molar density
%     rhoVap_molm3     saturated-vapor molar density
%
%   Method (EOS-consistent Maxwell criterion, NOT the ancillary fit)
%   ----------------------------------------------------------------
%   In reduced variables delta = rho/rho_r, tau = T_r/T, with the residual
%   reduced Helmholtz energy ar(delta,tau) and ar_d = d ar / d delta, the two
%   equilibrium conditions for a pure fluid are
%     equal pressure:  P(dL) = P(dV),  P(d) = d*(1 + d*ar_d)
%     equal Gibbs:     G(dL) = G(dV),  G(d) = ln(d) + ar + d*ar_d
%   (the ideal-gas and "+1" contributions are identical in both phases at the
%   same T and cancel).  This 2-D system in (dL, dV) is solved by a damped
%   Newton iteration seeded by the fluid's saturation ancillaries
%   (thermoprops.helmholtz.satAncillaries).  The saturation pressure is then
%   psat = rho_r*dL*R*T*(1 + dL*ar_d(dL)) (equal to the vapor-side value).
%
%   This is the generic saturation solve added in TASK-012; it enables
%   (P,Q)/(T,Q), quality output, and two-phase inversion handoff for every
%   pure framework fluid without per-fluid saturation code.
%
%   Raises ThermoPropsMAT:OutOfRange for T at or above the critical temperature
%   and for the immediate near-critical region where the two density roots
%   merge and the Newton iteration cannot separate them.
%
%   See also thermoprops.helmholtz.satAncillaries,
%            thermoprops.helmholtz.densityTPsat, thermoprops.helmholtz.alphaRDerivs

    Tc   = data.Tc_K;
    if T >= Tc
        error("ThermoPropsMAT:OutOfRange", ...
            "%s: saturation requested at T = %.6g K >= Tc = %.6g K.\n" + ...
            "  A vapor-liquid saturation state exists only below the critical " + ...
            "temperature.", data.name, T, Tc);
    end

    R    = data.R_JmolK;
    rhor = data.rho_reducing_molm3;
    tau  = data.T_reducing_K / T;

    anc  = thermoprops.helmholtz.satAncillaries(data, T);
    dL   = anc.rhoLiq_molm3 / rhor;
    dV   = anc.rhoVap_molm3 / rhor;

    converged = false;
    for it = 1:80
        [PL, GL, dPL, dGL] = branch(data, dL, tau);
        [PV, GV, dPV, dGV] = branch(data, dV, tau);

        F1 = PL - PV;
        F2 = GL - GV;

        % Convergence: pressures and Gibbs both match to a scale-relative
        % tolerance.  The Gibbs scale max(1,|GL|) matters for very low-T,
        % low-vapor-density saturation (e.g. R22 near its 115.73 K triple point,
        % where the reduced Gibbs magnitude is O(20-40) and a bare 1e-12 absolute
        % test is unreachable in double precision).  For the O(1)-Gibbs states of
        % the warmer fluids the factor is 1, so this is identical to the prior
        % absolute test; relaxing a convergence threshold can only let more
        % iterations converge, never fewer, so no previously-passing state
        % regresses.
        if abs(F1) <= 1e-12 * max(1, abs(PL)) && abs(F2) <= 1e-12 * max(1, abs(GL))
            converged = true;
            break
        end

        % Jacobian J = [dPL, -dPV; dGL, -dGV].
        detJ = dPL * (-dGV) - (-dPV) * dGL;
        if ~isfinite(detJ) || abs(detJ) < 1e-300
            break
        end
        stepL = (-dGV * F1 - (-dPV) * F2) / detJ;
        stepV = (dPL * F2 - dGL * F1) / detJ;

        % Damping: keep dL > dV > 0 and limit the step magnitude.
        lambda = 1.0;
        for k = 1:40
            nL = dL - lambda * stepL;
            nV = dV - lambda * stepV;
            if nL > nV && nV > 0 && nL < (data.rhoMax_molm3 / rhor)
                break
            end
            lambda = 0.5 * lambda;
        end
        relStep = max(abs(lambda * stepL) / max(dL, realmin), ...
                      abs(lambda * stepV) / max(dV, realmin));
        dL = dL - lambda * stepL;
        dV = dV - lambda * stepV;

        % Step-stagnation convergence.  At low T the reduced saturation pressure
        % is tiny (O(1e-5)), so P(dL) and P(dV) are O(1) quantities whose
        % difference F1 = PL - PV cannot reach 1e-12 absolute — it floors at the
        % O(1)-cancellation roundoff (~1e-12) and the residual test above never
        % trips even though the densities have stopped moving.  Once the Newton
        % step is negligible relative to the densities and the residuals are at
        % least loosely satisfied, the iteration is at its fixed point: accept.
        % This is an ADDITIONAL acceptance path (OR-ed with the residual test
        % above), so no previously-converging state is affected.
        if relStep <= 1e-10 && abs(F1) <= 1e-8 * max(1, abs(PL)) ...
                            && abs(F2) <= 1e-8 * max(1, abs(GL))
            converged = true;
            break
        end
    end

    if ~converged || ~(dL > dV && dV > 0)
        error("ThermoPropsMAT:OutOfRange", ...
            "%s: saturation solve did not converge at T = %.6g K (near-critical " + ...
            "region where the liquid and vapor density roots merge).\n" + ...
            "  Provide a temperature further below Tc = %.6g K.", ...
            data.name, T, Tc);
    end

    [~, ar_dL] = arVals(data, dL, tau);
    sat.psat_Pa      = rhor * dL * R * T * (1 + dL * ar_dL);
    sat.rhoLiq_molm3 = dL * rhor;
    sat.rhoVap_molm3 = dV * rhor;
end

% =========================================================================
function [P, G, dP, dG] = branch(data, delta, tau)
% Reduced pressure/Gibbs function and their delta-derivatives at one phase.
    [ar, ar_d, ar_dd] = arVals(data, delta, tau);
    P  = delta + delta^2 * ar_d;                       % P(delta) = d(1+d*ar_d)
    G  = log(delta) + ar + delta * ar_d;               % reduced Gibbs (sans common)
    dP = 1 + 2 * delta * ar_d + delta^2 * ar_dd;
    dG = 1 / delta + 2 * ar_d + delta * ar_dd;
end

function [ar, ar_d, ar_dd] = arVals(data, delta, tau)
    [ar, ar_d, ar_dd] = thermoprops.helmholtz.alphaRDerivs(data, delta, tau);
end
