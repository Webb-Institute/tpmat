function anc = satAncillaries(data, T)
% thermoprops.helmholtz.satAncillaries  Saturation ancillary seeds (CoolProp form).
%
%   anc = thermoprops.helmholtz.satAncillaries(data, T)
%
%   Evaluates the pure-fluid saturation ancillary equations stored in
%   data.satAncillary at temperature T (K) and returns a struct:
%     psat_Pa          ancillary saturation pressure
%     rhoLiq_molm3     ancillary saturated-liquid molar density
%     rhoVap_molm3     ancillary saturated-vapor molar density
%
%   These fitted curves are NOT property output.  They only provide the
%   starting estimates and brackets for the EOS-consistent phase-equilibrium
%   (Maxwell) solve in thermoprops.helmholtz.saturationT, and the
%   liquid/vapor branch brackets in thermoprops.helmholtz.densityTPsat.
%
%   Functional forms (data.satAncillary fields; theta = 1 - T/Tc):
%     psat   = pc   * exp( (Tc/T) * sum pS_n_i  * theta^{pS_t_i} )
%     rhoLiq = rhoc * ( 1 + sum rhoL_n_i * theta^{rhoL_t_i} )
%     rhoVap = rhoc * exp( (Tc/T) * sum rhoV_n_i * theta^{rhoV_t_i} )
%   These match the CoolProp pS / rhoLnoexp / rhoV ancillary types used by the
%   multiparameter reference equations (e.g. Span et al. 2000 nitrogen).
%
%   See also thermoprops.helmholtz.saturationT, thermoprops.helmholtz.densityTPsat

    s   = data.satAncillary;
    Tc  = s.Tc_K;
    th  = 1 - T / Tc;
    th  = max(th, 0);        % clamp tiny negative round-off as T -> Tc

    anc.psat_Pa      = s.pc_Pa      * exp((Tc / T) * sumTerms(s.pS_n,  s.pS_t,  th));
    anc.rhoLiq_molm3 = s.rhoc_molm3 * (1 +          sumTerms(s.rhoL_n, s.rhoL_t, th));
    anc.rhoVap_molm3 = s.rhoc_molm3 * exp((Tc / T) * sumTerms(s.rhoV_n, s.rhoV_t, th));
end

function v = sumTerms(n, t, th)
    v = 0.0;
    for i = 1:numel(n)
        v = v + n(i) * th^t(i);
    end
end
