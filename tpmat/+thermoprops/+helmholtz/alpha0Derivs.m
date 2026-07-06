function [a0, a0_t, a0_tt] = alpha0Derivs(data, delta, tau)
% thermoprops.helmholtz.alpha0Derivs  Ideal-gas reduced Helmholtz energy and tau derivatives.
%
%   [a0, a0_t, a0_tt] = thermoprops.helmholtz.alpha0Derivs(data, delta, tau)
%
%   Evaluates the ideal-gas contribution alpha^0(delta,tau) of a data-driven
%   multiparameter Helmholtz-energy equation of state, plus its first and
%   second partial derivatives with respect to tau (delta enters only through
%   the leading ln(delta) term, whose tau derivatives are zero).
%
%   Term families (selected by the fields present in data.ideal)
%   ------------------------------------------------------------
%     ln(delta)                  always included (density-dependent ideal term)
%     N * tau^t                  power terms        (.polyN / .polyT)
%     N * ln(tau)                logarithmic term   (.logTauN)
%     N * ln(1 - exp(-theta*tau))            Planck-Einstein terms
%                                            (.peN / .peTheta)
%     N * ln(2/3 + exp(theta*tau))           "2/3" exponential term used by the
%                                            air formulation (.pe23N / .pe23Theta)
%
%   Source basis (Air): Lemmon, Jacobsen, Penoncello & Friend (2000),
%   J. Phys. Chem. Ref. Data 29(3), 331-385 — Eq. (24) (alpha^0) and its tau
%   derivatives Eqs. (48)-(49).  The generic derivative forms below reduce
%   exactly to Eqs. (48)-(49) for the air coefficient set.
%
%   See also thermoprops.helmholtz.alphaRDerivs, thermoprops.helmholtz.propsTRho

    id = data.ideal;

    a0    = log(delta);
    a0_t  = 0.0;
    a0_tt = 0.0;

    % Power terms: N*tau^t  ->  d/dtau = N*t*tau^(t-1); d2 = N*t*(t-1)*tau^(t-2)
    for k = 1:numel(id.polyN)
        N = id.polyN(k);
        t = id.polyT(k);
        a0 = a0 + N * tau^t;
        if t ~= 0
            a0_t = a0_t + N * t * tau^(t - 1);
            if t ~= 1
                a0_tt = a0_tt + N * t * (t - 1) * tau^(t - 2);
            end
        end
    end

    % Logarithmic term: N*ln(tau) -> N/tau; -N/tau^2
    if id.logTauN ~= 0
        a0    = a0    + id.logTauN * log(tau);
        a0_t  = a0_t  + id.logTauN / tau;
        a0_tt = a0_tt - id.logTauN / tau^2;
    end

    % Planck-Einstein terms: N*ln(1 - exp(-theta*tau))
    %   d/dtau  = N*theta/(exp(theta*tau) - 1)                    [Eq. (48) form]
    %   d2/dtau2= -N*theta^2*exp(theta*tau)/(exp(theta*tau)-1)^2  [Eq. (49) form]
    for k = 1:numel(id.peN)
        N  = id.peN(k);
        th = id.peTheta(k);
        e  = exp(th * tau);
        a0    = a0    + N * log(1 - exp(-th * tau));
        a0_t  = a0_t  + N * th / (e - 1);
        a0_tt = a0_tt - N * th^2 * e / (e - 1)^2;
    end

    % "2/3" exponential term: N*ln(2/3 + exp(theta*tau))
    %   d/dtau  = N*theta/((2/3)*exp(-theta*tau) + 1)                       [Eq. (48)]
    %   d2/dtau2= (2/3)*N*theta^2*exp(-theta*tau)/((2/3)*exp(-theta*tau)+1)^2 [Eq. (49)]
    if id.pe23N ~= 0
        N  = id.pe23N;
        th = id.pe23Theta;
        em = exp(-th * tau);
        a0    = a0    + N * log(2/3 + exp(th * tau));
        a0_t  = a0_t  + N * th / ((2/3) * em + 1);
        a0_tt = a0_tt + (2/3) * N * th^2 * em / ((2/3) * em + 1)^2;
    end
end
