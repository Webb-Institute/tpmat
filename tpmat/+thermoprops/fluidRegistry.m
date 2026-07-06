function registry = fluidRegistry(varargin)
% thermoprops.fluidRegistry  Return the ThermoPropsMAT registered fluid database.
%
%   registry = thermoprops.fluidRegistry()
%       Returns a struct array with one entry per registered fluid.  The
%       registry is built once per MATLAB session and cached in a persistent
%       variable (TASK-044 O1), mirroring the thermoprops.getConfig pattern;
%       subsequent calls return the cached struct array unchanged.
%
%   thermoprops.fluidRegistry("clearCache")
%       Internal sentinel: clears the persistent cache so the next ordinary
%       call rebuilds the registry from scratch.  Test hygiene only; not part
%       of the public API.
%
%   Per-entry fields
%   ----------------
%   aliases           string array   User-facing names accepted at the public boundary.
%                                    Case-insensitive matching is applied by dispatch.
%   aliasesUpper      string array   upper(aliases), precomputed once at registry
%                                    build time (TASK-044 O4) so thermoprops.dispatch
%                                    matches a normalized fluid name directly instead
%                                    of re-calling upper() on every dispatch call.
%   canonicalName     string         Canonical internal fluid identifier.
%   modelIdentifier   string         Label for the native model (e.g. "WaterIF97").
%   modelFunction     function_handle| []
%                                    Handle to the native SI-in/SI-out model function,
%                                    or [] when the model has not yet been implemented.
%   singlePhaseStateFn function_handle| []
%                                    Optional fast single-phase forward evaluator
%                                    @(T_K,P_Pa) -> full SI property struct
%                                    (fields T,P,D,H,S,U,C, plus Q=NaN), used by
%                                    FluidState (TASK-031/032) to resolve all
%                                    properties at a (T,P) state from ONE density
%                                    solve.  Set for the framework fluids (it wraps
%                                    thermoprops.fluids.singlePhaseForward); [] for
%                                    fluids without one (Water/IF97, pseudo-pure
%                                    Air), which fall back to per-property queries.
%   referenceBackend  string         CoolProp backend string used for fixture generation.
%   referenceBasis    string         Human-readable model/standard label.
%   supportedInputPairs  cell        Cell array of {key1,key2} string pairs that the
%                                    model accepts; {} until TASK-004.
%   validityRanges    struct         Struct with fields T_K_min, T_K_max, P_Pa_min,
%                                    P_Pa_max; empty struct until TASK-004.
%   referenceState    struct         Per-fluid reference-state declaration per
%                                    docs/API_AND_UNITS.md §6a.  Fields:
%                                      convention     – short label
%                                      description    – human-readable sentence
%                                      referenceT_K   – K
%                                      referenceP_Pa  – Pa (NaN if phase-specified)
%                                      referencePhase – "liquid"|"vapor"|"triple-point"|"custom"
%                                      assignedH_Jkg  – J/kg
%                                      assignedS_JkgK – J/(kg·K)
%                                      source         – citation/standard identifier
%
%   Architecture note
%   -----------------
%   This registry must NOT assume IF97-style region structure.  Future fluids may
%   use cubic, Helmholtz, or ideal-gas equations with entirely different phase logic.
%   Each modelFunction is a self-contained SI-in/SI-out callable; the dispatch layer
%   does not inspect region internals.
%
%   Adding a fluid requires: a registry entry here, a documented validity range,
%   an approved CoolProp reference fixture, a native model in +thermoprops/+fluids/,
%   and MATLAB tests against the fixed fixtures.
%
%   See also thermoprops.dispatch, docs/API_AND_UNITS.md §6, §6a

    persistent cachedRegistry;

    % Internal cache-clear sentinel (test hygiene; mirrors thermoprops.getConfig).
    if nargin > 0 && strcmp(varargin{1}, "clearCache")
        cachedRegistry = [];
        registry = [];
        return
    end

    % Return the cached value if the registry has already been built this session.
    if ~isempty(cachedRegistry)
        registry = cachedRegistry;
        return
    end

    % -------------------------------------------------------------------------
    % Water – IAPWS-IF97
    % -------------------------------------------------------------------------
    entry.aliases          = ["Water", "H2O"];
    entry.canonicalName    = "Water";
    entry.modelIdentifier  = "WaterIF97";
    entry.modelFunction    = @thermoprops.fluids.WaterIF97;
    entry.singlePhaseStateFn = [];   % WaterIF97 has its own internal path (no fast struct evaluator)
    entry.referenceBackend = "IF97::Water";
    entry.referenceBasis   = "IAPWS Industrial Formulation 1997 (IF97)";

    % Accepted two-input pairs (either key order is handled by the model).
    %   (T,P): single-phase liquid/vapor/supercritical (Regions 1, 2, 3).
    %   (P,Q),(T,Q): saturation line and two-phase mixture over the FULL
    %     saturation line, triple point to critical point (Region 4 + R1/R2
    %     endpoints below 623.15 K, Region 3 phase equilibrium above).
    %   1-D inversions (TASK-006): one anchor (T or P) + one constraint
    %     {D,H,S,U}; any supported output is returned, with automatic two-phase
    %     handoff.  (H,P)->Q (TASK-005) is the quality special case of (P,H).
    %   2-unknown inversions (TASK-006 mod): both inputs in {D,H,S,U}.
    %     (H,U) is accepted but degenerate (near-collinear) -> not unique.
    entry.supportedInputPairs = { ["T","P"], ["P","Q"], ["T","Q"], ...
        ["P","H"], ["P","S"], ["P","U"], ["P","D"], ...
        ["T","D"], ["T","H"], ["T","S"], ["T","U"], ...
        ["H","S"], ["D","H"], ["D","S"], ["D","U"], ["S","U"] };

    % Implemented validity (IF97 basic-equation ranges, R7-97(2012) Sec. 2).
    %   Single phase: 273.15 K <= T <= 1073.15 K, 0 < P <= 100 MPa.
    %   Two-phase via (P,Q)/(T,Q): the full saturation line, 273.16 K <= Tsat
    %   <= Tc (647.096 K), 611.657 Pa <= Psat <= 22.064 MPa.  Saturated
    %   endpoints below 623.15 K use Regions 1/2; above, the Region 3 phase
    %   equilibrium.  The immediate near-critical point may be unresolved.
    vr.T_K_min  = 273.15;
    vr.T_K_max  = 1073.15;
    vr.P_Pa_min = 0;        % exclusive lower bound; P must be > 0
    vr.P_Pa_max = 100e6;
    entry.validityRanges = vr;

    % Reference state per docs/API_AND_UNITS.md §6a.
    % Source: IAPWS Release on IF97, Table 1.
    % Matches CoolProp "IF97::Water" reference state exactly (no offset required).
    rs.convention    = "IAPWS-IF97";
    rs.description   = "H = 0 and S = 0 assigned at the triple point of water";
    rs.referenceT_K  = 273.16;
    rs.referenceP_Pa = 611.657;
    rs.referencePhase  = "triple-point";
    rs.assignedH_Jkg   = 0.0;
    rs.assignedS_JkgK  = 0.0;
    rs.source = "IAPWS Release on the IAPWS Industrial Formulation 1997 " + ...
                "for the Thermodynamic Properties of Water and Steam (IF97), Table 1";
    entry.referenceState = rs;

    registry = entry;

    % -------------------------------------------------------------------------
    % Air – Lemmon 2000 pseudo-pure Helmholtz EOS (TASK-009)
    % -------------------------------------------------------------------------
    air.aliases          = ["Air", "R729"];
    air.canonicalName    = "Air";
    air.modelIdentifier  = "AirLemmon2000";
    air.modelFunction    = @thermoprops.fluids.Air;
    air.singlePhaseStateFn = [];   % pseudo-pure Air uses its own forward path (not singlePhaseForward)
    air.referenceBackend = "HEOS::Air";
    air.referenceBasis   = "Lemmon, Jacobsen, Penoncello & Friend (2000), " + ...
        "J. Phys. Chem. Ref. Data 29(3), 331-385 (pseudo-pure Helmholtz EOS)";

    % Single-phase states only.  Air is a pseudo-pure fluid (distinct bubble
    % and dew curves, temperature glide): vapor quality is not defined, so
    % (P,Q)/(T,Q) and Q output are unsupported.
    %   (T,P): forward evaluation (gas, liquid, supercritical).
    %   Anchored 1-D inversions (TASK-011, fluid-agnostic layer): one anchor
    %     (T or P) + one constraint {D,H,S,U}; single-phase only — constraints
    %     resolving inside the bubble/dew wedge raise OutOfRange.
    %   Two-unknown inversions: both inputs in {D,H,S,U}.  (H,U) is accepted
    %     but degenerate (near-collinear) -> not unique.
    air.supportedInputPairs = { ["T","P"], ...
        ["P","H"], ["P","S"], ["P","U"], ["P","D"], ...
        ["T","D"], ["T","H"], ["T","S"], ["T","U"], ...
        ["H","S"], ["D","H"], ["D","S"], ["D","U"], ["S","U"] };

    % Full publication validity range (owner-approved 2026-06-11).
    % Two-phase wedge between the bubble/dew ancillaries and the solid region
    % above the freezing line (Eq. (8)) raise OutOfRange inside this box.
    avr.T_K_min  = 60.0;
    avr.T_K_max  = 2000.0;
    avr.P_Pa_min = 0;        % exclusive lower bound; P must be > 0
    avr.P_Pa_max = 2000e6;
    air.validityRanges = avr;

    % Reference state per docs/API_AND_UNITS.md §6a.  NBP convention — the
    % CoolProp "HEOS::Air" DEFAULT datum (owner decision 3 requires native
    % output and fixtures to agree with no offset): h = 0 and s = 0 for the
    % saturated liquid at the normal boiling point (101.325 kPa,
    % Tnbp = 78.903 K per the Lemmon 2000 "Fixed Points for Air" table).
    % NOTE: this differs from the publication's tabulated h0/s0 fixed-point
    % values; the publication-datum tables are recovered via the recorded
    % datumShift constants in thermoprops.fluids.airData.
    ars.convention    = "NBP";
    ars.description   = "h = 0 and s = 0 assigned to the saturated liquid " + ...
        "at the normal boiling point (101.325 kPa, 78.903 K); CoolProp " + ...
        "HEOS::Air default datum";
    ars.referenceT_K  = 78.903;
    ars.referenceP_Pa = 101325;
    ars.referencePhase  = "liquid";
    ars.assignedH_Jkg   = 0.0;
    ars.assignedS_JkgK  = 0.0;
    ars.source = "CoolProp 7.2.0 HEOS::Air default reference state; NBP " + ...
        "fixed point from Lemmon, Jacobsen, Penoncello & Friend (2000), " + ...
        "J. Phys. Chem. Ref. Data 29(3), 'Fixed Points for Air' table";
    air.referenceState = ars;

    registry(end+1) = air;

    % -------------------------------------------------------------------------
    % Nitrogen – Span et al. 2000 pure-fluid Helmholtz EOS (TASK-012)
    % -------------------------------------------------------------------------
    n2.aliases          = ["Nitrogen", "N2", "R728"];
    n2.canonicalName    = "Nitrogen";
    n2.modelIdentifier  = "NitrogenSpan2000";
    n2.modelFunction    = @thermoprops.fluids.Nitrogen;
    n2.singlePhaseStateFn = @(T,P) thermoprops.fluids.singlePhaseForward(thermoprops.fluids.nitrogenData(), T, P);
    n2.referenceBackend = "HEOS::Nitrogen";
    n2.referenceBasis   = "Span, Lemmon, Jacobsen, Wagner & Yokozeki (2000), " + ...
        "J. Phys. Chem. Ref. Data 29(6), 1361-1433 (pure-fluid Helmholtz EOS)";

    % First full-dome framework fluid: a true saturation line, so vapor quality
    % and two-phase mixtures are supported (unlike pseudo-pure Air).
    %   (T,P): single-phase forward (gas, liquid, supercritical).
    %   (P,Q),(T,Q): saturation line and two-phase mixtures, triple point to
    %     critical point (EOS-consistent Maxwell construction).
    %   Anchored 1-D inversions: one anchor (T or P) + one constraint {D,H,S,U};
    %     any supported output, with automatic two-phase handoff.
    %   Two-unknown inversions: both inputs in {D,H,S,U} (single-phase scope).
    %     (H,U) is accepted but degenerate (near-collinear) -> not unique.
    n2.supportedInputPairs = { ["T","P"], ["P","Q"], ["T","Q"], ...
        ["P","H"], ["P","S"], ["P","U"], ["P","D"], ...
        ["T","D"], ["T","H"], ["T","S"], ["T","U"], ...
        ["H","S"], ["D","H"], ["D","S"], ["D","U"], ["S","U"] };

    % Span-2000 publication validity range.
    nvr.T_K_min  = 63.151;      % triple-point temperature
    nvr.T_K_max  = 2000.0;
    nvr.P_Pa_min = 0;           % exclusive lower bound; P must be > 0
    nvr.P_Pa_max = 2200e6;
    n2.validityRanges = nvr;

    % Reference state per docs/API_AND_UNITS.md §6a.  CoolProp "HEOS::Nitrogen"
    % default datum, encoded verbatim in the ideal-gas lead constants a1,a2
    % (thermoprops.fluids.nitrogenData), so native output and fixtures agree
    % with no offset.
    %
    % IMPORTANT — assignedH_Jkg/assignedS_JkgK here are REPORTED, NOT ASSIGNED:
    % unlike Water (H=S=0 at the triple point) and Air (H=S=0 at the NBP), the
    % Nitrogen EOS does not set H/S to zero at any simple point — the datum is
    % fixed by a1,a2.  The numbers below are the values the model/CoolProp
    % *report* at a recognizable reference state (NBP saturated liquid); they
    % CHARACTERIZE the datum so an investigator can confirm they are on the same
    % datum.  See docs/API_AND_UNITS.md §6a ("reported vs. assigned").  This
    % owner-accepted convention (2026-06-16) applies to the later framework
    % refrigerants too.
    nrs.convention    = "CoolProp-default (Span 2000 ideal-gas reference); " + ...
        "H/S below are REPORTED at the reference state, not assigned";
    nrs.description   = "CoolProp HEOS::Nitrogen default datum, fixed by the " + ...
        "Span-2000 ideal-gas lead constants a1,a2 (no h=0/s=0 point). The " + ...
        "assigned* values are REPORTED (characterizing) values at the " + ...
        "saturated-liquid state at the normal boiling point (77.355 K, " + ...
        "101.325 kPa), not assigned zeros.";
    nrs.referenceT_K  = 77.355;
    nrs.referenceP_Pa = 101325;
    nrs.referencePhase  = "liquid";
    nrs.assignedH_Jkg   = -122018.0;   % REPORTED: CoolProp HEOS::Nitrogen, NBP sat liquid
    nrs.assignedS_JkgK  = 2834.18;     % REPORTED: CoolProp HEOS::Nitrogen, NBP sat liquid
    nrs.source = "CoolProp 7.2.0 HEOS::Nitrogen default reference state; EOS " + ...
        "from Span, Lemmon, Jacobsen, Wagner & Yokozeki (2000), J. Phys. " + ...
        "Chem. Ref. Data 29(6), 1361-1433";
    n2.referenceState = nrs;

    registry(end+1) = n2;

    % -------------------------------------------------------------------------
    % Carbon dioxide – Span & Wagner 1996 pure-fluid Helmholtz EOS (TASK-013)
    % -------------------------------------------------------------------------
    co2.aliases          = ["CarbonDioxide", "CO2", "R744"];
    co2.canonicalName    = "CarbonDioxide";
    co2.modelIdentifier  = "CarbonDioxideSpanWagner1996";
    co2.modelFunction    = @thermoprops.fluids.CarbonDioxide;
    co2.singlePhaseStateFn = @(T,P) thermoprops.fluids.singlePhaseForward(thermoprops.fluids.co2Data(), T, P);
    co2.referenceBackend = "HEOS::CarbonDioxide";
    co2.referenceBasis   = "Span & Wagner (1996), J. Phys. Chem. Ref. Data " + ...
        "25(6), 1509-1596 (pure-fluid Helmholtz EOS; nonanalytic " + ...
        "critical-region terms omitted, see near-critical exclusion band)";

    % Full-dome framework fluid: true saturation line, vapor quality and
    % two-phase mixtures supported.  Same pair set as Nitrogen.
    %   (T,P): single-phase forward (gas, liquid, supercritical).
    %   (P,Q),(T,Q): saturation line and two-phase mixtures, triple point up to
    %     the near-critical band.
    %   Anchored 1-D inversions: one anchor (T or P) + one constraint {D,H,S,U};
    %     any supported output, with automatic two-phase handoff (P-anchor).
    %   Two-unknown inversions: both inputs in {D,H,S,U} (single-phase scope).
    %     (H,U) is accepted but degenerate (near-collinear) -> not unique.
    co2.supportedInputPairs = { ["T","P"], ["P","Q"], ["T","Q"], ...
        ["P","H"], ["P","S"], ["P","U"], ["P","D"], ...
        ["T","D"], ["T","H"], ["T","S"], ["T","U"], ...
        ["H","S"], ["D","H"], ["D","S"], ["D","U"], ["S","U"] };

    % Span-Wagner / CoolProp validity range.  A near-critical exclusion band
    % (296-316 K and 6.6-10.0 MPa) raises OutOfRange because the omitted
    % nonanalytic terms exceed the 1% envelope there (cp); see co2Data.m.
    cvr.T_K_min  = 216.592;     % triple-point temperature
    cvr.T_K_max  = 2000.0;
    cvr.P_Pa_min = 0;           % exclusive lower bound; P must be > 0
    cvr.P_Pa_max = 800e6;
    co2.validityRanges = cvr;

    % Reference state per docs/API_AND_UNITS.md §6a.  IIR convention: this is a
    % genuine ASSIGNED datum (unlike Nitrogen's reported values) -- the IIR
    % reference assigns h = 200 kJ/kg and s = 1 kJ/(kg*K) to the saturated
    % liquid at 273.15 K.  The CoolProp "HEOS::CarbonDioxide" default datum is
    % IIR, folded into the ideal-gas lead constants a1,a2 in co2Data, so native
    % output and fixtures agree with no offset.
    crs.convention    = "IIR";
    crs.description   = "h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the " + ...
        "saturated liquid at 273.15 K (IIR reference); CoolProp " + ...
        "HEOS::CarbonDioxide default datum";
    crs.referenceT_K  = 273.15;
    crs.referenceP_Pa = NaN;            % saturation pressure at 273.15 K
    crs.referencePhase  = "liquid";
    crs.assignedH_Jkg   = 200000.0;     % IIR
    crs.assignedS_JkgK  = 1000.0;       % IIR
    crs.source = "CoolProp 7.2.0 HEOS::CarbonDioxide default (IIR) reference " + ...
        "state; EOS from Span & Wagner (1996), J. Phys. Chem. Ref. Data " + ...
        "25(6), 1509-1596";
    co2.referenceState = crs;

    registry(end+1) = co2;

    % -------------------------------------------------------------------------
    % Ammonia – Gao et al. 2020 pure-fluid Helmholtz EOS (TASK-014)
    % -------------------------------------------------------------------------
    nh3.aliases          = ["Ammonia", "NH3", "R717"];
    nh3.canonicalName    = "Ammonia";
    nh3.modelIdentifier  = "AmmoniaGao2020";
    nh3.modelFunction    = @thermoprops.fluids.Ammonia;
    nh3.singlePhaseStateFn = @(T,P) thermoprops.fluids.singlePhaseForward(thermoprops.fluids.ammoniaData(), T, P);
    nh3.referenceBackend = "HEOS::Ammonia";
    nh3.referenceBasis   = "Gao, Wu, Bell, Harvey & Lemmon (2020), J. Phys. " + ...
        "Chem. Ref. Data (BibTeX Gao-JPCRD-2020; pure-fluid Helmholtz EOS, " + ...
        "first user of the GaoB residual term family — TASK-020)";

    % Full-dome framework fluid: true saturation line, vapor quality and
    % two-phase mixtures supported.  Same pair set as Nitrogen/CO2.  The Gao
    % EOS is complete in the engine (power+exp, Gaussian, AND GaoB), so there is
    % no omitted-term exclusion band.
    %   (T,P): single-phase forward (gas, liquid, supercritical).
    %   (P,Q),(T,Q): saturation line and two-phase mixtures, triple point to
    %     critical point.
    %   Anchored 1-D inversions: one anchor (T or P) + one constraint {D,H,S,U};
    %     any supported output, with automatic two-phase handoff (P-anchor).
    %   Two-unknown inversions: both inputs in {D,H,S,U} (single-phase scope).
    %     (H,U) is accepted but degenerate (near-collinear) -> not unique.
    nh3.supportedInputPairs = { ["T","P"], ["P","Q"], ["T","Q"], ...
        ["P","H"], ["P","S"], ["P","U"], ["P","D"], ...
        ["T","D"], ["T","H"], ["T","S"], ["T","U"], ...
        ["H","S"], ["D","H"], ["D","S"], ["D","U"], ["S","U"] };

    % Gao-2020 / CoolProp validity range.  No melting line is declared by
    % CoolProp 7.2.0 for ammonia, so no solid-region guard is applied.
    hvr.T_K_min  = 195.495;     % triple-point temperature
    hvr.T_K_max  = 725.0;
    hvr.P_Pa_min = 0;           % exclusive lower bound; P must be > 0
    hvr.P_Pa_max = 1000e6;
    nh3.validityRanges = hvr;

    % Reference state per docs/API_AND_UNITS.md §6a.  CoolProp "HEOS::Ammonia"
    % default datum, encoded verbatim in the ideal-gas lead constants a1,a2
    % (thermoprops.fluids.ammoniaData), so native output and fixtures agree with
    % no offset.  Like Nitrogen (and unlike CO2's IIR), the Gao ammonia EOS does
    % NOT assign h=0/s=0 or the IIR values at any simple point — the datum is
    % abstract.  assignedH_Jkg/assignedS_JkgK below are therefore REPORTED
    % (characterizing) values at the saturated-liquid state at 273.15 K, not
    % assigned zeros (see §6a "reported vs. assigned").
    hrs.convention    = "CoolProp-default (Gao 2020 ideal-gas reference); " + ...
        "H/S below are REPORTED at the reference state, not assigned";
    hrs.description   = "CoolProp HEOS::Ammonia default datum, fixed by the " + ...
        "Gao-2020 ideal-gas lead constants a1,a2 (no h=0/s=0 point; not IIR). " + ...
        "The assigned* values are REPORTED (characterizing) values at the " + ...
        "saturated-liquid state at 273.15 K, not assigned zeros.";
    hrs.referenceT_K  = 273.15;
    hrs.referenceP_Pa = NaN;            % saturation pressure at 273.15 K
    hrs.referencePhase  = "liquid";
    hrs.assignedH_Jkg   = 345674.939;   % REPORTED: CoolProp HEOS::Ammonia, 273.15 K sat liquid
    hrs.assignedS_JkgK  = 1483.4915;    % REPORTED: CoolProp HEOS::Ammonia, 273.15 K sat liquid
    hrs.source = "CoolProp 7.2.0 HEOS::Ammonia default reference state; EOS " + ...
        "from Gao, Wu, Bell, Harvey & Lemmon (2020), J. Phys. Chem. Ref. Data " + ...
        "(BibTeX Gao-JPCRD-2020)";
    nh3.referenceState = hrs;

    registry(end+1) = nh3;

    % -------------------------------------------------------------------------
    % Propane – Lemmon, McLinden & Wagner 2009 pure-fluid Helmholtz EOS (TASK-015)
    % -------------------------------------------------------------------------
    c3.aliases          = ["Propane", "R290", "C3H8"];
    c3.canonicalName    = "Propane";
    c3.modelIdentifier  = "PropaneLemmon2009";
    c3.modelFunction    = @thermoprops.fluids.Propane;
    c3.singlePhaseStateFn = @(T,P) thermoprops.fluids.singlePhaseForward(thermoprops.fluids.propaneData(), T, P);
    c3.referenceBackend = "HEOS::n-Propane";
    c3.referenceBasis   = "Lemmon, McLinden & Wagner (2009), J. Chem. Eng. " + ...
        "Data 54(12), 3141-3180 (pure-fluid Helmholtz EOS; power+Gaussian " + ...
        "residual only, complete in the engine — no omitted terms)";

    % Full-dome framework fluid: true saturation line, vapor quality and
    % two-phase mixtures supported.  Same pair set as Nitrogen/CO2/Ammonia.
    %   (T,P): single-phase forward (gas, liquid, supercritical).
    %   (P,Q),(T,Q): saturation line and two-phase mixtures, triple point to
    %     critical point.
    %   Anchored 1-D inversions: one anchor (T or P) + one constraint {D,H,S,U};
    %     any supported output, with automatic two-phase handoff (P-anchor).
    %   Two-unknown inversions: both inputs in {D,H,S,U} (single-phase scope).
    %     (H,U) is accepted but degenerate (near-collinear) -> not unique.
    c3.supportedInputPairs = { ["T","P"], ["P","Q"], ["T","Q"], ...
        ["P","H"], ["P","S"], ["P","U"], ["P","D"], ...
        ["T","D"], ["T","H"], ["T","S"], ["T","U"], ...
        ["H","S"], ["D","H"], ["D","S"], ["D","U"], ["S","U"] };

    % Lemmon-2009 / CoolProp validity range.  No melting line is declared by
    % CoolProp 7.2.0 for propane, so no solid-region guard is applied.
    pvr.T_K_min  = 85.525;      % triple-point temperature
    pvr.T_K_max  = 650.0;
    pvr.P_Pa_min = 0;           % exclusive lower bound; P must be > 0
    pvr.P_Pa_max = 1000e6;
    c3.validityRanges = pvr;

    % Reference state per docs/API_AND_UNITS.md §6a.  IIR convention: this is a
    % genuine ASSIGNED datum (like CO2, unlike Nitrogen/Ammonia's reported
    % values) -- the IIR reference assigns h = 200 kJ/kg and s = 1 kJ/(kg*K) to
    % the saturated liquid at 273.15 K.  The CoolProp "HEOS::n-Propane" default
    % datum is IIR, folded into the ideal-gas lead constants a1,a2 in
    % propaneData, so native output and fixtures agree with no offset.
    prs.convention    = "IIR";
    prs.description   = "h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the " + ...
        "saturated liquid at 273.15 K (IIR reference); CoolProp " + ...
        "HEOS::n-Propane default datum";
    prs.referenceT_K  = 273.15;
    prs.referenceP_Pa = NaN;            % saturation pressure at 273.15 K
    prs.referencePhase  = "liquid";
    prs.assignedH_Jkg   = 200000.0;     % IIR
    prs.assignedS_JkgK  = 1000.0;       % IIR
    prs.source = "CoolProp 7.2.0 HEOS::n-Propane default (IIR) reference " + ...
        "state; EOS from Lemmon, McLinden & Wagner (2009), J. Chem. Eng. " + ...
        "Data 54(12), 3141-3180";
    c3.referenceState = prs;

    registry(end+1) = c3;

    % -------------------------------------------------------------------------
    % Isobutane – Bucker & Wagner 2006 pure-fluid Helmholtz EOS (TASK-016)
    % -------------------------------------------------------------------------
    ib.aliases          = ["Isobutane", "R600a", "IsoButane"];
    ib.canonicalName    = "Isobutane";
    ib.modelIdentifier  = "IsobutaneBuckerWagner2006";
    ib.modelFunction    = @thermoprops.fluids.Isobutane;
    ib.singlePhaseStateFn = @(T,P) thermoprops.fluids.singlePhaseForward(thermoprops.fluids.isobutaneData(), T, P);
    ib.referenceBackend = "HEOS::IsoButane";
    ib.referenceBasis   = "Bucker & Wagner (2006), J. Phys. Chem. Ref. " + ...
        "Data 35(2), 929-1019 (pure-fluid Helmholtz EOS; power+Gaussian " + ...
        "residual only, complete in the engine — no omitted terms)";

    % Full-dome framework fluid: true saturation line, vapor quality and
    % two-phase mixtures supported.  Same pair set as the other framework fluids.
    %   (T,P): single-phase forward (gas, liquid, supercritical).
    %   (P,Q),(T,Q): saturation line and two-phase mixtures, triple point to
    %     critical point.
    %   Anchored 1-D inversions: one anchor (T or P) + one constraint {D,H,S,U};
    %     any supported output, with automatic two-phase handoff (P-anchor).
    %   Two-unknown inversions: both inputs in {D,H,S,U} (single-phase scope).
    %     (H,U) is accepted but degenerate (near-collinear) -> not unique.
    ib.supportedInputPairs = { ["T","P"], ["P","Q"], ["T","Q"], ...
        ["P","H"], ["P","S"], ["P","U"], ["P","D"], ...
        ["T","D"], ["T","H"], ["T","S"], ["T","U"], ...
        ["H","S"], ["D","H"], ["D","S"], ["D","U"], ["S","U"] };

    % Bucker-Wagner 2006 / CoolProp validity range.  No melting line is declared
    % by CoolProp 7.2.0 for isobutane, so no solid-region guard is applied.
    % Note the upper pressure limit (35 MPa) is well below the other framework
    % fluids' caps.
    ivr.T_K_min  = 113.73;      % triple-point temperature
    ivr.T_K_max  = 575.0;
    ivr.P_Pa_min = 0;           % exclusive lower bound; P must be > 0
    ivr.P_Pa_max = 35e6;
    ib.validityRanges = ivr;

    % Reference state per docs/API_AND_UNITS.md §6a.  IIR convention: this is a
    % genuine ASSIGNED datum (like CO2/Propane, unlike Nitrogen/Ammonia's
    % reported values) -- the IIR reference assigns h = 200 kJ/kg and
    % s = 1 kJ/(kg*K) to the saturated liquid at 273.15 K.  The CoolProp
    % "HEOS::IsoButane" default datum is IIR, carried by an
    % IdealGasHelmholtzEnthalpyEntropyOffset term folded into the ideal-gas lead
    % constants a1,a2 in isobutaneData, so native output and fixtures agree with
    % no offset.
    irs.convention    = "IIR";
    irs.description   = "h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the " + ...
        "saturated liquid at 273.15 K (IIR reference); CoolProp " + ...
        "HEOS::IsoButane default datum";
    irs.referenceT_K  = 273.15;
    irs.referenceP_Pa = NaN;            % saturation pressure at 273.15 K
    irs.referencePhase  = "liquid";
    irs.assignedH_Jkg   = 200000.0;     % IIR
    irs.assignedS_JkgK  = 1000.0;       % IIR
    irs.source = "CoolProp 7.2.0 HEOS::IsoButane default (IIR) reference " + ...
        "state; EOS from Bucker & Wagner (2006), J. Phys. Chem. Ref. " + ...
        "Data 35(2), 929-1019";
    ib.referenceState = irs;

    registry(end+1) = ib;

    % -------------------------------------------------------------------------
    % R134a – Tillner-Roth & Baehr 1994 pure-fluid Helmholtz EOS (TASK-017)
    % -------------------------------------------------------------------------
    r134a.aliases          = ["R134a", "HFC134a"];
    r134a.canonicalName    = "R134a";
    r134a.modelIdentifier  = "R134aTillnerRoth1994";
    r134a.modelFunction    = @thermoprops.fluids.R134a;
    r134a.singlePhaseStateFn = @(T,P) thermoprops.fluids.singlePhaseForward(thermoprops.fluids.r134aData(), T, P);
    r134a.referenceBackend = "HEOS::R134a";
    r134a.referenceBasis   = "Tillner-Roth & Baehr (1994), J. Phys. Chem. Ref. " + ...
        "Data 23(5), 657-729 (pure-fluid Helmholtz EOS; power/exponential " + ...
        "residual only, complete in the engine — no omitted terms)";

    % Full-dome framework fluid: true saturation line, vapor quality and
    % two-phase mixtures supported.  Same pair set as the other framework fluids.
    %   (T,P): single-phase forward (gas, liquid, supercritical).
    %   (P,Q),(T,Q): saturation line and two-phase mixtures, triple point up to
    %     an operational near-critical cap (Tsat <= 373.8 K).  The native Maxwell
    %     construction collapses ~0.3 K below the true critical for this
    %     offset-reducing EOS, so the dome guard is set conservatively (see
    %     r134aData.m data.Tc_K and docs/API_AND_UNITS.md §4m); the thin
    %     near-critical sliver above raises OutOfRange.
    %   Anchored 1-D inversions: one anchor (T or P) + one constraint {D,H,S,U};
    %     any supported output, with automatic two-phase handoff (P-anchor).
    %   Two-unknown inversions: both inputs in {D,H,S,U} (single-phase scope).
    %     (H,U) is accepted but degenerate (near-collinear) -> not unique.
    r134a.supportedInputPairs = { ["T","P"], ["P","Q"], ["T","Q"], ...
        ["P","H"], ["P","S"], ["P","U"], ["P","D"], ...
        ["T","D"], ["T","H"], ["T","S"], ["T","U"], ...
        ["H","S"], ["D","H"], ["D","S"], ["D","U"], ["S","U"] };

    % Tillner-Roth-Baehr 1994 / CoolProp validity range.  No melting line is
    % declared by CoolProp 7.2.0 for R134a, so no solid-region guard is applied.
    % Note the upper pressure limit (70 MPa) and temperature cap (455 K) are the
    % published formulation limits.
    rvr.T_K_min  = 169.85;      % triple-point temperature
    rvr.T_K_max  = 455.0;
    rvr.P_Pa_min = 0;           % exclusive lower bound; P must be > 0
    rvr.P_Pa_max = 70e6;
    r134a.validityRanges = rvr;

    % Reference state per docs/API_AND_UNITS.md §6a.  IIR convention: this is a
    % genuine ASSIGNED datum (like CO2/Propane/Isobutane, unlike Nitrogen/
    % Ammonia's reported values) -- the IIR reference assigns h = 200 kJ/kg and
    % s = 1 kJ/(kg*K) to the saturated liquid at 273.15 K.  The CoolProp
    % "HEOS::R134a" default datum is IIR, carried directly by the ideal-gas lead
    % constants a1,a2 in r134aData (no separate EnthalpyEntropyOffset term), so
    % native output and fixtures agree with no offset.
    r1rs.convention    = "IIR";
    r1rs.description   = "h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the " + ...
        "saturated liquid at 273.15 K (IIR reference); CoolProp " + ...
        "HEOS::R134a default datum";
    r1rs.referenceT_K  = 273.15;
    r1rs.referenceP_Pa = NaN;            % saturation pressure at 273.15 K
    r1rs.referencePhase  = "liquid";
    r1rs.assignedH_Jkg   = 200000.0;     % IIR
    r1rs.assignedS_JkgK  = 1000.0;       % IIR
    r1rs.source = "CoolProp 7.2.0 HEOS::R134a default (IIR) reference " + ...
        "state; EOS from Tillner-Roth & Baehr (1994), J. Phys. Chem. Ref. " + ...
        "Data 23(5), 657-729";
    r134a.referenceState = r1rs;

    registry(end+1) = r134a;

    % -------------------------------------------------------------------------
    % R32 – Tillner-Roth & Yokozeki 1997 pure-fluid Helmholtz EOS (TASK-018)
    % -------------------------------------------------------------------------
    r32.aliases          = ["R32", "HFC32"];
    r32.canonicalName    = "R32";
    r32.modelIdentifier  = "R32TillnerRothYokozeki1997";
    r32.modelFunction    = @thermoprops.fluids.R32;
    r32.singlePhaseStateFn = @(T,P) thermoprops.fluids.singlePhaseForward(thermoprops.fluids.r32Data(), T, P);
    r32.referenceBackend = "HEOS::R32";
    r32.referenceBasis   = "Tillner-Roth & Yokozeki (1997), J. Phys. Chem. Ref. " + ...
        "Data 26(6), 1273-1328 (pure-fluid Helmholtz EOS; power/exponential " + ...
        "residual only, complete in the engine — no omitted terms)";

    % Full-dome framework fluid: true saturation line, vapor quality and
    % two-phase mixtures supported.  Same pair set as the other framework fluids.
    %   (T,P): single-phase forward (gas, liquid, supercritical).
    %   (P,Q),(T,Q): saturation line and two-phase mixtures, triple point to the
    %     critical point.  The EOS reduces on the critical point itself (unlike
    %     R134a's offset-reducing EOS), so the native Maxwell construction reaches
    %     the true critical; only the immediate near-critical region (merged
    %     density roots) and states at/above Tc raise OutOfRange.
    %   Anchored 1-D inversions: one anchor (T or P) + one constraint {D,H,S,U};
    %     any supported output, with automatic two-phase handoff (P-anchor).
    %   Two-unknown inversions: both inputs in {D,H,S,U} (single-phase scope).
    %     (H,U) is accepted but degenerate (near-collinear) -> not unique.
    r32.supportedInputPairs = { ["T","P"], ["P","Q"], ["T","Q"], ...
        ["P","H"], ["P","S"], ["P","U"], ["P","D"], ...
        ["T","D"], ["T","H"], ["T","S"], ["T","U"], ...
        ["H","S"], ["D","H"], ["D","S"], ["D","U"], ["S","U"] };

    % Tillner-Roth-Yokozeki 1997 / CoolProp validity range.  No melting line is
    % declared by CoolProp 7.2.0 for R32, so no solid-region guard is applied.
    % The upper pressure limit (70 MPa) and temperature cap (435 K) are the
    % published formulation limits.
    r32vr.T_K_min  = 136.34;      % triple-point temperature
    r32vr.T_K_max  = 435.0;
    r32vr.P_Pa_min = 0;           % exclusive lower bound; P must be > 0
    r32vr.P_Pa_max = 70e6;
    r32.validityRanges = r32vr;

    % Reference state per docs/API_AND_UNITS.md §6a.  IIR convention: this is a
    % genuine ASSIGNED datum (like CO2/Propane/Isobutane/R134a, unlike Nitrogen/
    % Ammonia's reported values) -- the IIR reference assigns h = 200 kJ/kg and
    % s = 1 kJ/(kg*K) to the saturated liquid at 273.15 K.  The CoolProp
    % "HEOS::R32" default datum is IIR, carried directly by the ideal-gas lead
    % constants a1,a2 in r32Data (no separate EnthalpyEntropyOffset term), so
    % native output and fixtures agree with no offset.
    r32rs.convention    = "IIR";
    r32rs.description   = "h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the " + ...
        "saturated liquid at 273.15 K (IIR reference); CoolProp " + ...
        "HEOS::R32 default datum";
    r32rs.referenceT_K  = 273.15;
    r32rs.referenceP_Pa = NaN;            % saturation pressure at 273.15 K
    r32rs.referencePhase  = "liquid";
    r32rs.assignedH_Jkg   = 200000.0;     % IIR
    r32rs.assignedS_JkgK  = 1000.0;       % IIR
    r32rs.source = "CoolProp 7.2.0 HEOS::R32 default (IIR) reference " + ...
        "state; EOS from Tillner-Roth & Yokozeki (1997), J. Phys. Chem. Ref. " + ...
        "Data 26(6), 1273-1328";
    r32.referenceState = r32rs;

    registry(end+1) = r32;

    % -------------------------------------------------------------------------
    % R1234yf – Richter, McLinden & Lemmon 2011 pure-fluid Helmholtz EOS (TASK-019)
    % -------------------------------------------------------------------------
    r1234yf.aliases          = ["R1234yf", "HFO1234yf"];
    r1234yf.canonicalName    = "R1234yf";
    r1234yf.modelIdentifier  = "R1234yfRichterMcLindenLemmon2011";
    r1234yf.modelFunction    = @thermoprops.fluids.R1234yf;
    r1234yf.singlePhaseStateFn = @(T,P) thermoprops.fluids.singlePhaseForward(thermoprops.fluids.r1234yfData(), T, P);
    r1234yf.referenceBackend = "HEOS::R1234yf";
    r1234yf.referenceBasis   = "Richter, McLinden & Lemmon (2011), J. Chem. Eng. " + ...
        "Data 56(7), 3254-3264 (pure-fluid Helmholtz EOS; power/exponential + " + ...
        "Gaussian residual, complete in the engine — no omitted terms)";

    % Full-dome framework fluid: true saturation line, vapor quality and
    % two-phase mixtures supported.  Same pair set as the other framework fluids.
    %   (T,P): single-phase forward (gas, liquid, supercritical).
    %   (P,Q),(T,Q): saturation line and two-phase mixtures, triple point to the
    %     critical point.  The EOS reduces on the critical point itself (like R32,
    %     unlike R134a's offset-reducing EOS), so the native Maxwell construction
    %     reaches the true critical; only the immediate near-critical region
    %     (merged density roots) and states at/above Tc raise OutOfRange.
    %   Anchored 1-D inversions: one anchor (T or P) + one constraint {D,H,S,U};
    %     any supported output, with automatic two-phase handoff (P-anchor).
    %   Two-unknown inversions: both inputs in {D,H,S,U} (single-phase scope).
    %     (H,U) is accepted but degenerate (near-collinear) -> not unique.
    r1234yf.supportedInputPairs = { ["T","P"], ["P","Q"], ["T","Q"], ...
        ["P","H"], ["P","S"], ["P","U"], ["P","D"], ...
        ["T","D"], ["T","H"], ["T","S"], ["T","U"], ...
        ["H","S"], ["D","H"], ["D","S"], ["D","U"], ["S","U"] };

    % Richter-McLinden-Lemmon 2011 / CoolProp validity range.  No melting line is
    % declared by CoolProp 7.2.0 for R1234yf, so no solid-region guard is applied.
    % The upper pressure limit (30 MPa) and temperature cap (410 K) are the
    % published formulation limits.
    r1234yfvr.T_K_min  = 220.0;       % triple-point temperature
    r1234yfvr.T_K_max  = 410.0;
    r1234yfvr.P_Pa_min = 0;           % exclusive lower bound; P must be > 0
    r1234yfvr.P_Pa_max = 30e6;
    r1234yf.validityRanges = r1234yfvr;

    % Reference state per docs/API_AND_UNITS.md §6a.  IIR convention: this is a
    % genuine ASSIGNED datum (like CO2/Propane/Isobutane/R134a/R32, unlike
    % Nitrogen/Ammonia's reported values) -- the IIR reference assigns
    % h = 200 kJ/kg and s = 1 kJ/(kg*K) to the saturated liquid at 273.15 K.  The
    % CoolProp "HEOS::R1234yf" default datum is IIR, carried directly by the
    % ideal-gas lead constants a1,a2 in r1234yfData (no separate
    % EnthalpyEntropyOffset term), so native output and fixtures agree with no
    % offset.
    r1234yfrs.convention    = "IIR";
    r1234yfrs.description   = "h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the " + ...
        "saturated liquid at 273.15 K (IIR reference); CoolProp " + ...
        "HEOS::R1234yf default datum";
    r1234yfrs.referenceT_K  = 273.15;
    r1234yfrs.referenceP_Pa = NaN;            % saturation pressure at 273.15 K
    r1234yfrs.referencePhase  = "liquid";
    r1234yfrs.assignedH_Jkg   = 200000.0;     % IIR
    r1234yfrs.assignedS_JkgK  = 1000.0;       % IIR
    r1234yfrs.source = "CoolProp 7.2.0 HEOS::R1234yf default (IIR) reference " + ...
        "state; EOS from Richter, McLinden & Lemmon (2011), J. Chem. Eng. " + ...
        "Data 56(7), 3254-3264";
    r1234yf.referenceState = r1234yfrs;

    registry(end+1) = r1234yf;

    % -------------------------------------------------------------------------
    % R22 – Kamei, Beyerlein & Jacobsen 1995 pure-fluid Helmholtz EOS (TASK-024)
    % -------------------------------------------------------------------------
    r22.aliases          = ["R22", "HCFC22"];
    r22.canonicalName    = "R22";
    r22.modelIdentifier  = "R22KameiBeyerleinJacobsen1995";
    r22.modelFunction    = @thermoprops.fluids.R22;
    r22.singlePhaseStateFn = @(T,P) thermoprops.fluids.singlePhaseForward(thermoprops.fluids.r22Data(), T, P);
    r22.referenceBackend = "HEOS::R22";
    r22.referenceBasis   = "Kamei, Beyerlein & Jacobsen (1995), Int. J. " + ...
        "Thermophys. 16(5), 1155-1164 (pure-fluid Helmholtz EOS; power/" + ...
        "exponential residual only, complete in the engine — no omitted terms)";

    % Full-dome framework fluid: true saturation line, vapor quality and
    % two-phase mixtures supported.  Same pair set as the other framework fluids.
    %   (T,P): single-phase forward (gas, liquid, supercritical).
    %   (P,Q),(T,Q): saturation line and two-phase mixtures, triple point to the
    %     critical point.  The EOS reduces on the critical point itself (like R32,
    %     unlike R134a's offset-reducing EOS), so the native Maxwell construction
    %     reaches the true critical; only the immediate near-critical region
    %     (merged density roots) and states at/above Tc raise OutOfRange.
    %   Anchored 1-D inversions: one anchor (T or P) + one constraint {D,H,S,U};
    %     any supported output, with automatic two-phase handoff (P-anchor).
    %   Two-unknown inversions: both inputs in {D,H,S,U} (single-phase scope).
    %     (H,U) is accepted but degenerate (near-collinear) -> not unique.
    r22.supportedInputPairs = { ["T","P"], ["P","Q"], ["T","Q"], ...
        ["P","H"], ["P","S"], ["P","U"], ["P","D"], ...
        ["T","D"], ["T","H"], ["T","S"], ["T","U"], ...
        ["H","S"], ["D","H"], ["D","S"], ["D","U"], ["S","U"] };

    % Kamei-Beyerlein-Jacobsen 1995 / CoolProp validity range.  No melting line is
    % declared by CoolProp 7.2.0 for R22, so no solid-region guard is applied.
    % The upper pressure limit (60 MPa) and temperature cap (550 K) are the
    % CoolProp/formulation limits.
    r22vr.T_K_min  = 115.73;      % triple-point temperature
    r22vr.T_K_max  = 550.0;
    r22vr.P_Pa_min = 0;           % exclusive lower bound; P must be > 0
    r22vr.P_Pa_max = 60e6;
    r22.validityRanges = r22vr;

    % Reference state per docs/API_AND_UNITS.md §6a.  IIR convention: this is a
    % genuine ASSIGNED datum (like CO2/Propane/Isobutane/R134a/R32, unlike
    % Nitrogen/Ammonia's reported values) -- the IIR reference assigns
    % h = 200 kJ/kg and s = 1 kJ/(kg*K) to the saturated liquid at 273.15 K.  The
    % CoolProp "HEOS::R22" default datum is IIR, carried by the ideal-gas lead and
    % EnthalpyEntropyOffset constants folded into the net polyN constant/linear
    % terms in r22Data, so native output and fixtures agree with no offset.
    r22rs.convention    = "IIR";
    r22rs.description   = "h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the " + ...
        "saturated liquid at 273.15 K (IIR reference); CoolProp " + ...
        "HEOS::R22 default datum";
    r22rs.referenceT_K  = 273.15;
    r22rs.referenceP_Pa = NaN;            % saturation pressure at 273.15 K
    r22rs.referencePhase  = "liquid";
    r22rs.assignedH_Jkg   = 200000.0;     % IIR
    r22rs.assignedS_JkgK  = 1000.0;       % IIR
    r22rs.source = "CoolProp 7.2.0 HEOS::R22 default (IIR) reference " + ...
        "state; EOS from Kamei, Beyerlein & Jacobsen (1995), Int. J. " + ...
        "Thermophys. 16(5), 1155-1164";
    r22.referenceState = r22rs;

    registry(end+1) = r22;

    % -------------------------------------------------------------------------
    % R12 – Marx, Pruss & Wagner 1992 pure-fluid Helmholtz EOS (TASK-025)
    % -------------------------------------------------------------------------
    r12.aliases          = ["R12", "CFC12"];
    r12.canonicalName    = "R12";
    r12.modelIdentifier  = "R12MarxPrussWagner1992";
    r12.modelFunction    = @thermoprops.fluids.R12;
    r12.singlePhaseStateFn = @(T,P) thermoprops.fluids.singlePhaseForward(thermoprops.fluids.r12Data(), T, P);
    r12.referenceBackend = "HEOS::R12";
    r12.referenceBasis   = "Marx, Pruss & Wagner (1992), VDI Fortschritt-" + ...
        "Berichte, Reihe 19, Nr. 57 (pure-fluid Helmholtz EOS; power/" + ...
        "exponential residual only, complete in the engine — no omitted terms)";

    % Full-dome framework fluid: true saturation line, vapor quality and
    % two-phase mixtures supported.  Same pair set as the other framework fluids.
    %   (T,P): single-phase forward (gas, liquid, supercritical).
    %   (P,Q),(T,Q): saturation line and two-phase mixtures, triple point to the
    %     critical point.  The EOS reduces on the critical point itself (like R32,
    %     unlike R134a's offset-reducing EOS), so the native Maxwell construction
    %     reaches the true critical; only the immediate near-critical region
    %     (merged density roots) and states at/above Tc raise OutOfRange.
    %   Anchored 1-D inversions: one anchor (T or P) + one constraint {D,H,S,U};
    %     any supported output, with automatic two-phase handoff (P-anchor).
    %   Two-unknown inversions: both inputs in {D,H,S,U} (single-phase scope).
    %     (H,U) is accepted but degenerate (near-collinear) -> not unique.
    r12.supportedInputPairs = { ["T","P"], ["P","Q"], ["T","Q"], ...
        ["P","H"], ["P","S"], ["P","U"], ["P","D"], ...
        ["T","D"], ["T","H"], ["T","S"], ["T","U"], ...
        ["H","S"], ["D","H"], ["D","S"], ["D","U"], ["S","U"] };

    % Marx-Pruss-Wagner 1992 / CoolProp validity range.  No melting line is
    % declared by CoolProp 7.2.0 for R12, so no solid-region guard is applied.
    % The upper pressure limit (200 MPa) and temperature cap (525 K) are the
    % CoolProp/formulation limits.
    r12vr.T_K_min  = 116.099;     % triple-point temperature
    r12vr.T_K_max  = 525.0;
    r12vr.P_Pa_min = 0;           % exclusive lower bound; P must be > 0
    r12vr.P_Pa_max = 200e6;
    r12.validityRanges = r12vr;

    % Reference state per docs/API_AND_UNITS.md §6a.  IIR convention: this is a
    % genuine ASSIGNED datum (like CO2/Propane/Isobutane/R134a/R32/R22, unlike
    % Nitrogen/Ammonia's reported values) -- the IIR reference assigns
    % h = 200 kJ/kg and s = 1 kJ/(kg*K) to the saturated liquid at 273.15 K.  The
    % CoolProp "HEOS::R12" default datum is IIR, carried by the ideal-gas lead and
    % EnthalpyEntropyOffset constants folded into the net polyN constant/linear
    % terms in r12Data, so native output and fixtures agree with no offset.
    r12rs.convention    = "IIR";
    r12rs.description   = "h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the " + ...
        "saturated liquid at 273.15 K (IIR reference); CoolProp " + ...
        "HEOS::R12 default datum";
    r12rs.referenceT_K  = 273.15;
    r12rs.referenceP_Pa = NaN;            % saturation pressure at 273.15 K
    r12rs.referencePhase  = "liquid";
    r12rs.assignedH_Jkg   = 200000.0;     % IIR
    r12rs.assignedS_JkgK  = 1000.0;       % IIR
    r12rs.source = "CoolProp 7.2.0 HEOS::R12 default (IIR) reference " + ...
        "state; EOS from Marx, Pruss & Wagner (1992), VDI Fortschritt-" + ...
        "Berichte, Reihe 19, Nr. 57";
    r12.referenceState = r12rs;

    registry(end+1) = r12;

    % -------------------------------------------------------------------------
    % R143a – Lemmon & Jacobsen 2000 pure-fluid Helmholtz EOS (TASK-026)
    % -------------------------------------------------------------------------
    r143a.aliases          = ["R143a", "HFC143a"];
    r143a.canonicalName    = "R143a";
    r143a.modelIdentifier  = "R143aLemmonJacobsen2000";
    r143a.modelFunction    = @thermoprops.fluids.R143a;
    r143a.singlePhaseStateFn = @(T,P) thermoprops.fluids.singlePhaseForward(thermoprops.fluids.r143aData(), T, P);
    r143a.referenceBackend = "HEOS::R143a";
    r143a.referenceBasis   = "Lemmon & Jacobsen (2000), J. Phys. Chem. Ref. " + ...
        "Data 29(4), 521-552 (pure-fluid Helmholtz EOS; power/exponential " + ...
        "residual only, complete in the engine — no omitted terms)";

    % Full-dome framework fluid: true saturation line, vapor quality and
    % two-phase mixtures supported.  Same pair set as the other framework fluids.
    %   (T,P): single-phase forward (gas, liquid, supercritical).
    %   (P,Q),(T,Q): saturation line and two-phase mixtures, triple point to the
    %     critical point.  The EOS reduces on the critical point itself (like R32,
    %     unlike R134a's offset-reducing EOS), so the native Maxwell construction
    %     reaches the true critical; only the immediate near-critical region
    %     (merged density roots) and states at/above Tc raise OutOfRange.
    %   Anchored 1-D inversions: one anchor (T or P) + one constraint {D,H,S,U};
    %     any supported output, with automatic two-phase handoff (P-anchor).
    %   Two-unknown inversions: both inputs in {D,H,S,U} (single-phase scope).
    %     (H,U) is accepted but degenerate (near-collinear) -> not unique.
    r143a.supportedInputPairs = { ["T","P"], ["P","Q"], ["T","Q"], ...
        ["P","H"], ["P","S"], ["P","U"], ["P","D"], ...
        ["T","D"], ["T","H"], ["T","S"], ["T","U"], ...
        ["H","S"], ["D","H"], ["D","S"], ["D","U"], ["S","U"] };

    % Lemmon-Jacobsen 2000 / CoolProp validity range.  No melting line is
    % declared by CoolProp 7.2.0 for R143a, so no solid-region guard is applied.
    % The upper pressure limit (150 MPa) and temperature cap (650 K) are the
    % CoolProp/formulation limits.
    r143avr.T_K_min  = 161.34;    % triple-point temperature
    r143avr.T_K_max  = 650.0;
    r143avr.P_Pa_min = 0;         % exclusive lower bound; P must be > 0
    r143avr.P_Pa_max = 150e6;
    r143a.validityRanges = r143avr;

    % Reference state per docs/API_AND_UNITS.md §6a.  IIR convention: this is a
    % genuine ASSIGNED datum (like CO2/Propane/Isobutane/R134a/R32/R22/R12,
    % unlike Nitrogen/Ammonia's reported values) -- the IIR reference assigns
    % h = 200 kJ/kg and s = 1 kJ/(kg*K) to the saturated liquid at 273.15 K.  The
    % CoolProp "HEOS::R143a" default datum is IIR, carried by the ideal-gas lead
    % and EnthalpyEntropyOffset constants folded into the net polyN constant/
    % linear terms in r143aData, so native output and fixtures agree with no offset.
    r143ars.convention    = "IIR";
    r143ars.description   = "h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the " + ...
        "saturated liquid at 273.15 K (IIR reference); CoolProp " + ...
        "HEOS::R143a default datum";
    r143ars.referenceT_K  = 273.15;
    r143ars.referenceP_Pa = NaN;          % saturation pressure at 273.15 K
    r143ars.referencePhase  = "liquid";
    r143ars.assignedH_Jkg   = 200000.0;   % IIR
    r143ars.assignedS_JkgK  = 1000.0;     % IIR
    r143ars.source = "CoolProp 7.2.0 HEOS::R143a default (IIR) reference " + ...
        "state; EOS from Lemmon & Jacobsen (2000), J. Phys. Chem. Ref. " + ...
        "Data 29(4), 521-552";
    r143a.referenceState = r143ars;

    registry(end+1) = r143a;

    % -------------------------------------------------------------------------
    % R152a – Outcalt & McLinden 1996 pure-fluid Helmholtz EOS (TASK-027)
    % -------------------------------------------------------------------------
    r152a.aliases          = ["R152a", "HFC152a"];
    r152a.canonicalName    = "R152a";
    r152a.modelIdentifier  = "R152aOutcaltMcLinden1996";
    r152a.modelFunction    = @thermoprops.fluids.R152a;
    r152a.singlePhaseStateFn = @(T,P) thermoprops.fluids.singlePhaseForward(thermoprops.fluids.r152aData(), T, P);
    r152a.referenceBackend = "HEOS::R152a";
    r152a.referenceBasis   = "Outcalt & McLinden (1996), J. Phys. Chem. Ref. " + ...
        "Data 25(2), 605-636 (pure-fluid Helmholtz EOS; power/exponential " + ...
        "residual only, complete in the engine — no omitted terms)";

    % Full-dome framework fluid: true saturation line, vapor quality and
    % two-phase mixtures supported.  Same pair set as the other framework fluids.
    %   (T,P): single-phase forward (gas, liquid, supercritical).
    %   (P,Q),(T,Q): saturation line and two-phase mixtures, triple point to the
    %     critical point.  The EOS reduces on the critical point itself (like R32,
    %     unlike R134a's offset-reducing EOS), so the native Maxwell construction
    %     reaches the true critical; only the immediate near-critical region
    %     (merged density roots) and states at/above Tc raise OutOfRange.
    %   Anchored 1-D inversions: one anchor (T or P) + one constraint {D,H,S,U};
    %     any supported output, with automatic two-phase handoff (P-anchor).
    %   Two-unknown inversions: both inputs in {D,H,S,U} (single-phase scope).
    %     (H,U) is accepted but degenerate (near-collinear) -> not unique.
    r152a.supportedInputPairs = { ["T","P"], ["P","Q"], ["T","Q"], ...
        ["P","H"], ["P","S"], ["P","U"], ["P","D"], ...
        ["T","D"], ["T","H"], ["T","S"], ["T","U"], ...
        ["H","S"], ["D","H"], ["D","S"], ["D","U"], ["S","U"] };

    % Outcalt-McLinden 1996 / CoolProp validity range.  No melting line is
    % declared by CoolProp 7.2.0 for R152a, so no solid-region guard is applied.
    % The upper pressure limit (58 MPa) and temperature cap (500 K) are the
    % CoolProp/formulation limits.
    r152avr.T_K_min  = 154.56;    % triple-point temperature
    r152avr.T_K_max  = 500.0;
    r152avr.P_Pa_min = 0;         % exclusive lower bound; P must be > 0
    r152avr.P_Pa_max = 58e6;
    r152a.validityRanges = r152avr;

    % Reference state per docs/API_AND_UNITS.md §6a.  IIR convention: this is a
    % genuine ASSIGNED datum (like CO2/Propane/Isobutane/R134a/R32/R22/R12/R143a,
    % unlike Nitrogen/Ammonia's reported values) -- the IIR reference assigns
    % h = 200 kJ/kg and s = 1 kJ/(kg*K) to the saturated liquid at 273.15 K.  The
    % CoolProp "HEOS::R152a" default datum is IIR, carried by the ideal-gas lead
    % and EnthalpyEntropyOffset constants folded into the net polyN constant/
    % linear terms in r152aData, so native output and fixtures agree with no offset.
    r152ars.convention    = "IIR";
    r152ars.description   = "h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the " + ...
        "saturated liquid at 273.15 K (IIR reference); CoolProp " + ...
        "HEOS::R152a default datum";
    r152ars.referenceT_K  = 273.15;
    r152ars.referenceP_Pa = NaN;          % saturation pressure at 273.15 K
    r152ars.referencePhase  = "liquid";
    r152ars.assignedH_Jkg   = 200000.0;   % IIR
    r152ars.assignedS_JkgK  = 1000.0;     % IIR
    r152ars.source = "CoolProp 7.2.0 HEOS::R152a default (IIR) reference " + ...
        "state; EOS from Outcalt & McLinden (1996), J. Phys. Chem. Ref. " + ...
        "Data 25(2), 605-636";
    r152a.referenceState = r152ars;

    registry(end+1) = r152a;

    % -------------------------------------------------------------------------
    % R1234ze(E) – Thol & Lemmon 2016 pure-fluid Helmholtz EOS (TASK-028)
    % -------------------------------------------------------------------------
    r1234ze.aliases          = ["R1234ze(E)", "R1234zeE", "HFO1234ze(E)"];
    r1234ze.canonicalName    = "R1234ze(E)";
    r1234ze.modelIdentifier  = "R1234zeETholLemmon2016";
    r1234ze.modelFunction    = @thermoprops.fluids.R1234ze;
    r1234ze.singlePhaseStateFn = @(T,P) thermoprops.fluids.singlePhaseForward(thermoprops.fluids.r1234zeData(), T, P);
    r1234ze.referenceBackend = "HEOS::R1234ze(E)";
    r1234ze.referenceBasis   = "Thol & Lemmon (2016), Int. J. Thermophys. 37, 28 " + ...
        "(pure-fluid Helmholtz EOS; power/exponential + Gaussian residual, " + ...
        "complete in the engine — no omitted terms)";

    % Full-dome framework fluid: true saturation line, vapor quality and
    % two-phase mixtures supported.  Same pair set as the other framework fluids.
    %   (T,P): single-phase forward (gas, liquid, supercritical).
    %   (P,Q),(T,Q): saturation line and two-phase mixtures, triple point to the
    %     critical point.  The EOS reduces on the critical point itself (like R32/
    %     R1234yf, unlike R134a's offset-reducing EOS), so the native Maxwell
    %     construction reaches the true critical; only the immediate near-critical
    %     region (merged density roots) and states at/above Tc raise OutOfRange.
    %   Anchored 1-D inversions: one anchor (T or P) + one constraint {D,H,S,U};
    %     any supported output, with automatic two-phase handoff (P-anchor).
    %   Two-unknown inversions: both inputs in {D,H,S,U} (single-phase scope).
    %     (H,U) is accepted but degenerate (near-collinear) -> not unique.
    r1234ze.supportedInputPairs = { ["T","P"], ["P","Q"], ["T","Q"], ...
        ["P","H"], ["P","S"], ["P","U"], ["P","D"], ...
        ["T","D"], ["T","H"], ["T","S"], ["T","U"], ...
        ["H","S"], ["D","H"], ["D","S"], ["D","U"], ["S","U"] };

    % Thol-Lemmon 2016 / CoolProp validity range.  No melting line is declared by
    % CoolProp 7.2.0 for R1234ze(E), so no solid-region guard is applied.  The
    % upper pressure limit (15 MPa) and temperature cap (420 K) are the
    % CoolProp/formulation limits.
    r1234zevr.T_K_min  = 168.62;   % triple-point temperature
    r1234zevr.T_K_max  = 420.0;
    r1234zevr.P_Pa_min = 0;        % exclusive lower bound; P must be > 0
    r1234zevr.P_Pa_max = 15e6;
    r1234ze.validityRanges = r1234zevr;

    % Reference state per docs/API_AND_UNITS.md §6a.  IIR convention: this is a
    % genuine ASSIGNED datum (like CO2/Propane/Isobutane/R134a/R32/R1234yf/R22/R12/
    % R143a/R152a, unlike Nitrogen/Ammonia's reported values) -- the IIR reference
    % assigns h = 200 kJ/kg and s = 1 kJ/(kg*K) to the saturated liquid at
    % 273.15 K.  The CoolProp "HEOS::R1234ze(E)" default datum is IIR, carried by
    % the ideal-gas lead and EnthalpyEntropyOffset constants folded into the net
    % polyN constant/linear terms in r1234zeData, so native output and fixtures
    % agree with no offset.
    r1234zers.convention    = "IIR";
    r1234zers.description   = "h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the " + ...
        "saturated liquid at 273.15 K (IIR reference); CoolProp " + ...
        "HEOS::R1234ze(E) default datum";
    r1234zers.referenceT_K  = 273.15;
    r1234zers.referenceP_Pa = NaN;          % saturation pressure at 273.15 K
    r1234zers.referencePhase  = "liquid";
    r1234zers.assignedH_Jkg   = 200000.0;   % IIR
    r1234zers.assignedS_JkgK  = 1000.0;     % IIR
    r1234zers.source = "CoolProp 7.2.0 HEOS::R1234ze(E) default (IIR) reference " + ...
        "state; EOS from Thol & Lemmon (2016), Int. J. Thermophys. 37, 28";
    r1234ze.referenceState = r1234zers;

    registry(end+1) = r1234ze;

    % -------------------------------------------------------------------------
    % R23 – Penoncello et al. 2003 pure-fluid Helmholtz EOS (TASK-037)
    % -------------------------------------------------------------------------
    r23.aliases          = ["R23", "HFC23"];
    r23.canonicalName    = "R23";
    r23.modelIdentifier  = "R23Penoncello2003";
    r23.modelFunction    = @thermoprops.fluids.R23;
    r23.singlePhaseStateFn = @(T,P) thermoprops.fluids.singlePhaseForward(thermoprops.fluids.r23Data(), T, P);
    r23.referenceBackend = "HEOS::R23";
    r23.referenceBasis   = "Penoncello, Lemmon, Jacobsen & Shan (2003), J. Phys. " + ...
        "Chem. Ref. Data 32(4), 1473-1499 (pure-fluid Helmholtz EOS; " + ...
        "power/exponential residual only, complete in the engine — no omitted terms)";

    % Full-dome framework fluid: true saturation line, vapor quality and
    % two-phase mixtures supported.  Same pair set as the other framework fluids.
    %   (T,P): single-phase forward (gas, liquid, supercritical).
    %   (P,Q),(T,Q): saturation line and two-phase mixtures, triple point to the
    %     critical point.  The EOS reduces on the critical point itself (like R32,
    %     unlike R134a's offset-reducing EOS), so the native Maxwell construction
    %     reaches the true critical; only the immediate near-critical region
    %     (merged density roots) and states at/above Tc raise OutOfRange.
    %   Anchored 1-D inversions: one anchor (T or P) + one constraint {D,H,S,U};
    %     any supported output, with automatic two-phase handoff (P-anchor).
    %   Two-unknown inversions: both inputs in {D,H,S,U} (single-phase scope).
    %     (H,U) is accepted but degenerate (near-collinear) -> not unique.
    r23.supportedInputPairs = { ["T","P"], ["P","Q"], ["T","Q"], ...
        ["P","H"], ["P","S"], ["P","U"], ["P","D"], ...
        ["T","D"], ["T","H"], ["T","S"], ["T","U"], ...
        ["H","S"], ["D","H"], ["D","S"], ["D","U"], ["S","U"] };

    % Penoncello 2003 / CoolProp validity range.  No melting line is declared by
    % CoolProp 7.2.0 for R23, so no solid-region guard is applied.  The upper
    % pressure limit (120 MPa) and temperature cap (475 K) are the
    % CoolProp/formulation limits.  The low triple-point temperature (118.02 K)
    % is handled by the TASK-024 saturation-convergence robustness fix in the
    % shared engine.
    r23vr.T_K_min  = 118.02;     % triple-point temperature
    r23vr.T_K_max  = 475.0;
    r23vr.P_Pa_min = 0;          % exclusive lower bound; P must be > 0
    r23vr.P_Pa_max = 120e6;
    r23.validityRanges = r23vr;

    % Reference state per docs/API_AND_UNITS.md §6a.  IIR convention: this is a
    % genuine ASSIGNED datum (like CO2/Propane/Isobutane/R134a/R32/R22/R12/R143a/
    % R152a, unlike Nitrogen/Ammonia's reported values) -- the IIR reference
    % assigns h = 200 kJ/kg and s = 1 kJ/(kg*K) to the saturated liquid at
    % 273.15 K.  The CoolProp "HEOS::R23" default datum is IIR, carried entirely
    % by the ideal-gas lead constants (a1,a2) in r23Data (no EnthalpyEntropyOffset
    % term), so native output and fixtures agree with no offset.
    r23rs.convention    = "IIR";
    r23rs.description   = "h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the " + ...
        "saturated liquid at 273.15 K (IIR reference); CoolProp " + ...
        "HEOS::R23 default datum";
    r23rs.referenceT_K  = 273.15;
    r23rs.referenceP_Pa = NaN;          % saturation pressure at 273.15 K
    r23rs.referencePhase  = "liquid";
    r23rs.assignedH_Jkg   = 200000.0;   % IIR
    r23rs.assignedS_JkgK  = 1000.0;     % IIR
    r23rs.source = "CoolProp 7.2.0 HEOS::R23 default (IIR) reference state; " + ...
        "EOS from Penoncello, Lemmon, Jacobsen & Shan (2003), J. Phys. Chem. " + ...
        "Ref. Data 32(4), 1473-1499";
    r23.referenceState = r23rs;

    registry(end+1) = r23;

    % -------------------------------------------------------------------------
    % Future fluids: append additional entries as registry(end+1) = newEntry.
    % Each entry must supply all fields above; modelFunction may be [] until
    % the model is implemented.
    % -------------------------------------------------------------------------

    % Precompute each entry's upper-cased alias list once (TASK-044 O4) so
    % thermoprops.dispatch can match a normalized fluid name directly instead
    % of re-calling upper() on the alias array every dispatch call.
    for i = 1:numel(registry)
        registry(i).aliasesUpper = upper(registry(i).aliases);
    end

    cachedRegistry = registry;
end
