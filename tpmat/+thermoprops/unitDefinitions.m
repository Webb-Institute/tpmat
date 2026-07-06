function defs = unitDefinitions(varargin)
% thermoprops.unitDefinitions  Single authoritative source for property key
%   aliases and SI/USCS conversion factors.
%
%   defs = thermoprops.unitDefinitions()
%       Built once per MATLAB session and cached in a persistent variable
%       (TASK-044 O2), mirroring the thermoprops.getConfig pattern; subsequent
%       calls return the cached struct unchanged.
%
%   thermoprops.unitDefinitions("clearCache")
%       Internal sentinel: clears the persistent cache so the next ordinary
%       call rebuilds defs from scratch.  Test hygiene only; not part of the
%       public API.
%
%   Returns a struct with the following fields:
%
%     allAliases  – (1×N string) every accepted key string in uppercase,
%                   both short and long forms.  Used by validateQuery.
%
%     canonical   – struct; field name = uppercase alias, value = canonical
%                   key string (uppercase).  Use dynamic field access:
%                     canonKey = defs.canonical.(upper(userKey))
%
%     toSI        – struct; field name = canonical key (uppercase), value =
%                   scalar double such that:
%                     value_SI = value_USCS * defs.toSI.(canonKey)
%                   In SI mode the factor equals 1.0 for all keys.
%
%     siUnit      – struct; field name = canonical key, value = SI unit string.
%     uscsUnit    – struct; field name = canonical key, value = USCS unit string.
%
%   Approved Release 0.1 keys and conversion factors
%   -------------------------------------------------
%   All factors are sourced from NIST SP 811 (2008), Table B.9.
%
%   Key      Canonical  SI unit          USCS unit           Factor (USCS→SI)
%   -------  ---------  ---------------  ------------------  ----------------
%   T        T          K                degR                5/9  (exact)
%   P        P          Pa               psia                6894.757
%   D/DMASS  D          kg/m^3           lbm/ft^3            16.01846
%   H/HMASS  H          J/kg             Btu/lbm             2326.000  (exact)
%   S/SMASS  S          J/(kg*K)         Btu/(lbm*degR)      4186.800
%   U/UMASS  U          J/kg             Btu/lbm             2326.000  (exact)
%   C/CPMASS C          J/(kg*K)         Btu/(lbm*degR)      4186.800
%   Q        Q          1 (dimensionless) 1 (dimensionless)  1.000
%
%   Temperature note
%   ----------------
%   USCS temperature is absolute Rankine (degR), not degrees Fahrenheit.
%   The conversion is a pure linear ratio: T_K = T_degR * (5/9).
%   No additive offset is applied.  This is correct because the IAPWS-IF97
%   model and all internal SI calculations use Kelvin measured from absolute
%   zero, and Rankine is also measured from absolute zero.
%
%   Entropy/specific-heat note
%   --------------------------
%   The USCS denominator for S and C is degR (not °F).  The degR↔K ratio
%   (5/9) that appears in the denominator combines with the Btu↔J numerator
%   (2326 J kg^-1 per Btu lbm^-1) to give 4186.8 J kg^-1 K^-1 per
%   Btu lbm^-1 degR^-1, consistent with NIST SP 811 Table B.9.
%
%   Sources
%   -------
%   - NIST SP 811 (2008), Table B.9:
%       1 psi               = 6.894 757 × 10^3 Pa
%       1 lb/ft^3           = 1.601 846 × 10^1 kg/m^3
%       1 Btu_IT/lb_m       = 2.326 × 10^3 J/kg
%       1 Btu_IT/(lb_m·°R)  = 4.186 8 × 10^3 J/(kg·K)
%   - BIPM SI Brochure (9th ed.): 1 °R = (5/9) K (exact, by definition)
%
%   See also thermoprops.convertInputsToSI, thermoprops.convertOutputFromSI,
%            thermoprops.validateQuery

    persistent cachedDefs;

    % Internal cache-clear sentinel (test hygiene; mirrors thermoprops.getConfig).
    if nargin > 0 && strcmp(varargin{1}, "clearCache")
        cachedDefs = [];
        defs = [];
        return
    end

    % Return the cached value if defs have already been built this session.
    if ~isempty(cachedDefs)
        defs = cachedDefs;
        return
    end

    % -------------------------------------------------------------------------
    % Accepted aliases in uppercase (authoritative list for validateQuery)
    % -------------------------------------------------------------------------
    defs.allAliases = [ ...
        "T", ...
        "P", ...
        "D",     "DMASS", ...
        "H",     "HMASS", ...
        "S",     "SMASS", ...
        "U",     "UMASS", ...
        "C",     "CPMASS", ...
        "Q" ...
    ];

    % -------------------------------------------------------------------------
    % Alias → canonical key mapping (dynamic field access via upper(userKey))
    % -------------------------------------------------------------------------
    c = struct();
    c.T     = "T";
    c.P     = "P";
    c.D     = "D";   c.DMASS  = "D";
    c.H     = "H";   c.HMASS  = "H";
    c.S     = "S";   c.SMASS  = "S";
    c.U     = "U";   c.UMASS  = "U";
    c.C     = "C";   c.CPMASS = "C";
    c.Q     = "Q";
    defs.canonical = c;

    % -------------------------------------------------------------------------
    % USCS → SI conversion factors: value_SI = value_USCS * factor
    % Source: NIST SP 811 (2008), Table B.9; BIPM SI Brochure (9th ed.)
    % -------------------------------------------------------------------------
    t = struct();
    t.T = 5/9;          % K = degR * (5/9); exact by definition
    t.P = 6894.757;     % Pa = psia * 6894.757  [NIST SP 811: 6.894 757e3]
    t.D = 16.01846;     % kg/m^3 = (lbm/ft^3) * 16.01846  [NIST: 1.601 846e1]
    t.H = 2326.0;       % J/kg = (Btu/lbm) * 2326  [NIST: 2.326e3, exact IT]
    t.S = 4186.8;       % J/(kg*K) = (Btu/(lbm*degR)) * 4186.8  [NIST: 4.186 8e3]
    t.U = 2326.0;       % J/kg = (Btu/lbm) * 2326  (same basis as H)
    t.C = 4186.8;       % J/(kg*K) = (Btu/(lbm*degR)) * 4186.8  (same basis as S)
    t.Q = 1.0;          % dimensionless; no conversion
    defs.toSI = t;

    % -------------------------------------------------------------------------
    % Unit labels (informational; not used in conversion arithmetic)
    % -------------------------------------------------------------------------
    si = struct();
    si.T = "K";
    si.P = "Pa";
    si.D = "kg/m^3";
    si.H = "J/kg";
    si.S = "J/(kg*K)";
    si.U = "J/kg";
    si.C = "J/(kg*K)";
    si.Q = "1";
    defs.siUnit = si;

    uscs = struct();
    uscs.T = "degR";
    uscs.P = "psia";
    uscs.D = "lbm/ft^3";
    uscs.H = "Btu/lbm";
    uscs.S = "Btu/(lbm*degR)";
    uscs.U = "Btu/lbm";
    uscs.C = "Btu/(lbm*degR)";
    uscs.Q = "1";
    defs.uscsUnit = uscs;

    cachedDefs = defs;
end
