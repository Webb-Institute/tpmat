function anc = ancillaries(data, T)
% thermoprops.helmholtz.ancillaries  Evaluate saturation-boundary ancillary equations.
%
%   anc = thermoprops.helmholtz.ancillaries(data, T)
%
%   Evaluates the fluid's bubble/dew ancillary curves at temperature T (K) and
%   returns a struct:
%     pBubble_Pa       bubble-point pressure
%     pDew_Pa          dew-point pressure
%     rhoBubble_molm3  bubble-point (liquid) molar density
%     rhoDew_molm3     dew-point (vapor) molar density
%
%   These curves are fitted ancillary equations, not the equation of state:
%   they are used only for phase classification (two-phase wedge detection)
%   and for seeding/bracketing the density solver — never as property output.
%
%   Source basis (Air): Lemmon, Jacobsen, Penoncello & Friend (2000),
%   J. Phys. Chem. Ref. Data 29(3) — Eqs. (1)-(3), coefficients Table 10,
%   reducing values at the maxcondentherm (Table 9).  Eq. (1) (pressure):
%       ln(p/pj) = (Tj/T) * sum_i N_i * theta^(i/2),  theta = 1 - T/Tj
%   Eq. (2) (bubble density):
%       rho/rhoj - 1 = N1*th^0.65 + N2*th^0.85 + N3*th^0.95 + N4*th^1.1
%                      + N5*ln(T/Tj)
%   Eq. (3) (dew density):
%       ln(rho/rhoj) = N1*th^0.41 + N2*th^1.0 + N3*th^2.8 + N4*th^6.5
%   Valid from the solidification point to the maxcondentherm (59.75 K to
%   132.6312 K for air).
%
%   See also thermoprops.helmholtz.densityTP

    Tj   = data.T_reducing_K;
    pj   = data.p_reducing_Pa;
    rhoj = data.rho_reducing_molm3;
    a    = data.ancillary;

    theta = 1 - T / Tj;
    theta = max(theta, 0);   % clamp tiny negative round-off at T -> Tj

    % --- Eq. (1): bubble- and dew-point pressures --------------------------
    sBub = 0.0;
    sDew = 0.0;
    for i = 1:8
        th = theta^(i / 2);
        sBub = sBub + a.bubbleP_N(i) * th;
        sDew = sDew + a.dewP_N(i)    * th;
    end
    anc.pBubble_Pa = pj * exp((Tj / T) * sBub);
    anc.pDew_Pa    = pj * exp((Tj / T) * sDew);

    % --- Eq. (2): bubble-point (liquid) density ----------------------------
    n = a.bubbleD_N;
    anc.rhoBubble_molm3 = rhoj * (1 ...
        + n(1) * theta^0.65 + n(2) * theta^0.85 + n(3) * theta^0.95 ...
        + n(4) * theta^1.1  + n(5) * log(T / Tj));

    % --- Eq. (3): dew-point (vapor) density --------------------------------
    n = a.dewD_N;
    anc.rhoDew_molm3 = rhoj * exp( ...
        n(1) * theta^0.41 + n(2) * theta + n(3) * theta^2.8 + n(4) * theta^6.5);
end
