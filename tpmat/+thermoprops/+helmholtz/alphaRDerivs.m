function [ar, ar_d, ar_dd, ar_t, ar_tt, ar_dt] = alphaRDerivs(data, delta, tau)
% thermoprops.helmholtz.alphaRDerivs  Residual reduced Helmholtz energy and derivatives.
%
%   [ar, ar_d, ar_dd, ar_t, ar_tt, ar_dt] = ...
%       thermoprops.helmholtz.alphaRDerivs(data, delta, tau)
%
%   Evaluates the residual contribution alpha^r(delta,tau) of a data-driven
%   multiparameter Helmholtz-energy equation of state, plus the partial
%   derivatives needed by the standard property identities:
%     ar_d  = d(ar)/d(delta)        ar_t  = d(ar)/d(tau)
%     ar_dd = d2(ar)/d(delta)^2     ar_tt = d2(ar)/d(tau)^2
%     ar_dt = d2(ar)/d(delta)d(tau)
%
%   Term families
%   -------------
%   Polynomial / exponential terms (always present), selected per term by
%   data.residual.l:
%     l == 0 : polynomial      N * delta^d * tau^t
%     l >= 1 : exponential     N * delta^d * tau^t * exp(-delta^l)
%   Gaussian (bell-shaped) terms (optional; present only when data.residual
%   carries the gauss substruct — TASK-012, Nitrogen):
%     G : N * delta^d * tau^t * exp(-eta*(delta-eps)^2 - beta*(tau-gamma)^2)
%   The gauss substruct has equal-length arrays N, d, t, eta, eps, beta, gamma.
%   Air (Lemmon 2000) has no Gaussian terms, so the substruct is absent and the
%   Gaussian loop is skipped — that fluid is unaffected.
%   Gao "type-B" terms (optional; present only when data.residual carries the
%   gaoB substruct — TASK-020, for fluids whose pinned CoolProp EOS uses
%   ResidualHelmholtzGaoB, e.g. Ammonia/Gao-2023):
%     B : N * delta^d * tau^t * exp( eta*(delta-eps)^2 + 1/(b + beta*(tau-gamma)^2) )
%   Note the delta exponent factor uses +eta (eta is itself negative in the
%   fluid data) and the tau dependence is a Lorentzian 1/(b + beta*(tau-gamma)^2),
%   NOT a Gaussian.  The gaoB substruct has equal-length arrays
%   N, d, t, eta, eps, beta, gamma, b.  Fluids without it (Air/N2/CO2 and the
%   power-only refrigerants) skip the loop and are unaffected.
%
%   Source basis (Air, poly/exp): Lemmon, Jacobsen, Penoncello & Friend (2000),
%   J. Phys. Chem. Ref. Data 29(3), 331-385 — Eq. (26) (alpha^r) and its
%   derivatives Eqs. (50)-(55).  The l = 0 case reduces the exponential factors
%   to 1.
%   Source basis (Gaussian family): Span, Lemmon, Jacobsen, Wagner & Yokozeki
%   (2000), J. Phys. Chem. Ref. Data 29(6), 1361-1433 — the Gaussian
%   (bell-shaped) term group of the nitrogen reference equation of state, and
%   its standard delta/tau derivatives (see thermoprops.fluids.nitrogenData).
%
%   See also thermoprops.helmholtz.alpha0Derivs, thermoprops.helmholtz.propsTRho

    res = data.residual;

    ar    = 0.0;
    ar_d  = 0.0;
    ar_dd = 0.0;
    ar_t  = 0.0;
    ar_tt = 0.0;
    ar_dt = 0.0;

    for k = 1:numel(res.N)
        N = res.N(k);
        d = res.d(k);
        t = res.t(k);
        l = res.l(k);

        if l == 0
            % Polynomial term: N * delta^d * tau^t   [first sums of Eqs. (50)-(55)]
            base  = N * delta^d * tau^t;
            ar    = ar    + base;
            ar_d  = ar_d  + d * base / delta;
            ar_dd = ar_dd + d * (d - 1) * base / delta^2;
            ar_t  = ar_t  + t * base / tau;
            ar_tt = ar_tt + t * (t - 1) * base / tau^2;
            ar_dt = ar_dt + d * t * base / (delta * tau);
        else
            % Exponential term: N * delta^d * tau^t * exp(-delta^l)
            % [second sums of Eqs. (50)-(55)]
            dl    = delta^l;
            base  = N * delta^d * tau^t * exp(-dl);
            ar    = ar    + base;
            ar_d  = ar_d  + base * (d - l * dl) / delta;
            ar_dd = ar_dd + base * ((d - l * dl) * (d - 1 - l * dl) - l^2 * dl) / delta^2;
            ar_t  = ar_t  + t * base / tau;
            ar_tt = ar_tt + t * (t - 1) * base / tau^2;
            ar_dt = ar_dt + t * base * (d - l * dl) / (delta * tau);
        end
    end

    % --- Gaussian (bell-shaped) terms, if present ---------------------------
    % G = N * delta^d * tau^t * exp(-eta*(delta-eps)^2 - beta*(tau-gamma)^2)
    % With Ddel = d/delta - 2*eta*(delta-eps) and Dtau = t/tau - 2*beta*(tau-gamma):
    %   dG/ddelta      = G * Ddel
    %   d2G/ddelta^2   = G * (Ddel^2 - d/delta^2 - 2*eta)
    %   dG/dtau        = G * Dtau
    %   d2G/dtau^2     = G * (Dtau^2 - t/tau^2 - 2*beta)
    %   d2G/ddelta/dtau= G * Ddel * Dtau
    if isfield(res, "gauss")
        g = res.gauss;
        for k = 1:numel(g.N)
            d = g.d(k);
            t = g.t(k);
            eta   = g.eta(k);
            eps   = g.eps(k);
            beta  = g.beta(k);
            gamma = g.gamma(k);

            base = g.N(k) * delta^d * tau^t ...
                 * exp(-eta * (delta - eps)^2 - beta * (tau - gamma)^2);
            Ddel = d / delta - 2 * eta  * (delta - eps);
            Dtau = t / tau   - 2 * beta * (tau   - gamma);

            ar    = ar    + base;
            ar_d  = ar_d  + base * Ddel;
            ar_dd = ar_dd + base * (Ddel^2 - d / delta^2 - 2 * eta);
            ar_t  = ar_t  + base * Dtau;
            ar_tt = ar_tt + base * (Dtau^2 - t / tau^2 - 2 * beta);
            ar_dt = ar_dt + base * Ddel * Dtau;
        end
    end

    % --- Gao "type-B" terms, if present -------------------------------------
    % B = N * delta^d * tau^t * exp( eta*(delta-eps)^2 + 1/(b + beta*(tau-gamma)^2) )
    % The term factors into a delta-only part F_delta = delta^d*exp(eta*(delta-eps)^2)
    % and a tau-only part F_tau = tau^t*exp(1/w), w = b + beta*(tau-gamma)^2, so
    % every derivative is a product (the mixed derivative is base*Ddel*Dtau).
    % With Ddel = d/delta + 2*eta*(delta-eps)  (= d ln F_delta / d delta) and
    %      Dtau = t/tau + q1, q1 = d(1/w)/dtau = -2*beta*(tau-gamma)/w^2
    %                              (= d ln F_tau / d tau):
    %   dB/ddelta      = B * Ddel
    %   d2B/ddelta^2   = B * (Ddel^2 - d/delta^2 + 2*eta)
    %   dB/dtau        = B * Dtau
    %   d2B/dtau^2     = B * (Dtau^2 - t/tau^2 + q2)
    %   d2B/ddelta/dtau= B * Ddel * Dtau
    % where q2 = d2(1/w)/dtau^2 = 8*beta^2*(tau-gamma)^2/w^3 - 2*beta/w^2.
    % Functional form verified against CoolProp src/Helmholtz.cpp
    % ResidualHelmholtzGaoB::all (Ftau = tau^t*exp(1/(b+beta*(tau-gamma)^2)),
    % Fdelta = delta^d*exp(eta*(delta-eps)^2), alphar += n*Ftau*Fdelta).
    if isfield(res, "gaoB")
        gb = res.gaoB;
        for k = 1:numel(gb.N)
            d     = gb.d(k);
            t     = gb.t(k);
            eta   = gb.eta(k);
            eps   = gb.eps(k);
            beta  = gb.beta(k);
            gamma = gb.gamma(k);
            b     = gb.b(k);

            w  = b + beta * (tau - gamma)^2;
            q1 = -2 * beta * (tau - gamma) / w^2;
            q2 = 8 * beta^2 * (tau - gamma)^2 / w^3 - 2 * beta / w^2;

            base = gb.N(k) * delta^d * tau^t ...
                 * exp(eta * (delta - eps)^2 + 1 / w);
            Ddel = d / delta + 2 * eta * (delta - eps);
            Dtau = t / tau   + q1;

            ar    = ar    + base;
            ar_d  = ar_d  + base * Ddel;
            ar_dd = ar_dd + base * (Ddel^2 - d / delta^2 + 2 * eta);
            ar_t  = ar_t  + base * Dtau;
            ar_tt = ar_tt + base * (Dtau^2 - t / tau^2 + q2);
            ar_dt = ar_dt + base * Ddel * Dtau;
        end
    end
end
