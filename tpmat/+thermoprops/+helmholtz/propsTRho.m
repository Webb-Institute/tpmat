function props = propsTRho(data, T, rhoMol)
% thermoprops.helmholtz.propsTRho  Properties from (T, molar density) via Helmholtz identities.
%
%   props = thermoprops.helmholtz.propsTRho(data, T, rhoMol)
%
%   Arguments
%     data    – fluid data struct (see thermoprops.fluids.airData)
%     T       – temperature, K
%     rhoMol  – molar density, mol/m^3
%
%   Returns a struct with mass-basis SI fields:
%     T (K), P (Pa), D (kg/m^3), H (J/kg), S (J/(kg*K)), U (J/kg), C (J/(kg*K))
%
%   Identities (standard multiparameter-Helmholtz property relations; for Air
%   they are Eqs. (27)-(33) of Lemmon, Jacobsen, Penoncello & Friend (2000),
%   J. Phys. Chem. Ref. Data 29(3)):
%     p      = rho*R*T*(1 + delta*ar_d)                              Eq. (27)
%     u/(RT) = tau*(a0_t + ar_t)                                     Eq. (28)
%     h/(RT) = tau*(a0_t + ar_t) + delta*ar_d + 1                    Eq. (29)
%     s/R    = tau*(a0_t + ar_t) - a0 - ar                           Eq. (30)
%     cv/R   = -tau^2*(a0_tt + ar_tt)                                Eq. (32)
%     cp/R   = cv/R + (1 + delta*ar_d - delta*tau*ar_dt)^2
%                     / (1 + 2*delta*ar_d + delta^2*ar_dd)           Eq. (33)
%
%   The reducing parameters are data.T_reducing_K and data.rho_reducing_molm3
%   (for Air, the maxcondentherm point).  R is the publication's own gas
%   constant; M its molar mass — kept exactly as published so results
%   reproduce the paper and the pinned CoolProp backend.
%
%   See also thermoprops.helmholtz.densityTP, thermoprops.fluids.Air

    R = data.R_JmolK;       % J/(mol*K)
    M = data.M_kgmol;       % kg/mol

    delta = rhoMol / data.rho_reducing_molm3;
    tau   = data.T_reducing_K / T;

    [a0, a0_t, a0_tt] = thermoprops.helmholtz.alpha0Derivs(data, delta, tau);
    [ar, ar_d, ar_dd, ar_t, ar_tt, ar_dt] = ...
        thermoprops.helmholtz.alphaRDerivs(data, delta, tau);

    RT = R * T;

    p_Pa      = rhoMol * RT * (1 + delta * ar_d);                       % Eq. (27)
    u_Jmol    = RT * tau * (a0_t + ar_t);                               % Eq. (28)
    h_Jmol    = RT * (tau * (a0_t + ar_t) + delta * ar_d + 1);          % Eq. (29)
    s_JmolK   = R * (tau * (a0_t + ar_t) - a0 - ar);                    % Eq. (30)
    cv_JmolK  = -R * tau^2 * (a0_tt + ar_tt);                           % Eq. (32)
    cp_JmolK  = cv_JmolK + R * (1 + delta * ar_d - delta * tau * ar_dt)^2 ...
                / (1 + 2 * delta * ar_d + delta^2 * ar_dd);             % Eq. (33)

    % Optional reference-state datum shift (constant energy/entropy origin
    % change; see the fluid data file for the recorded convention).  Shifting
    % the enthalpy datum shifts the internal-energy datum by the same constant.
    if isfield(data, "datumShift")
        h_Jmol  = h_Jmol  + data.datumShift.deltaH_Jmol;
        u_Jmol  = u_Jmol  + data.datumShift.deltaH_Jmol;
        s_JmolK = s_JmolK + data.datumShift.deltaS_JmolK;
    end

    props.T = T;
    props.P = p_Pa;
    props.D = rhoMol * M;        % kg/m^3
    props.H = h_Jmol  / M;       % J/kg
    props.S = s_JmolK / M;       % J/(kg*K)
    props.U = u_Jmol  / M;       % J/kg
    props.C = cp_JmolK / M;      % J/(kg*K)
end
