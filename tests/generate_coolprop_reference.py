#!/usr/bin/env python3
"""
generate_coolprop_reference.py
Development-only, multi-fluid fixture generator for ThermoPropsMAT validation.

Writes one fixture JSON per fluid:
    water -> tests/fixtures/water_if97_reference.json       (CoolProp "IF97::Water")
    air   -> tests/fixtures/air_lemmon2000_reference.json   (CoolProp "HEOS::Air")

NOT called by MATLAB tests. Run manually when CoolProp version changes or
new state points are approved.

Usage:
    python tests/generate_coolprop_reference.py --fluid air
    python tests/generate_coolprop_reference.py --fluid water
    python tests/generate_coolprop_reference.py --fluid air --output path/to/out.json

Requirements:
    pip install CoolProp
"""

import json
import math
import argparse
import datetime
from pathlib import Path

import CoolProp
import CoolProp.CoolProp as CP

# ---------------------------------------------------------------------------
# Shared constants
# ---------------------------------------------------------------------------

GENERATOR_VERSION = "2.15.0"    # 2.0.0: multi-fluid refactor (TASK-009); adds Air
                                # 2.1.0: near-maxcondentherm fixture coverage (audit)
                                # 2.2.0: adds Nitrogen (TASK-012, full-dome fluid)
                                # 2.3.0: adds CarbonDioxide (TASK-013); all state
                                #        points outside the near-critical band
                                # 2.4.0: adds Ammonia (TASK-014, GaoB term family)
                                # 2.5.0: adds Propane (TASK-015, power+Gaussian)
                                # 2.6.0: adds Isobutane (TASK-016, power+Gaussian)
                                # 2.7.0: adds R134a (TASK-017, power-only)
                                # 2.8.0: adds R32 (TASK-018, power-only)
                                # 2.9.0: adds R1234yf (TASK-019, power+Gaussian)
                                # 2.10.0: adds R22 (TASK-024, power-only)
                                # 2.11.0: adds R12 (TASK-025, power-only)
                                # 2.12.0: adds R143a (TASK-026, power-only)
                                # 2.13.0: adds R152a (TASK-027, power-only, CP0PolyT alpha0)
                                # 2.14.0: adds R1234ze(E) (TASK-028, power+Gaussian)
FIXTURE_SCHEMA_VERSION = 1

# Tolerance policy per docs/API_AND_UNITS.md §7a: <=1% relative.
DEFAULT_REL_TOL = 0.01

# SI unit labels for each output key.
SI_UNITS = {
    "T": "K",
    "P": "Pa",
    "D": "kg/m^3",
    "H": "J/kg",
    "S": "J/(kg*K)",
    "U": "J/kg",
    "C": "J/(kg*K)",
    "Q": "1",
}

# ---------------------------------------------------------------------------
# Water/IF97 fluid spec (unchanged content from generator v1.3.0)
# ---------------------------------------------------------------------------

_SP = "superheated_vapor"
_LQ = "liquid"
_SL = "saturation_liquid"
_SV = "saturation_vapor"
_TP = "two_phase"
_SC = "supercritical"
_NC = "near_critical"          # within ~2 K / ~0.1 MPa of the critical point
_NT = "near_triple_liquid"     # compressed liquid just above the triple point
_B23 = "b23_region2"           # Region-2 side of the B23 region-2/3 boundary
_R3V = "region3_near_sat_vapor"  # Region-3 vapor root just below psat (sub-critical loop)

_SINGLE_OUT  = ["D", "H", "S", "U", "C"]
# Near-critical single-phase: cp diverges approaching the critical point, so a
# 1% relative tolerance on cp is fragile there (cp deviation ~0.8-1.0% in this
# band).  Per TASK-007 decision #4, cp is omitted from the near-critical group;
# D/H/S/U remain pinned at 1%.
_NC_OUT = ["D", "H", "S", "U"]
_TWOPHASE_OUT = ["T", "D", "H", "S", "U"]       # (P,Q) inputs: P,Q given
_TWOPHASE_OUT_TQ = ["P", "D", "H", "S", "U"]    # (T,Q) inputs: T,Q given

WATER_SPEC = {
    "backend": "IF97::Water",
    "outputFile": "water_if97_reference.json",
    # IAPWS-IF97 reference state (matches CoolProp "IF97::Water").
    # Source: IAPWS-IF97 Table 1; docs/API_AND_UNITS.md §6a.
    "referenceState": {
        "convention":      "IAPWS-IF97",
        "description":     "H=0 and S=0 at triple point of water (T=273.16 K, P=611.657 Pa, liquid phase)",
        "referenceT_K":    273.16,
        "referenceP_Pa":   611.657,
        "referencePhase":  "triple-point",
        "assignedH_Jkg":   0.0,
        "assignedS_JkgK":  0.0,
        "source": (
            "IAPWS Release on the IAPWS Industrial Formulation 1997 for the "
            "Thermodynamic Properties of Water and Steam (IF97), Table 1"
        ),
    },
    # Per-key near-zero thresholds: |value| below this triggers the near-zero
    # flag, meaning the 1% relative tolerance alone may be too loose and an
    # absolute tolerance should be owner-approved.
    "nearZeroThresholds": {
        "T": 1.0,     # K   — IF97 minimum is 273.15 K; effectively never triggers
        "P": 100.0,   # Pa  — IF97 minimum is ~611 Pa (triple point); rare
        "D": 0.01,    # kg/m^3 — ultra-low-density gas; 0.598 kg/m^3 (sat vapor 1 atm)
                      #           is NOT near-zero
        "H": 100.0,   # J/kg — liquid near IAPWS-IF97 reference point (H=0 triple point)
        "S": 1.0,     # J/(kg*K) — liquid near IAPWS-IF97 reference point (S=0 triple point)
        "U": 100.0,   # J/kg — same reference-state concern as H
        "C": 10.0,    # J/(kg*K) — Cp is always O(1000s) for water; effectively never triggers
        "Q": 0.01,    # dimensionless — valid range [0, 1]; Q=0 and Q=1 are meaningful
    },
    # Owner-approved absolute tolerances (canonical key -> SI value).
    # Approved 2026-06-04: D -> 0.001 kg/m^3 (~0.17% of sat-vapor density at
    # 1 atm; consistent with IAPWS-IF97 Region 2 accuracy claim of ~0.1%).
    "approvedAbsTol": {
        "D": 0.001,   # kg/m^3 — owner-approved 2026-06-04
    },
    # Each entry: (id, inputKey1, inputValue1, inputKey2, inputValue2,
    #              regionLabel, [outputKeys])
    "statePoints": [
        # --- Compressed liquid -------------------------------------------
        # IF97 Region 1: T < T_sat(P), well away from saturation.
        ("liquid_300K_1MPa",   "T", 300.0, "P",  1.0e6,  _LQ, _SINGLE_OUT),
        ("liquid_400K_10MPa",  "T", 400.0, "P", 10.0e6,  _LQ, _SINGLE_OUT),

        # --- Saturated liquid (Q=0) --------------------------------------
        ("sat_liquid_101325Pa", "P", 101325.0, "Q", 0.0, _SL, _TWOPHASE_OUT),
        ("sat_liquid_1MPa",     "P",   1.0e6,  "Q", 0.0, _SL, _TWOPHASE_OUT),

        # --- Saturated vapor (Q=1) ---------------------------------------
        ("sat_vapor_101325Pa",  "P", 101325.0, "Q", 1.0, _SV, _TWOPHASE_OUT),
        ("sat_vapor_1MPa",      "P",   1.0e6,  "Q", 1.0, _SV, _TWOPHASE_OUT),

        # --- Two-phase mixture -------------------------------------------
        ("twophase_Q50_101325Pa", "P", 101325.0, "Q", 0.5, _TP, _TWOPHASE_OUT),
        ("twophase_Q20_1MPa",     "P",   1.0e6,  "Q", 0.2, _TP, _TWOPHASE_OUT),

        # --- Superheated vapor -------------------------------------------
        # IF97 Region 2: T > T_sat(P).
        ("vapor_500K_1MPa",    "T", 500.0, "P",  1.0e6,  _SP, _SINGLE_OUT),
        ("vapor_700K_500kPa",  "T", 700.0, "P",  0.5e6,  _SP, _SINGLE_OUT),

        # --- Supercritical -----------------------------------------------
        # T > T_crit (647.096 K), P > P_crit (22.064 MPa).
        ("supercrit_700K_25MPa", "T", 700.0, "P", 25.0e6, _SC, _SINGLE_OUT),
        ("supercrit_800K_30MPa", "T", 800.0, "P", 30.0e6, _SC, _SINGLE_OUT),

        # --- High-pressure saturation, still Region 1/2 (Tsat(10 MPa)=584 K) ---
        # TASK-006 modification: full saturation-line coverage.
        ("sat_liquid_10MPa",     "P", 10.0e6, "Q", 0.0, _SL, _TWOPHASE_OUT),
        ("sat_vapor_10MPa",      "P", 10.0e6, "Q", 1.0, _SV, _TWOPHASE_OUT),
        ("twophase_Q40_10MPa",   "P", 10.0e6, "Q", 0.4, _TP, _TWOPHASE_OUT),

        # --- Region 3 saturation (623.15 K < Tsat <= Tc) via (T,Q) -------------
        # Saturated densities from the Region 3 phase-equilibrium construction.
        ("sat_liquid_630K",      "T", 630.0, "Q", 0.0, _SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_630K",       "T", 630.0, "Q", 1.0, _SV, _TWOPHASE_OUT_TQ),
        ("twophase_Q50_630K",    "T", 630.0, "Q", 0.5, _TP, _TWOPHASE_OUT_TQ),
        ("sat_liquid_640K",      "T", 640.0, "Q", 0.0, _SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_640K",       "T", 640.0, "Q", 1.0, _SV, _TWOPHASE_OUT_TQ),
        ("twophase_Q30_640K",    "T", 640.0, "Q", 0.3, _TP, _TWOPHASE_OUT_TQ),
        ("sat_liquid_645K",      "T", 645.0, "Q", 0.0, _SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_645K",       "T", 645.0, "Q", 1.0, _SV, _TWOPHASE_OUT_TQ),

        # === TASK-007: stiff-corner coverage ================================
        #
        # Near-critical single phase (Tc=647.096 K, Pc=22.064 MPa).  cp omitted
        # from this group (diverges near the critical point — TASK-007 dec. #4);
        # D/H/S/U pinned at 1%.
        ("nearcrit_647.0K_22.0MPa",   "T", 647.0, "P", 22.0e6,   _NC, _NC_OUT),
        ("nearcrit_647.2K_22.1MPa",   "T", 647.2, "P", 22.1e6,   _NC, _NC_OUT),
        ("nearcrit_646.0K_22.064MPa", "T", 646.0, "P", 22.064e6, _NC, _NC_OUT),

        # Region 3 anchors away from the critical point (IF97 release Table 33
        # state points; deep, well-conditioned Region 3).
        ("r3_650K_25.5837MPa",   "T", 650.0, "P", 25.5837e6, _SC, _SINGLE_OUT),
        ("r3_750K_78MPa",        "T", 750.0, "P", 78.0e6,    _SC, _SINGLE_OUT),

        # Near triple point: compressed liquid just above the triple temperature.
        # (The exact triple point T=273.16 K, P=611.657 Pa is omitted: it lies on
        # the saturation curve, where CoolProp rejects a (T,P) query.)
        ("near_triple_273.20K_1kPa", "T", 273.20, "P", 1.0e3, _NT, _SINGLE_OUT),

        # B23 region-2/3 boundary, Region-2 (vapor) side: pB23(680 K)=25.7 MPa, so
        # P=22 MPa is Region 2.
        ("b23_680K_22MPa",       "T", 680.0, "P", 22.0e6, _B23, _SINGLE_OUT),

        # Near-saturation Region 3, vapor side.  pB23(640 K)=18.6 MPa < 20 MPa
        # (Region 3) and psat(640 K)=20.27 MPa > 20 MPa (vapor side), so the (T,P)
        # state is the LOW-density (vapor) root of the sub-critical van der Waals
        # loop.  This is the regression guard for the TASK-007 Region-3 root-choice
        # fix (the prior solver returned the liquid root ~466 kg/m^3 here).
        ("r3_vapor_640K_20MPa",  "T", 640.0, "P", 20.0e6, _R3V, _SINGLE_OUT),

        # High-pressure saturation (still Regions 1/2: Tsat(16 MPa)=620.5 K < 623.15 K).
        ("sat_liquid_15MPa",     "P", 15.0e6, "Q", 0.0, _SL, _TWOPHASE_OUT),
        ("sat_vapor_15MPa",      "P", 15.0e6, "Q", 1.0, _SV, _TWOPHASE_OUT),
        ("sat_liquid_16MPa",     "P", 16.0e6, "Q", 0.0, _SL, _TWOPHASE_OUT),
        ("sat_vapor_16MPa",      "P", 16.0e6, "Q", 1.0, _SV, _TWOPHASE_OUT),
    ],
}

# ---------------------------------------------------------------------------
# Air (Lemmon 2000, pseudo-pure) fluid spec — TASK-009
# ---------------------------------------------------------------------------

_GAS = "gas"
_LIQ = "liquid"
_SCR = "supercritical"          # above the maxcondentherm (132.6312 K)
_MCT = "near_maxcondentherm"    # below but close to the maxcondentherm; guards root selection
_CRN = "envelope_corner"        # full-publication-range corners

# All air points are single-phase (T,P) per the approved pseudo-pure scope;
# each point's phase was confirmed single-phase with CoolProp PhaseSI at
# generation time.  Outputs D,H,S,U,C for every point.
AIR_SPEC = {
    "backend": "HEOS::Air",
    "outputFile": "air_lemmon2000_reference.json",
    # NBP reference state — CoolProp "HEOS::Air" default datum (owner
    # decision 3: native output and fixtures agree with no offset).  Note:
    # this differs from the Lemmon-2000 "Fixed Points for Air" h0/s0 values;
    # the native model applies a recorded datum shift (see
    # tpmat/+thermoprops/+fluids/airData.m).
    "referenceState": {
        "convention":      "NBP",
        "description":     ("h=0 and s=0 for the saturated liquid at the normal "
                            "boiling point (101.325 kPa, Tnbp=78.903 K); CoolProp "
                            "HEOS::Air default datum"),
        "referenceT_K":    78.903,
        "referenceP_Pa":   101325.0,
        "referencePhase":  "liquid",
        "assignedH_Jkg":   0.0,
        "assignedS_JkgK":  0.0,
        "source": (
            "CoolProp 7.2.0 HEOS::Air default reference state; NBP fixed point "
            "from Lemmon, Jacobsen, Penoncello & Friend (2000), J. Phys. Chem. "
            "Ref. Data 29(3), 'Fixed Points for Air' table"
        ),
    },
    "nearZeroThresholds": {
        "T": 1.0,     # K — model minimum is 60 K; never triggers
        "P": 100.0,   # Pa
        "D": 0.01,    # kg/m^3 — lowest fixture density is ~1.18 kg/m^3 (ambient)
        "H": 100.0,   # J/kg — NBP datum: H=0 at 78.903 K sat liquid; points avoid it
        "S": 1.0,     # J/(kg*K) — same NBP datum concern
        "U": 100.0,   # J/kg
        "C": 10.0,    # J/(kg*K) — cp is O(1000) for air; never triggers
    },
    # No absolute tolerances approved for Air (no near-zero cases expected;
    # escalate to the owner if the generator flags any).
    "approvedAbsTol": {},
    "statePoints": [
        # --- Ambient / standard gas --------------------------------------
        ("gas_300K_101325Pa",    "T",  300.0, "P", 101325.0, _GAS, _SINGLE_OUT),
        ("gas_300K_1MPa",        "T",  300.0, "P",   1.0e6,  _GAS, _SINGLE_OUT),

        # --- Hot gas (turbine/combustor side) ----------------------------
        ("hotgas_800K_1MPa",     "T",  800.0, "P",   1.0e6,  _GAS, _SINGLE_OUT),
        ("hotgas_1000K_10MPa",   "T", 1000.0, "P",  10.0e6,  _GAS, _SINGLE_OUT),

        # --- High-pressure gas -------------------------------------------
        ("highP_300K_50MPa",     "T",  300.0, "P",  50.0e6,  _GAS, _SINGLE_OUT),
        ("highP_1000K_100MPa",   "T", 1000.0, "P", 100.0e6,  _GAS, _SINGLE_OUT),

        # --- Cold gas near the dew side -----------------------------------
        # pdew(130 K) ~ 2.6 MPa, so 1 MPa is clearly vapor.
        ("coldgas_130K_1MPa",    "T",  130.0, "P",   1.0e6,  _GAS, _SINGLE_OUT),

        # --- Compressed liquid --------------------------------------------
        # pbubble(100 K) ~ 0.663 MPa; pbubble(110 K) ~ 1.256 MPa.
        ("liquid_100K_5MPa",     "T",  100.0, "P",   5.0e6,  _LIQ, _SINGLE_OUT),
        ("liquid_110K_10MPa",    "T",  110.0, "P",  10.0e6,  _LIQ, _SINGLE_OUT),
        # Near the low-temperature envelope edge (solidification at 59.75 K).
        ("liquid_60K_1MPa",      "T",   60.0, "P",   1.0e6,  _LIQ, _SINGLE_OUT),

        # --- Supercritical (above the maxcondentherm, 132.6312 K) ---------
        ("supercrit_140K_10MPa", "T",  140.0, "P",  10.0e6,  _SCR, _SINGLE_OUT),
        ("supercrit_135K_5MPa",  "T",  135.0, "P",   5.0e6,  _SCR, _SINGLE_OUT),

        # === Audit: near-maxcondentherm stiff-corner coverage ===============
        #
        # The maxcondentherm is at Tj=132.6312 K, pj=3.78502 MPa.  For
        # T < Tj the isotherm p(rho) is non-monotonic (van der Waals loop) and
        # densityTP must choose the correct (liquid vs. vapor) root with the
        # ancillary bubble/dew guidance — the same lesson that caused the
        # Water Region-3 root defect (TASK-007).  These points pin the root-
        # selection logic for Air on both sides of the two-phase wedge and just
        # above the maxcondentherm where the isotherm becomes monotonic.
        #
        # Phase confirmed single-phase via CoolProp PhaseSI at generation time.
        # pbubble(130 K) ~ 3.1 MPa; pdew(130 K) ~ 2.6 MPa  (CoolProp ancillaries).
        # At 132 K bubble and dew pressures both converge toward ~3.6-3.7 MPa.
        #
        # Liquid root guards (P >> bubble pressure):
        ("near_mct_liquid_130K_5MPa",  "T",  130.0, "P",  5.0e6,  _MCT, _SINGLE_OUT),
        ("near_mct_liquid_132K_8MPa",  "T",  132.0, "P",  8.0e6,  _MCT, _SINGLE_OUT),
        # Vapor root guard (P << dew pressure):
        ("near_mct_vapor_132K_0p5MPa", "T",  132.0, "P",  0.5e6,  _MCT, _SINGLE_OUT),
        # Just above the maxcondentherm — monotonic isotherm, single-root solve:
        ("above_mct_133K_4MPa",        "T",  133.0, "P",  4.0e6,  _SCR, _SINGLE_OUT),

        # --- Full-publication-range corners (owner decision 6) ------------
        ("corner_2000K_100MPa",  "T", 2000.0, "P", 100.0e6,  _CRN, _SINGLE_OUT),
        ("corner_300K_1000MPa",  "T",  300.0, "P", 1000.0e6, _CRN, _SINGLE_OUT),
        ("corner_2000K_2000MPa", "T", 2000.0, "P", 2000.0e6, _CRN, _SINGLE_OUT),
    ],
}

# ---------------------------------------------------------------------------
# Nitrogen (Span et al. 2000, pure fluid) fluid spec — TASK-012
# ---------------------------------------------------------------------------

_N2_GAS = "gas"
_N2_LIQ = "liquid"
_N2_SCR = "supercritical"          # T >= Tc (126.192 K)
_N2_NT  = "near_triple_liquid"
_N2_CRN = "envelope_corner"
_N2_SL  = "saturation_liquid"
_N2_SV  = "saturation_vapor"
_N2_TP  = "two_phase"

NITROGEN_SPEC = {
    "backend": "HEOS::Nitrogen",
    "outputFile": "nitrogen_span2000_reference.json",
    # CoolProp "HEOS::Nitrogen" default datum (Span-2000 ideal-gas reference,
    # encoded in the EOS lead constants; native output and fixtures agree with
    # no offset).  Characterized by the NBP saturated-liquid state.
    "referenceState": {
        "convention":      ("CoolProp-default (Span 2000 ideal-gas reference); "
                            "H/S are REPORTED at the reference state, not assigned"),
        "description":     ("CoolProp HEOS::Nitrogen default datum, fixed by the "
                            "Span-2000 ideal-gas lead constants a1,a2 (no h=0/s=0 "
                            "point). assignedH_Jkg/assignedS_JkgK are REPORTED "
                            "(characterizing) values at the saturated-liquid state "
                            "at the normal boiling point (77.355 K, 101.325 kPa), "
                            "not assigned zeros. See docs/API_AND_UNITS.md §6a."),
        "referenceT_K":    77.355,
        "referenceP_Pa":   101325.0,
        "referencePhase":  "liquid",
        "assignedH_Jkg":   -122018.0,
        "assignedS_JkgK":  2834.18,
        "source": (
            "CoolProp 7.2.0 HEOS::Nitrogen default reference state; EOS from "
            "Span, Lemmon, Jacobsen, Wagner & Yokozeki (2000), J. Phys. Chem. "
            "Ref. Data 29(6), 1361-1433"
        ),
    },
    "nearZeroThresholds": {
        "T": 1.0,     # K — model minimum is 63.151 K; never triggers
        "P": 100.0,   # Pa
        "D": 0.01,    # kg/m^3
        "H": 100.0,   # J/kg — CoolProp datum: H crosses zero near ~110 K gas
        "S": 1.0,     # J/(kg*K)
        "U": 100.0,   # J/kg
        "C": 10.0,    # J/(kg*K)
    },
    # No absolute tolerances approved yet for Nitrogen; the generator flags any
    # near-zero cases (H/U/S can cross zero) for owner review.
    "approvedAbsTol": {},
    "statePoints": [
        # --- Gas (sub- and super-ambient) --------------------------------
        ("gas_300K_101325Pa",   "T",  300.0, "P", 101325.0, _N2_GAS, _SINGLE_OUT),
        ("gas_300K_1MPa",       "T",  300.0, "P",   1.0e6,  _N2_GAS, _SINGLE_OUT),
        ("gas_200K_1MPa",       "T",  200.0, "P",   1.0e6,  _N2_GAS, _SINGLE_OUT),
        ("hotgas_500K_10MPa",   "T",  500.0, "P",  10.0e6,  _N2_GAS, _SINGLE_OUT),
        ("hotgas_1000K_50MPa",  "T", 1000.0, "P",  50.0e6,  _N2_GAS, _SINGLE_OUT),
        ("hotgas_1000K_100MPa", "T", 1000.0, "P", 100.0e6,  _N2_GAS, _SINGLE_OUT),

        # --- Compressed liquid -------------------------------------------
        ("liquid_70K_2MPa",     "T",   70.0, "P",   2.0e6,  _N2_LIQ, _SINGLE_OUT),
        ("liquid_80K_5MPa",     "T",   80.0, "P",   5.0e6,  _N2_LIQ, _SINGLE_OUT),
        ("liquid_100K_10MPa",   "T",  100.0, "P",  10.0e6,  _N2_LIQ, _SINGLE_OUT),
        ("near_triple_64K_3MPa","T",   64.0, "P",   3.0e6,  _N2_NT,  _SINGLE_OUT),

        # --- Supercritical (T >= Tc) -------------------------------------
        ("supercrit_130K_5MPa", "T",  130.0, "P",   5.0e6,  _N2_SCR, _SINGLE_OUT),
        ("supercrit_130K_10MPa","T",  130.0, "P",  10.0e6,  _N2_SCR, _SINGLE_OUT),
        ("supercrit_150K_10MPa","T",  150.0, "P",  10.0e6,  _N2_SCR, _SINGLE_OUT),

        # --- Full-range corners ------------------------------------------
        ("corner_2000K_100MPa", "T", 2000.0, "P", 100.0e6,  _N2_CRN, _SINGLE_OUT),
        ("corner_300K_1000MPa", "T",  300.0, "P", 1000.0e6, _N2_CRN, _SINGLE_OUT),
        ("corner_2000K_2000MPa","T", 2000.0, "P", 2000.0e6, _N2_CRN, _SINGLE_OUT),

        # --- Saturation via (P,Q) ----------------------------------------
        ("sat_liquid_0p1MPa",   "P", 0.1e6, "Q", 0.0, _N2_SL, _TWOPHASE_OUT),
        ("sat_vapor_0p1MPa",    "P", 0.1e6, "Q", 1.0, _N2_SV, _TWOPHASE_OUT),
        ("sat_liquid_1MPa",     "P", 1.0e6, "Q", 0.0, _N2_SL, _TWOPHASE_OUT),
        ("sat_vapor_1MPa",      "P", 1.0e6, "Q", 1.0, _N2_SV, _TWOPHASE_OUT),
        ("twophase_Q30_1MPa",   "P", 1.0e6, "Q", 0.3, _N2_TP, _TWOPHASE_OUT),
        ("sat_liquid_2MPa",     "P", 2.0e6, "Q", 0.0, _N2_SL, _TWOPHASE_OUT),
        ("sat_vapor_2MPa",      "P", 2.0e6, "Q", 1.0, _N2_SV, _TWOPHASE_OUT),

        # --- Saturation via (T,Q) ----------------------------------------
        ("sat_liquid_80K",      "T",  80.0, "Q", 0.0, _N2_SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_80K",       "T",  80.0, "Q", 1.0, _N2_SV, _TWOPHASE_OUT_TQ),
        ("twophase_Q50_100K",   "T", 100.0, "Q", 0.5, _N2_TP, _TWOPHASE_OUT_TQ),
        ("sat_liquid_120K",     "T", 120.0, "Q", 0.0, _N2_SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_120K",      "T", 120.0, "Q", 1.0, _N2_SV, _TWOPHASE_OUT_TQ),
        ("sat_twophase_Q30_125K","T",125.0, "Q", 0.3, _N2_TP, _TWOPHASE_OUT_TQ),
    ],
}

# ---------------------------------------------------------------------------
# Carbon dioxide (Span & Wagner 1996, pure fluid) fluid spec — TASK-013
#
# NOTE: the native model omits the three nonanalytic critical-region terms of
# the Span-Wagner EOS, so a conservative near-critical exclusion band
# (296-316 K AND 6.6-10.0 MPa) raises OutOfRange in the native model.  EVERY
# state point below is deliberately OUTSIDE that band, so the truncated native
# model matches CoolProp "HEOS::CarbonDioxide" to <=1% (verified: worst case
# ~0.27% cp at supercrit_320K_12MPa; D/H/S/U <=0.01%).
# ---------------------------------------------------------------------------

_CO2_GAS = "gas"
_CO2_LIQ = "liquid"
_CO2_SCR = "supercritical"          # T >= Tc (304.1282 K)
_CO2_NT  = "near_triple_liquid"
_CO2_CRN = "envelope_corner"
_CO2_SL  = "saturation_liquid"
_CO2_SV  = "saturation_vapor"
_CO2_TP  = "two_phase"

CO2_SPEC = {
    "backend": "HEOS::CarbonDioxide",
    "outputFile": "co2_spanwagner1996_reference.json",
    # CoolProp "HEOS::CarbonDioxide" default datum is IIR: this is a genuine
    # ASSIGNED reference (h = 200 kJ/kg, s = 1 kJ/(kg*K) for saturated liquid at
    # 273.15 K).  The IIR offset is folded into the native EOS lead constants,
    # so native output and fixtures agree with no offset.
    "referenceState": {
        "convention":      "IIR",
        "description":     ("h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the "
                            "saturated liquid at 273.15 K (IIR reference); "
                            "CoolProp HEOS::CarbonDioxide default datum"),
        "referenceT_K":    273.15,
        "referenceP_Pa":   None,        # saturation pressure at 273.15 K
        "referencePhase":  "liquid",
        "assignedH_Jkg":   200000.0,
        "assignedS_JkgK":  1000.0,
        "source": (
            "CoolProp 7.2.0 HEOS::CarbonDioxide default (IIR) reference state; "
            "EOS from Span & Wagner (1996), J. Phys. Chem. Ref. Data 25(6), "
            "1509-1596"
        ),
    },
    "nearZeroThresholds": {
        "T": 1.0,     # K
        "P": 100.0,   # Pa
        "D": 0.01,    # kg/m^3
        "H": 100.0,   # J/kg (IIR datum keeps H ~ 1e5-1e6 over the range)
        "S": 1.0,     # J/(kg*K)
        "U": 100.0,   # J/kg
        "C": 10.0,    # J/(kg*K)
    },
    "approvedAbsTol": {},
    "statePoints": [
        # --- Gas (sub- and super-ambient) --------------------------------
        ("gas_300K_0p1MPa",     "T",  300.0, "P", 0.1e6,    _CO2_GAS, _SINGLE_OUT),
        ("gas_320K_1MPa",       "T",  320.0, "P", 1.0e6,    _CO2_GAS, _SINGLE_OUT),
        ("gas_350K_5MPa",       "T",  350.0, "P", 5.0e6,    _CO2_GAS, _SINGLE_OUT),
        ("hotgas_500K_10MPa",   "T",  500.0, "P", 10.0e6,   _CO2_GAS, _SINGLE_OUT),
        ("hotgas_800K_50MPa",   "T",  800.0, "P", 50.0e6,   _CO2_GAS, _SINGLE_OUT),
        ("hotgas_1100K_100MPa", "T", 1100.0, "P", 100.0e6,  _CO2_GAS, _SINGLE_OUT),

        # --- Compressed liquid (T < Tc) ----------------------------------
        ("liquid_230K_5MPa",    "T",  230.0, "P", 5.0e6,    _CO2_LIQ, _SINGLE_OUT),
        ("liquid_250K_10MPa",   "T",  250.0, "P", 10.0e6,   _CO2_LIQ, _SINGLE_OUT),
        ("liquid_270K_20MPa",   "T",  270.0, "P", 20.0e6,   _CO2_LIQ, _SINGLE_OUT),
        ("near_triple_220K_3MPa","T", 220.0, "P", 3.0e6,    _CO2_NT,  _SINGLE_OUT),

        # --- Supercritical (T >= Tc), clear of the near-critical band -----
        ("supercrit_320K_12MPa","T",  320.0, "P", 12.0e6,   _CO2_SCR, _SINGLE_OUT),
        ("supercrit_350K_20MPa","T",  350.0, "P", 20.0e6,   _CO2_SCR, _SINGLE_OUT),
        ("supercrit_400K_30MPa","T",  400.0, "P", 30.0e6,   _CO2_SCR, _SINGLE_OUT),

        # --- Full-range corners ------------------------------------------
        ("corner_2000K_100MPa", "T", 2000.0, "P", 100.0e6,  _CO2_CRN, _SINGLE_OUT),
        # 350 K/800 MPa is fluid (melting ~1028 MPa at 350 K); 300 K/800 MPa
        # would be in the CO2 solid region (melting ~548 MPa at 300 K).
        ("corner_350K_800MPa",  "T",  350.0, "P", 800.0e6,  _CO2_CRN, _SINGLE_OUT),
        ("corner_2000K_800MPa", "T", 2000.0, "P", 800.0e6,  _CO2_CRN, _SINGLE_OUT),

        # --- Saturation via (P,Q), psat < 6.6 MPa (below the band) --------
        ("sat_liquid_1MPa",     "P", 1.0e6, "Q", 0.0, _CO2_SL, _TWOPHASE_OUT),
        ("sat_vapor_1MPa",      "P", 1.0e6, "Q", 1.0, _CO2_SV, _TWOPHASE_OUT),
        ("sat_liquid_3MPa",     "P", 3.0e6, "Q", 0.0, _CO2_SL, _TWOPHASE_OUT),
        ("sat_vapor_3MPa",      "P", 3.0e6, "Q", 1.0, _CO2_SV, _TWOPHASE_OUT),
        ("twophase_Q30_3MPa",   "P", 3.0e6, "Q", 0.3, _CO2_TP, _TWOPHASE_OUT),
        ("sat_liquid_5MPa",     "P", 5.0e6, "Q", 0.0, _CO2_SL, _TWOPHASE_OUT),
        ("sat_vapor_5MPa",      "P", 5.0e6, "Q", 1.0, _CO2_SV, _TWOPHASE_OUT),

        # --- Saturation via (T,Q), Tsat < 296 K (below the band) ----------
        ("sat_liquid_240K",     "T", 240.0, "Q", 0.0, _CO2_SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_240K",      "T", 240.0, "Q", 1.0, _CO2_SV, _TWOPHASE_OUT_TQ),
        ("twophase_Q50_270K",   "T", 270.0, "Q", 0.5, _CO2_TP, _TWOPHASE_OUT_TQ),
        ("sat_liquid_290K",     "T", 290.0, "Q", 0.0, _CO2_SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_290K",      "T", 290.0, "Q", 1.0, _CO2_SV, _TWOPHASE_OUT_TQ),
    ],
}

# ---------------------------------------------------------------------------
# Ammonia (Gao et al. 2020, pure fluid) fluid spec — TASK-014
#
# First fluid to exercise the GaoB residual term family (TASK-020).  The Gao
# EOS is complete in the engine (power+exp, Gaussian, AND GaoB are all
# evaluated), so — unlike CO2 — there is NO omitted term family and NO
# near-critical exclusion band.  Coolprop declares no melting line for ammonia.
# ---------------------------------------------------------------------------

_NH3_GAS = "gas"
_NH3_LIQ = "liquid"
_NH3_SCR = "supercritical"          # T >= Tc (405.56 K)
_NH3_NT  = "near_triple_liquid"
_NH3_CRN = "envelope_corner"
_NH3_SL  = "saturation_liquid"
_NH3_SV  = "saturation_vapor"
_NH3_TP  = "two_phase"

AMMONIA_SPEC = {
    "backend": "HEOS::Ammonia",
    "outputFile": "ammonia_gao2020_reference.json",
    # CoolProp "HEOS::Ammonia" default datum (Gao-2020 ideal-gas reference,
    # encoded in the EOS lead constants a1,a2; native output and fixtures agree
    # with no offset).  NOT IIR and NOT zero at any simple point — characterized
    # by the saturated-liquid state at 273.15 K (REPORTED, not assigned).
    "referenceState": {
        "convention":      ("CoolProp-default (Gao 2020 ideal-gas reference); "
                            "H/S are REPORTED at the reference state, not assigned"),
        "description":     ("CoolProp HEOS::Ammonia default datum, fixed by the "
                            "Gao-2020 ideal-gas lead constants a1,a2 (no h=0/s=0 "
                            "point; not IIR). assignedH_Jkg/assignedS_JkgK are "
                            "REPORTED (characterizing) values at the saturated-"
                            "liquid state at 273.15 K, not assigned zeros. See "
                            "docs/API_AND_UNITS.md §6a."),
        "referenceT_K":    273.15,
        "referenceP_Pa":   None,        # saturation pressure at 273.15 K
        "referencePhase":  "liquid",
        "assignedH_Jkg":   345674.939,
        "assignedS_JkgK":  1483.4915,
        "source": (
            "CoolProp 7.2.0 HEOS::Ammonia default reference state; EOS from "
            "Gao, Wu, Bell, Harvey & Lemmon (2020), J. Phys. Chem. Ref. Data "
            "(BibTeX Gao-JPCRD-2020)"
        ),
    },
    "nearZeroThresholds": {
        "T": 1.0,     # K
        "P": 100.0,   # Pa
        "D": 0.01,    # kg/m^3
        "H": 100.0,   # J/kg (datum keeps H ~ 2e5-1.9e6 over the range)
        "S": 1.0,     # J/(kg*K)
        "U": 100.0,   # J/kg
        "C": 10.0,    # J/(kg*K)
    },
    "approvedAbsTol": {},
    "statePoints": [
        # --- Gas (sub- and super-ambient) --------------------------------
        ("gas_300K_0p1MPa",     "T",  300.0, "P", 0.1e6,    _NH3_GAS, _SINGLE_OUT),
        ("gas_300K_1MPa",       "T",  300.0, "P", 1.0e6,    _NH3_GAS, _SINGLE_OUT),
        ("gas_400K_2MPa",       "T",  400.0, "P", 2.0e6,    _NH3_GAS, _SINGLE_OUT),
        ("hotgas_500K_10MPa",   "T",  500.0, "P", 10.0e6,   _NH3_GAS, _SINGLE_OUT),
        ("hotgas_700K_50MPa",   "T",  700.0, "P", 50.0e6,   _NH3_GAS, _SINGLE_OUT),
        ("hotgas_700K_100MPa",  "T",  700.0, "P", 100.0e6,  _NH3_GAS, _SINGLE_OUT),

        # --- Compressed liquid (T < Tc) ----------------------------------
        ("liquid_250K_5MPa",    "T",  250.0, "P", 5.0e6,    _NH3_LIQ, _SINGLE_OUT),
        ("liquid_300K_10MPa",   "T",  300.0, "P", 10.0e6,   _NH3_LIQ, _SINGLE_OUT),
        ("liquid_350K_20MPa",   "T",  350.0, "P", 20.0e6,   _NH3_LIQ, _SINGLE_OUT),
        ("near_triple_200K_3MPa","T", 200.0, "P", 3.0e6,    _NH3_NT,  _SINGLE_OUT),

        # --- Supercritical (T >= Tc) -------------------------------------
        ("supercrit_410K_12MPa","T",  410.0, "P", 12.0e6,   _NH3_SCR, _SINGLE_OUT),
        ("supercrit_420K_15MPa","T",  420.0, "P", 15.0e6,   _NH3_SCR, _SINGLE_OUT),
        ("supercrit_450K_30MPa","T",  450.0, "P", 30.0e6,   _NH3_SCR, _SINGLE_OUT),

        # --- Full-range corners ------------------------------------------
        ("corner_700K_100MPa",  "T",  700.0, "P", 100.0e6,  _NH3_CRN, _SINGLE_OUT),
        ("corner_300K_500MPa",  "T",  300.0, "P", 500.0e6,  _NH3_CRN, _SINGLE_OUT),
        ("corner_700K_1000MPa", "T",  700.0, "P", 1000.0e6, _NH3_CRN, _SINGLE_OUT),

        # --- Saturation via (P,Q) ----------------------------------------
        ("sat_liquid_0p5MPa",   "P", 0.5e6, "Q", 0.0, _NH3_SL, _TWOPHASE_OUT),
        ("sat_vapor_0p5MPa",    "P", 0.5e6, "Q", 1.0, _NH3_SV, _TWOPHASE_OUT),
        ("sat_liquid_2MPa",     "P", 2.0e6, "Q", 0.0, _NH3_SL, _TWOPHASE_OUT),
        ("sat_vapor_2MPa",      "P", 2.0e6, "Q", 1.0, _NH3_SV, _TWOPHASE_OUT),
        ("twophase_Q30_2MPa",   "P", 2.0e6, "Q", 0.3, _NH3_TP, _TWOPHASE_OUT),
        ("sat_liquid_5MPa",     "P", 5.0e6, "Q", 0.0, _NH3_SL, _TWOPHASE_OUT),
        ("sat_vapor_5MPa",      "P", 5.0e6, "Q", 1.0, _NH3_SV, _TWOPHASE_OUT),

        # --- Saturation via (T,Q) ----------------------------------------
        ("sat_liquid_240K",     "T", 240.0, "Q", 0.0, _NH3_SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_240K",      "T", 240.0, "Q", 1.0, _NH3_SV, _TWOPHASE_OUT_TQ),
        ("twophase_Q50_300K",   "T", 300.0, "Q", 0.5, _NH3_TP, _TWOPHASE_OUT_TQ),
        ("sat_liquid_350K",     "T", 350.0, "Q", 0.0, _NH3_SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_350K",      "T", 350.0, "Q", 1.0, _NH3_SV, _TWOPHASE_OUT_TQ),
        ("sat_twophase_Q30_390K","T",390.0, "Q", 0.3, _NH3_TP, _TWOPHASE_OUT_TQ),
    ],
}

# ---------------------------------------------------------------------------
# Propane (Lemmon, McLinden & Wagner 2009, pure fluid) fluid spec — TASK-015
#
# Residual = power/exponential + Gaussian only (no GaoB, no nonanalytic
# critical-region terms), so the EOS is COMPLETE in the engine: no omitted term
# family and NO near-critical exclusion band.  CoolProp declares no melting line
# for propane.  Reference state is IIR (genuine assigned datum, like CO2):
# h = 200 kJ/kg, s = 1 kJ/(kg*K) for the saturated liquid at 273.15 K.
# ---------------------------------------------------------------------------

_C3_GAS = "gas"
_C3_LIQ = "liquid"
_C3_SCR = "supercritical"           # T >= Tc (369.89 K)
_C3_NT  = "near_triple_liquid"
_C3_CRN = "envelope_corner"
_C3_SL  = "saturation_liquid"
_C3_SV  = "saturation_vapor"
_C3_TP  = "two_phase"

PROPANE_SPEC = {
    "backend": "HEOS::n-Propane",
    "outputFile": "propane_lemmon2009_reference.json",
    # CoolProp "HEOS::n-Propane" default datum is IIR, folded into the EOS lead
    # constants a1,a2; native output and fixtures agree with no offset.  Genuine
    # ASSIGNED datum (unlike Nitrogen/Ammonia's reported values).
    "referenceState": {
        "convention":      "IIR",
        "description":     ("h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the "
                            "saturated liquid at 273.15 K (IIR reference); "
                            "CoolProp HEOS::n-Propane default datum, folded into "
                            "the ideal-gas lead constants a1,a2."),
        "referenceT_K":    273.15,
        "referenceP_Pa":   None,        # saturation pressure at 273.15 K
        "referencePhase":  "liquid",
        "assignedH_Jkg":   200000.0,
        "assignedS_JkgK":  1000.0,
        "source": (
            "CoolProp 7.2.0 HEOS::n-Propane default (IIR) reference state; EOS "
            "from Lemmon, McLinden & Wagner (2009), J. Chem. Eng. Data 54(12), "
            "3141-3180"
        ),
    },
    "nearZeroThresholds": {
        "T": 1.0,     # K
        "P": 100.0,   # Pa
        "D": 0.01,    # kg/m^3
        "H": 100.0,   # J/kg
        "S": 1.0,     # J/(kg*K)
        "U": 100.0,   # J/kg
        "C": 10.0,    # J/(kg*K)
    },
    "approvedAbsTol": {},
    "statePoints": [
        # --- Gas (sub- and super-ambient) --------------------------------
        ("gas_300K_0p1MPa",     "T",  300.0, "P", 0.1e6,    _C3_GAS, _SINGLE_OUT),
        ("gas_300K_1MPa",       "T",  300.0, "P", 1.0e6,    _C3_GAS, _SINGLE_OUT),
        ("gas_350K_2MPa",       "T",  350.0, "P", 2.0e6,    _C3_GAS, _SINGLE_OUT),
        ("hotgas_500K_5MPa",    "T",  500.0, "P", 5.0e6,    _C3_GAS, _SINGLE_OUT),
        ("hotgas_600K_10MPa",   "T",  600.0, "P", 10.0e6,   _C3_GAS, _SINGLE_OUT),
        ("hotgas_650K_50MPa",   "T",  650.0, "P", 50.0e6,   _C3_GAS, _SINGLE_OUT),

        # --- Compressed liquid (T < Tc) ----------------------------------
        ("liquid_250K_5MPa",    "T",  250.0, "P", 5.0e6,    _C3_LIQ, _SINGLE_OUT),
        ("liquid_300K_10MPa",   "T",  300.0, "P", 10.0e6,   _C3_LIQ, _SINGLE_OUT),
        ("liquid_350K_20MPa",   "T",  350.0, "P", 20.0e6,   _C3_LIQ, _SINGLE_OUT),
        ("near_triple_100K_3MPa","T", 100.0, "P", 3.0e6,    _C3_NT,  _SINGLE_OUT),

        # --- Supercritical (T >= Tc) -------------------------------------
        ("supercrit_380K_6MPa", "T",  380.0, "P", 6.0e6,    _C3_SCR, _SINGLE_OUT),
        ("supercrit_400K_10MPa","T",  400.0, "P", 10.0e6,   _C3_SCR, _SINGLE_OUT),
        ("supercrit_450K_30MPa","T",  450.0, "P", 30.0e6,   _C3_SCR, _SINGLE_OUT),

        # --- Full-range corners ------------------------------------------
        ("corner_650K_100MPa",  "T",  650.0, "P", 100.0e6,  _C3_CRN, _SINGLE_OUT),
        ("corner_300K_500MPa",  "T",  300.0, "P", 500.0e6,  _C3_CRN, _SINGLE_OUT),
        ("corner_600K_1000MPa", "T",  600.0, "P", 1000.0e6, _C3_CRN, _SINGLE_OUT),

        # --- Saturation via (P,Q) ----------------------------------------
        ("sat_liquid_0p5MPa",   "P", 0.5e6, "Q", 0.0, _C3_SL, _TWOPHASE_OUT),
        ("sat_vapor_0p5MPa",    "P", 0.5e6, "Q", 1.0, _C3_SV, _TWOPHASE_OUT),
        ("sat_liquid_1MPa",     "P", 1.0e6, "Q", 0.0, _C3_SL, _TWOPHASE_OUT),
        ("sat_vapor_1MPa",      "P", 1.0e6, "Q", 1.0, _C3_SV, _TWOPHASE_OUT),
        ("twophase_Q30_2MPa",   "P", 2.0e6, "Q", 0.3, _C3_TP, _TWOPHASE_OUT),
        ("sat_liquid_3MPa",     "P", 3.0e6, "Q", 0.0, _C3_SL, _TWOPHASE_OUT),
        ("sat_vapor_3MPa",      "P", 3.0e6, "Q", 1.0, _C3_SV, _TWOPHASE_OUT),

        # --- Saturation via (T,Q) ----------------------------------------
        ("sat_liquid_200K",     "T", 200.0, "Q", 0.0, _C3_SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_200K",      "T", 200.0, "Q", 1.0, _C3_SV, _TWOPHASE_OUT_TQ),
        ("twophase_Q50_280K",   "T", 280.0, "Q", 0.5, _C3_TP, _TWOPHASE_OUT_TQ),
        ("sat_liquid_330K",     "T", 330.0, "Q", 0.0, _C3_SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_330K",      "T", 330.0, "Q", 1.0, _C3_SV, _TWOPHASE_OUT_TQ),
        ("sat_twophase_Q30_355K","T",355.0, "Q", 0.3, _C3_TP, _TWOPHASE_OUT_TQ),
    ],
}

# ---------------------------------------------------------------------------
# Isobutane (Bucker & Wagner 2006, pure fluid) fluid spec — TASK-016
#
# Residual = power/exponential (23 terms) + Gaussian (2 terms) only (no GaoB, no
# nonanalytic critical-region terms), so the EOS is COMPLETE in the engine: no
# omitted term family and NO near-critical exclusion band.  CoolProp declares no
# melting line for isobutane.  Reference state is IIR (genuine assigned datum,
# like CO2/Propane): h = 200 kJ/kg, s = 1 kJ/(kg*K) for the saturated liquid at
# 273.15 K.  Note isobutane's pinned envelope is lower-pressure than the other
# framework fluids (T <= 575 K, P <= 35 MPa; Tc = 407.817 K, pc = 3.629 MPa).
# ---------------------------------------------------------------------------

_IB_GAS = "gas"
_IB_LIQ = "liquid"
_IB_SCR = "supercritical"           # T >= Tc (407.817 K)
_IB_NT  = "near_triple_liquid"
_IB_CRN = "envelope_corner"
_IB_SL  = "saturation_liquid"
_IB_SV  = "saturation_vapor"
_IB_TP  = "two_phase"

ISOBUTANE_SPEC = {
    "backend": "HEOS::IsoButane",
    "outputFile": "isobutane_buckerwagner2006_reference.json",
    # CoolProp "HEOS::IsoButane" default datum is IIR, carried by an
    # IdealGasHelmholtzEnthalpyEntropyOffset term folded into the EOS lead
    # constants a1,a2; native output and fixtures agree with no offset.  Genuine
    # ASSIGNED datum (unlike Nitrogen/Ammonia's reported values).
    "referenceState": {
        "convention":      "IIR",
        "description":     ("h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the "
                            "saturated liquid at 273.15 K (IIR reference); "
                            "CoolProp HEOS::IsoButane default datum, the "
                            "EnthalpyEntropyOffset folded into the ideal-gas "
                            "lead constants a1,a2."),
        "referenceT_K":    273.15,
        "referenceP_Pa":   None,        # saturation pressure at 273.15 K
        "referencePhase":  "liquid",
        "assignedH_Jkg":   200000.0,
        "assignedS_JkgK":  1000.0,
        "source": (
            "CoolProp 7.2.0 HEOS::IsoButane default (IIR) reference state; EOS "
            "from Bucker & Wagner (2006), J. Phys. Chem. Ref. Data 35(2), "
            "929-1019"
        ),
    },
    "nearZeroThresholds": {
        "T": 1.0,     # K
        "P": 100.0,   # Pa
        "D": 0.01,    # kg/m^3
        "H": 100.0,   # J/kg
        "S": 1.0,     # J/(kg*K)
        "U": 100.0,   # J/kg
        "C": 10.0,    # J/(kg*K)
    },
    "approvedAbsTol": {},
    "statePoints": [
        # --- Gas (sub- and super-ambient) --------------------------------
        ("gas_300K_0p1MPa",     "T",  300.0, "P", 0.1e6,    _IB_GAS, _SINGLE_OUT),
        ("gas_300K_0p3MPa",     "T",  300.0, "P", 0.3e6,    _IB_GAS, _SINGLE_OUT),
        ("gas_350K_1MPa",       "T",  350.0, "P", 1.0e6,    _IB_GAS, _SINGLE_OUT),
        ("hotgas_450K_2MPa",    "T",  450.0, "P", 2.0e6,    _IB_GAS, _SINGLE_OUT),
        ("hotgas_500K_5MPa",    "T",  500.0, "P", 5.0e6,    _IB_GAS, _SINGLE_OUT),
        ("hotgas_575K_10MPa",   "T",  575.0, "P", 10.0e6,   _IB_GAS, _SINGLE_OUT),

        # --- Compressed liquid (T < Tc) ----------------------------------
        ("liquid_250K_5MPa",    "T",  250.0, "P", 5.0e6,    _IB_LIQ, _SINGLE_OUT),
        ("liquid_300K_10MPa",   "T",  300.0, "P", 10.0e6,   _IB_LIQ, _SINGLE_OUT),
        ("liquid_350K_20MPa",   "T",  350.0, "P", 20.0e6,   _IB_LIQ, _SINGLE_OUT),
        ("near_triple_130K_3MPa","T", 130.0, "P", 3.0e6,    _IB_NT,  _SINGLE_OUT),

        # --- Supercritical (T >= Tc) -------------------------------------
        ("supercrit_410K_4MPa", "T",  410.0, "P", 4.0e6,    _IB_SCR, _SINGLE_OUT),
        ("supercrit_420K_10MPa","T",  420.0, "P", 10.0e6,   _IB_SCR, _SINGLE_OUT),
        ("supercrit_450K_30MPa","T",  450.0, "P", 30.0e6,   _IB_SCR, _SINGLE_OUT),

        # --- Full-range corners ------------------------------------------
        ("corner_575K_35MPa",   "T",  575.0, "P", 35.0e6,   _IB_CRN, _SINGLE_OUT),
        ("corner_300K_35MPa",   "T",  300.0, "P", 35.0e6,   _IB_CRN, _SINGLE_OUT),
        ("corner_200K_35MPa",   "T",  200.0, "P", 35.0e6,   _IB_CRN, _SINGLE_OUT),

        # --- Saturation via (P,Q) ----------------------------------------
        ("sat_liquid_0p3MPa",   "P", 0.3e6, "Q", 0.0, _IB_SL, _TWOPHASE_OUT),
        ("sat_vapor_0p3MPa",    "P", 0.3e6, "Q", 1.0, _IB_SV, _TWOPHASE_OUT),
        ("sat_liquid_1MPa",     "P", 1.0e6, "Q", 0.0, _IB_SL, _TWOPHASE_OUT),
        ("sat_vapor_1MPa",      "P", 1.0e6, "Q", 1.0, _IB_SV, _TWOPHASE_OUT),
        ("twophase_Q30_2MPa",   "P", 2.0e6, "Q", 0.3, _IB_TP, _TWOPHASE_OUT),
        ("sat_liquid_3MPa",     "P", 3.0e6, "Q", 0.0, _IB_SL, _TWOPHASE_OUT),
        ("sat_vapor_3MPa",      "P", 3.0e6, "Q", 1.0, _IB_SV, _TWOPHASE_OUT),

        # --- Saturation via (T,Q) ----------------------------------------
        ("sat_liquid_200K",     "T", 200.0, "Q", 0.0, _IB_SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_200K",      "T", 200.0, "Q", 1.0, _IB_SV, _TWOPHASE_OUT_TQ),
        ("twophase_Q50_300K",   "T", 300.0, "Q", 0.5, _IB_TP, _TWOPHASE_OUT_TQ),
        ("sat_liquid_360K",     "T", 360.0, "Q", 0.0, _IB_SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_360K",      "T", 360.0, "Q", 1.0, _IB_SV, _TWOPHASE_OUT_TQ),
        ("sat_twophase_Q30_390K","T",390.0, "Q", 0.3, _IB_TP, _TWOPHASE_OUT_TQ),
    ],
}

# ---------------------------------------------------------------------------
# R134a (Tillner-Roth & Baehr 1994, pure fluid) fluid spec — TASK-017
#
# Residual = power/exponential (21 terms) only (no Gaussian, no GaoB, no
# nonanalytic critical-region terms), so the EOS is COMPLETE in the engine: no
# omitted term family and NO near-critical exclusion band.  CoolProp declares no
# melting line for R134a.  Reference state is IIR (genuine assigned datum, like
# CO2/Propane/Isobutane): h = 200 kJ/kg, s = 1 kJ/(kg*K) for the saturated
# liquid at 273.15 K.  Note R134a's pinned envelope is lower-temperature/
# lower-pressure than the other framework fluids (T <= 455 K, P <= 70 MPa;
# Tc = 374.212 K, pc = 4.059 MPa).
# ---------------------------------------------------------------------------

_R134_GAS = "gas"
_R134_LIQ = "liquid"
_R134_SCR = "supercritical"           # T >= Tc (374.212 K)
_R134_NT  = "near_triple_liquid"
_R134_CRN = "envelope_corner"
_R134_SL  = "saturation_liquid"
_R134_SV  = "saturation_vapor"
_R134_TP  = "two_phase"

R134A_SPEC = {
    "backend": "HEOS::R134a",
    "outputFile": "r134a_tillnerroth1994_reference.json",
    # CoolProp "HEOS::R134a" default datum is IIR, carried directly by the EOS
    # lead constants a1,a2 (no separate EnthalpyEntropyOffset term); native
    # output and fixtures agree with no offset.  Genuine ASSIGNED datum (unlike
    # Nitrogen/Ammonia's reported values).
    "referenceState": {
        "convention":      "IIR",
        "description":     ("h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the "
                            "saturated liquid at 273.15 K (IIR reference); "
                            "CoolProp HEOS::R134a default datum, carried by the "
                            "ideal-gas lead constants a1,a2."),
        "referenceT_K":    273.15,
        "referenceP_Pa":   None,        # saturation pressure at 273.15 K
        "referencePhase":  "liquid",
        "assignedH_Jkg":   200000.0,
        "assignedS_JkgK":  1000.0,
        "source": (
            "CoolProp 7.2.0 HEOS::R134a default (IIR) reference state; EOS "
            "from Tillner-Roth & Baehr (1994), J. Phys. Chem. Ref. Data 23(5), "
            "657-729"
        ),
    },
    "nearZeroThresholds": {
        "T": 1.0,     # K
        "P": 100.0,   # Pa
        "D": 0.01,    # kg/m^3
        "H": 100.0,   # J/kg
        "S": 1.0,     # J/(kg*K)
        "U": 100.0,   # J/kg
        "C": 10.0,    # J/(kg*K)
    },
    "approvedAbsTol": {},
    "statePoints": [
        # --- Gas (superheated vapor, T < Tc, P < psat) -------------------
        ("gas_300K_0p1MPa",     "T",  300.0, "P", 0.1e6,    _R134_GAS, _SINGLE_OUT),
        ("gas_320K_0p5MPa",     "T",  320.0, "P", 0.5e6,    _R134_GAS, _SINGLE_OUT),
        ("gas_350K_1MPa",       "T",  350.0, "P", 1.0e6,    _R134_GAS, _SINGLE_OUT),

        # --- Compressed liquid (T < Tc, P > psat) ------------------------
        ("liquid_250K_5MPa",    "T",  250.0, "P", 5.0e6,    _R134_LIQ, _SINGLE_OUT),
        ("liquid_300K_10MPa",   "T",  300.0, "P", 10.0e6,   _R134_LIQ, _SINGLE_OUT),
        ("liquid_350K_20MPa",   "T",  350.0, "P", 20.0e6,   _R134_LIQ, _SINGLE_OUT),
        ("near_triple_180K_3MPa","T", 180.0, "P", 3.0e6,    _R134_NT,  _SINGLE_OUT),

        # --- Supercritical (T >= Tc = 374.212 K) -------------------------
        ("supercrit_380K_5MPa", "T",  380.0, "P", 5.0e6,    _R134_SCR, _SINGLE_OUT),
        ("supercrit_400K_10MPa","T",  400.0, "P", 10.0e6,   _R134_SCR, _SINGLE_OUT),
        ("supercrit_420K_30MPa","T",  420.0, "P", 30.0e6,   _R134_SCR, _SINGLE_OUT),

        # --- Full-range corners ------------------------------------------
        ("corner_455K_70MPa",   "T",  455.0, "P", 70.0e6,   _R134_CRN, _SINGLE_OUT),
        ("corner_300K_70MPa",   "T",  300.0, "P", 70.0e6,   _R134_CRN, _SINGLE_OUT),
        ("corner_200K_70MPa",   "T",  200.0, "P", 70.0e6,   _R134_CRN, _SINGLE_OUT),

        # --- Saturation via (P,Q) (pc ~ 4.059 MPa) -----------------------
        ("sat_liquid_0p3MPa",   "P", 0.3e6, "Q", 0.0, _R134_SL, _TWOPHASE_OUT),
        ("sat_vapor_0p3MPa",    "P", 0.3e6, "Q", 1.0, _R134_SV, _TWOPHASE_OUT),
        ("sat_liquid_1MPa",     "P", 1.0e6, "Q", 0.0, _R134_SL, _TWOPHASE_OUT),
        ("sat_vapor_1MPa",      "P", 1.0e6, "Q", 1.0, _R134_SV, _TWOPHASE_OUT),
        ("twophase_Q30_2MPa",   "P", 2.0e6, "Q", 0.3, _R134_TP, _TWOPHASE_OUT),
        ("sat_liquid_3MPa",     "P", 3.0e6, "Q", 0.0, _R134_SL, _TWOPHASE_OUT),
        ("sat_vapor_3MPa",      "P", 3.0e6, "Q", 1.0, _R134_SV, _TWOPHASE_OUT),

        # --- Saturation via (T,Q) (Tc = 374.212 K) -----------------------
        ("sat_liquid_200K",     "T", 200.0, "Q", 0.0, _R134_SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_200K",      "T", 200.0, "Q", 1.0, _R134_SV, _TWOPHASE_OUT_TQ),
        ("twophase_Q50_280K",   "T", 280.0, "Q", 0.5, _R134_TP, _TWOPHASE_OUT_TQ),
        ("sat_liquid_340K",     "T", 340.0, "Q", 0.0, _R134_SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_340K",      "T", 340.0, "Q", 1.0, _R134_SV, _TWOPHASE_OUT_TQ),
        ("sat_twophase_Q30_360K","T",360.0, "Q", 0.3, _R134_TP, _TWOPHASE_OUT_TQ),
    ],
}

# ---------------------------------------------------------------------------
# R32 (Tillner-Roth & Yokozeki 1997, pure fluid) fluid spec — TASK-018
#
# Residual = power/exponential (19 terms) only (no Gaussian, no GaoB, no
# nonanalytic critical-region terms), so the EOS is COMPLETE in the engine: no
# omitted term family and NO near-critical exclusion band.  CoolProp declares no
# melting line for R32.  Reference state is IIR (genuine assigned datum, like
# CO2/Propane/Isobutane/R134a): h = 200 kJ/kg, s = 1 kJ/(kg*K) for the saturated
# liquid at 273.15 K.  The EOS reduces on the critical point itself (Tc =
# 351.255 K, pc = 5.782 MPa), so the native dome reaches the true critical (no
# wider near-critical exclusion, contrast R134a).  Envelope: T <= 435 K,
# P <= 70 MPa.
# ---------------------------------------------------------------------------

_R32_GAS = "gas"
_R32_LIQ = "liquid"
_R32_SCR = "supercritical"           # T >= Tc (351.255 K)
_R32_NT  = "near_triple_liquid"
_R32_CRN = "envelope_corner"
_R32_SL  = "saturation_liquid"
_R32_SV  = "saturation_vapor"
_R32_TP  = "two_phase"

R32_SPEC = {
    "backend": "HEOS::R32",
    "outputFile": "r32_tillnerrothyokozeki1997_reference.json",
    # CoolProp "HEOS::R32" default datum is IIR, carried directly by the EOS lead
    # constants a1,a2 (no separate EnthalpyEntropyOffset term); native output and
    # fixtures agree with no offset.  Genuine ASSIGNED datum (unlike Nitrogen/
    # Ammonia's reported values).
    "referenceState": {
        "convention":      "IIR",
        "description":     ("h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the "
                            "saturated liquid at 273.15 K (IIR reference); "
                            "CoolProp HEOS::R32 default datum, carried by the "
                            "ideal-gas lead constants a1,a2."),
        "referenceT_K":    273.15,
        "referenceP_Pa":   None,        # saturation pressure at 273.15 K
        "referencePhase":  "liquid",
        "assignedH_Jkg":   200000.0,
        "assignedS_JkgK":  1000.0,
        "source": (
            "CoolProp 7.2.0 HEOS::R32 default (IIR) reference state; EOS "
            "from Tillner-Roth & Yokozeki (1997), J. Phys. Chem. Ref. Data "
            "26(6), 1273-1328"
        ),
    },
    "nearZeroThresholds": {
        "T": 1.0,     # K
        "P": 100.0,   # Pa
        "D": 0.01,    # kg/m^3
        "H": 100.0,   # J/kg
        "S": 1.0,     # J/(kg*K)
        "U": 100.0,   # J/kg
        "C": 10.0,    # J/(kg*K)
    },
    "approvedAbsTol": {},
    "statePoints": [
        # --- Gas (superheated vapor, T < Tc, P < psat) -------------------
        ("gas_280K_0p1MPa",     "T",  280.0, "P", 0.1e6,    _R32_GAS, _SINGLE_OUT),
        ("gas_300K_0p5MPa",     "T",  300.0, "P", 0.5e6,    _R32_GAS, _SINGLE_OUT),
        ("gas_330K_1MPa",       "T",  330.0, "P", 1.0e6,    _R32_GAS, _SINGLE_OUT),

        # --- Compressed liquid (T < Tc, P > psat) ------------------------
        ("liquid_240K_5MPa",    "T",  240.0, "P", 5.0e6,    _R32_LIQ, _SINGLE_OUT),
        ("liquid_280K_10MPa",   "T",  280.0, "P", 10.0e6,   _R32_LIQ, _SINGLE_OUT),
        ("liquid_320K_20MPa",   "T",  320.0, "P", 20.0e6,   _R32_LIQ, _SINGLE_OUT),
        ("near_triple_150K_3MPa","T", 150.0, "P", 3.0e6,    _R32_NT,  _SINGLE_OUT),

        # --- Supercritical (T >= Tc = 351.255 K) -------------------------
        ("supercrit_360K_6MPa", "T",  360.0, "P", 6.0e6,    _R32_SCR, _SINGLE_OUT),
        ("supercrit_400K_10MPa","T",  400.0, "P", 10.0e6,   _R32_SCR, _SINGLE_OUT),
        ("supercrit_420K_30MPa","T",  420.0, "P", 30.0e6,   _R32_SCR, _SINGLE_OUT),

        # --- Full-range corners ------------------------------------------
        ("corner_435K_70MPa",   "T",  435.0, "P", 70.0e6,   _R32_CRN, _SINGLE_OUT),
        ("corner_280K_70MPa",   "T",  280.0, "P", 70.0e6,   _R32_CRN, _SINGLE_OUT),
        ("corner_150K_70MPa",   "T",  150.0, "P", 70.0e6,   _R32_CRN, _SINGLE_OUT),

        # --- Saturation via (P,Q) (pc ~ 5.782 MPa) -----------------------
        ("sat_liquid_0p3MPa",   "P", 0.3e6, "Q", 0.0, _R32_SL, _TWOPHASE_OUT),
        ("sat_vapor_0p3MPa",    "P", 0.3e6, "Q", 1.0, _R32_SV, _TWOPHASE_OUT),
        ("sat_liquid_1MPa",     "P", 1.0e6, "Q", 0.0, _R32_SL, _TWOPHASE_OUT),
        ("sat_vapor_1MPa",      "P", 1.0e6, "Q", 1.0, _R32_SV, _TWOPHASE_OUT),
        ("twophase_Q30_2MPa",   "P", 2.0e6, "Q", 0.3, _R32_TP, _TWOPHASE_OUT),
        ("sat_liquid_4MPa",     "P", 4.0e6, "Q", 0.0, _R32_SL, _TWOPHASE_OUT),
        ("sat_vapor_4MPa",      "P", 4.0e6, "Q", 1.0, _R32_SV, _TWOPHASE_OUT),

        # --- Saturation via (T,Q) (Tc = 351.255 K) -----------------------
        ("sat_liquid_180K",     "T", 180.0, "Q", 0.0, _R32_SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_180K",      "T", 180.0, "Q", 1.0, _R32_SV, _TWOPHASE_OUT_TQ),
        ("twophase_Q50_260K",   "T", 260.0, "Q", 0.5, _R32_TP, _TWOPHASE_OUT_TQ),
        ("sat_liquid_320K",     "T", 320.0, "Q", 0.0, _R32_SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_320K",      "T", 320.0, "Q", 1.0, _R32_SV, _TWOPHASE_OUT_TQ),
        ("sat_twophase_Q30_340K","T",340.0, "Q", 0.3, _R32_TP, _TWOPHASE_OUT_TQ),
    ],
}

# ---------------------------------------------------------------------------
# R1234yf (Richter, McLinden & Lemmon 2011, pure fluid) fluid spec — TASK-019
#
# Residual = power/exponential (10 terms) + Gaussian (5 terms); no GaoB, no
# nonanalytic critical-region terms.  Both families are supported by the engine,
# so the EOS is COMPLETE: no omitted term family and NO near-critical exclusion
# band.  CoolProp declares no melting line for R1234yf.  Reference state is IIR
# (genuine assigned datum, like CO2\Propane\Isobutane\R134a\R32): h = 200 kJ/kg,
# s = 1 kJ/(kg*K) for the saturated liquid at 273.15 K.  The EOS reduces on the
# critical point itself (Tc = 367.85 K, pc = 3.3822 MPa), so the native dome
# reaches the true critical (no wider near-critical exclusion, like R32, contrast
# R134a).  Envelope: 220 K <= T <= 410 K, P <= 30 MPa.
# ---------------------------------------------------------------------------

_YF_GAS = "gas"
_YF_LIQ = "liquid"
_YF_SCR = "supercritical"            # T >= Tc (367.85 K)
_YF_NT  = "near_triple_liquid"
_YF_CRN = "envelope_corner"
_YF_SL  = "saturation_liquid"
_YF_SV  = "saturation_vapor"
_YF_TP  = "two_phase"

R1234YF_SPEC = {
    "backend": "HEOS::R1234yf",
    "outputFile": "r1234yf_richtermclindenlemmon2011_reference.json",
    # CoolProp "HEOS::R1234yf" default datum is IIR, carried directly by the EOS
    # lead constants a1,a2 (no separate EnthalpyEntropyOffset term); native output
    # and fixtures agree with no offset.  Genuine ASSIGNED datum (unlike Nitrogen/
    # Ammonia's reported values).
    "referenceState": {
        "convention":      "IIR",
        "description":     ("h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the "
                            "saturated liquid at 273.15 K (IIR reference); "
                            "CoolProp HEOS::R1234yf default datum, carried by the "
                            "ideal-gas lead constants a1,a2."),
        "referenceT_K":    273.15,
        "referenceP_Pa":   None,        # saturation pressure at 273.15 K
        "referencePhase":  "liquid",
        "assignedH_Jkg":   200000.0,
        "assignedS_JkgK":  1000.0,
        "source": (
            "CoolProp 7.2.0 HEOS::R1234yf default (IIR) reference state; EOS "
            "from Richter, McLinden & Lemmon (2011), J. Chem. Eng. Data "
            "56(7), 3254-3264"
        ),
    },
    "nearZeroThresholds": {
        "T": 1.0,     # K
        "P": 100.0,   # Pa
        "D": 0.01,    # kg/m^3
        "H": 100.0,   # J/kg
        "S": 1.0,     # J/(kg*K)
        "U": 100.0,   # J/kg
        "C": 10.0,    # J/(kg*K)
    },
    "approvedAbsTol": {},
    "statePoints": [
        # --- Gas (superheated vapor, T < Tc, P < psat) -------------------
        ("gas_240K_0p1MPa",     "T",  240.0, "P", 0.1e6,    _YF_GAS, _SINGLE_OUT),
        ("gas_300K_0p5MPa",     "T",  300.0, "P", 0.5e6,    _YF_GAS, _SINGLE_OUT),
        ("gas_330K_1MPa",       "T",  330.0, "P", 1.0e6,    _YF_GAS, _SINGLE_OUT),

        # --- Compressed liquid (T < Tc, P > psat) ------------------------
        ("liquid_230K_5MPa",    "T",  230.0, "P", 5.0e6,    _YF_LIQ, _SINGLE_OUT),
        ("liquid_280K_10MPa",   "T",  280.0, "P", 10.0e6,   _YF_LIQ, _SINGLE_OUT),
        ("liquid_340K_20MPa",   "T",  340.0, "P", 20.0e6,   _YF_LIQ, _SINGLE_OUT),
        ("near_triple_222K_3MPa","T", 222.0, "P", 3.0e6,    _YF_NT,  _SINGLE_OUT),

        # --- Supercritical (T >= Tc = 367.85 K) --------------------------
        ("supercrit_370K_4MPa", "T",  370.0, "P", 4.0e6,    _YF_SCR, _SINGLE_OUT),
        ("supercrit_390K_10MPa","T",  390.0, "P", 10.0e6,   _YF_SCR, _SINGLE_OUT),
        ("supercrit_405K_30MPa","T",  405.0, "P", 30.0e6,   _YF_SCR, _SINGLE_OUT),

        # --- Full-range corners ------------------------------------------
        ("corner_410K_30MPa",   "T",  410.0, "P", 30.0e6,   _YF_CRN, _SINGLE_OUT),
        ("corner_280K_30MPa",   "T",  280.0, "P", 30.0e6,   _YF_CRN, _SINGLE_OUT),
        ("corner_222K_30MPa",   "T",  222.0, "P", 30.0e6,   _YF_CRN, _SINGLE_OUT),

        # --- Saturation via (P,Q) (pc ~ 3.3822 MPa) ----------------------
        ("sat_liquid_0p2MPa",   "P", 0.2e6, "Q", 0.0, _YF_SL, _TWOPHASE_OUT),
        ("sat_vapor_0p2MPa",    "P", 0.2e6, "Q", 1.0, _YF_SV, _TWOPHASE_OUT),
        ("sat_liquid_1MPa",     "P", 1.0e6, "Q", 0.0, _YF_SL, _TWOPHASE_OUT),
        ("sat_vapor_1MPa",      "P", 1.0e6, "Q", 1.0, _YF_SV, _TWOPHASE_OUT),
        ("twophase_Q30_1p5MPa", "P", 1.5e6, "Q", 0.3, _YF_TP, _TWOPHASE_OUT),
        ("sat_liquid_2p5MPa",   "P", 2.5e6, "Q", 0.0, _YF_SL, _TWOPHASE_OUT),
        ("sat_vapor_2p5MPa",    "P", 2.5e6, "Q", 1.0, _YF_SV, _TWOPHASE_OUT),

        # --- Saturation via (T,Q) (Tc = 367.85 K) ------------------------
        ("sat_liquid_240K",     "T", 240.0, "Q", 0.0, _YF_SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_240K",      "T", 240.0, "Q", 1.0, _YF_SV, _TWOPHASE_OUT_TQ),
        ("twophase_Q50_280K",   "T", 280.0, "Q", 0.5, _YF_TP, _TWOPHASE_OUT_TQ),
        ("sat_liquid_330K",     "T", 330.0, "Q", 0.0, _YF_SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_330K",      "T", 330.0, "Q", 1.0, _YF_SV, _TWOPHASE_OUT_TQ),
        ("sat_twophase_Q30_350K","T",350.0, "Q", 0.3, _YF_TP, _TWOPHASE_OUT_TQ),
    ],
}

# ---------------------------------------------------------------------------
# R22 (Kamei, Beyerlein & Jacobsen 1995, pure fluid) fluid spec — TASK-024
#
# Residual = power/exponential (35 terms) only (no Gaussian, no GaoB, no
# nonanalytic critical-region terms), so the EOS is COMPLETE in the engine: no
# omitted term family and NO near-critical exclusion band.  CoolProp declares no
# melting line for R22.  Reference state is IIR (genuine assigned datum, like
# CO2/Propane/Isobutane/R134a/R32): h = 200 kJ/kg, s = 1 kJ/(kg*K) for the
# saturated liquid at 273.15 K.  The EOS reduces on the critical point itself
# (Tc = 369.295 K, pc = 4.990 MPa), so the native dome reaches the true critical
# (no wider near-critical exclusion, like R32, contrast R134a).  Envelope:
# 115.73 K <= T <= 550 K, P <= 60 MPa.
# ---------------------------------------------------------------------------

_R22_GAS = "gas"
_R22_LIQ = "liquid"
_R22_SCR = "supercritical"           # T >= Tc (369.295 K)
_R22_NT  = "near_triple_liquid"
_R22_CRN = "envelope_corner"
_R22_SL  = "saturation_liquid"
_R22_SV  = "saturation_vapor"
_R22_TP  = "two_phase"

R22_SPEC = {
    "backend": "HEOS::R22",
    "outputFile": "r22_kameibeyerleinjacobsen1995_reference.json",
    # CoolProp "HEOS::R22" default datum is IIR, carried by the ideal-gas lead
    # and EnthalpyEntropyOffset constants; native output and fixtures agree with
    # no offset.  Genuine ASSIGNED datum (unlike Nitrogen/Ammonia's reported
    # values).
    "referenceState": {
        "convention":      "IIR",
        "description":     ("h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the "
                            "saturated liquid at 273.15 K (IIR reference); "
                            "CoolProp HEOS::R22 default datum, carried by the "
                            "ideal-gas lead and EnthalpyEntropyOffset constants."),
        "referenceT_K":    273.15,
        "referenceP_Pa":   None,        # saturation pressure at 273.15 K
        "referencePhase":  "liquid",
        "assignedH_Jkg":   200000.0,
        "assignedS_JkgK":  1000.0,
        "source": (
            "CoolProp 7.2.0 HEOS::R22 default (IIR) reference state; EOS "
            "from Kamei, Beyerlein & Jacobsen (1995), Int. J. Thermophys. "
            "16(5), 1155-1164"
        ),
    },
    "nearZeroThresholds": {
        "T": 1.0,     # K
        "P": 100.0,   # Pa
        "D": 0.01,    # kg/m^3
        "H": 100.0,   # J/kg
        "S": 1.0,     # J/(kg*K)
        "U": 100.0,   # J/kg
        "C": 10.0,    # J/(kg*K)
    },
    "approvedAbsTol": {},
    "statePoints": [
        # --- Gas (superheated vapor, T < Tc, P < psat) -------------------
        ("gas_250K_0p1MPa",     "T",  250.0, "P", 0.1e6,    _R22_GAS, _SINGLE_OUT),
        ("gas_300K_0p5MPa",     "T",  300.0, "P", 0.5e6,    _R22_GAS, _SINGLE_OUT),
        ("gas_350K_1MPa",       "T",  350.0, "P", 1.0e6,    _R22_GAS, _SINGLE_OUT),

        # --- Compressed liquid (T < Tc, P > psat) ------------------------
        ("liquid_240K_5MPa",    "T",  240.0, "P", 5.0e6,    _R22_LIQ, _SINGLE_OUT),
        ("liquid_300K_10MPa",   "T",  300.0, "P", 10.0e6,   _R22_LIQ, _SINGLE_OUT),
        ("liquid_350K_20MPa",   "T",  350.0, "P", 20.0e6,   _R22_LIQ, _SINGLE_OUT),
        ("near_triple_120K_3MPa","T", 120.0, "P", 3.0e6,    _R22_NT,  _SINGLE_OUT),

        # --- Supercritical (T >= Tc = 369.295 K) -------------------------
        ("supercrit_375K_6MPa", "T",  375.0, "P", 6.0e6,    _R22_SCR, _SINGLE_OUT),
        ("supercrit_400K_10MPa","T",  400.0, "P", 10.0e6,   _R22_SCR, _SINGLE_OUT),
        ("supercrit_450K_30MPa","T",  450.0, "P", 30.0e6,   _R22_SCR, _SINGLE_OUT),

        # --- Full-range corners ------------------------------------------
        ("corner_550K_60MPa",   "T",  550.0, "P", 60.0e6,   _R22_CRN, _SINGLE_OUT),
        ("corner_300K_60MPa",   "T",  300.0, "P", 60.0e6,   _R22_CRN, _SINGLE_OUT),
        ("corner_120K_60MPa",   "T",  120.0, "P", 60.0e6,   _R22_CRN, _SINGLE_OUT),

        # --- Saturation via (P,Q) (pc ~ 4.990 MPa) -----------------------
        ("sat_liquid_0p3MPa",   "P", 0.3e6, "Q", 0.0, _R22_SL, _TWOPHASE_OUT),
        ("sat_vapor_0p3MPa",    "P", 0.3e6, "Q", 1.0, _R22_SV, _TWOPHASE_OUT),
        ("sat_liquid_1MPa",     "P", 1.0e6, "Q", 0.0, _R22_SL, _TWOPHASE_OUT),
        ("sat_vapor_1MPa",      "P", 1.0e6, "Q", 1.0, _R22_SV, _TWOPHASE_OUT),
        ("twophase_Q30_2MPa",   "P", 2.0e6, "Q", 0.3, _R22_TP, _TWOPHASE_OUT),
        ("sat_liquid_4MPa",     "P", 4.0e6, "Q", 0.0, _R22_SL, _TWOPHASE_OUT),
        ("sat_vapor_4MPa",      "P", 4.0e6, "Q", 1.0, _R22_SV, _TWOPHASE_OUT),

        # --- Saturation via (T,Q) (Tc = 369.295 K) -----------------------
        ("sat_liquid_180K",     "T", 180.0, "Q", 0.0, _R22_SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_180K",      "T", 180.0, "Q", 1.0, _R22_SV, _TWOPHASE_OUT_TQ),
        ("twophase_Q50_270K",   "T", 270.0, "Q", 0.5, _R22_TP, _TWOPHASE_OUT_TQ),
        ("sat_liquid_330K",     "T", 330.0, "Q", 0.0, _R22_SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_330K",      "T", 330.0, "Q", 1.0, _R22_SV, _TWOPHASE_OUT_TQ),
        ("sat_twophase_Q30_360K","T",360.0, "Q", 0.3, _R22_TP, _TWOPHASE_OUT_TQ),
    ],
}

# ---------------------------------------------------------------------------
# R12 (Marx, Pruss & Wagner 1992, pure fluid) fluid spec — TASK-025
#
# Residual = power/exponential (22 terms) only (no Gaussian, no GaoB, no
# nonanalytic critical-region terms), so the EOS is COMPLETE in the engine: no
# omitted term family and NO near-critical exclusion band.  CoolProp declares no
# melting line for R12.  Reference state is IIR (genuine assigned datum, like
# CO2/Propane/Isobutane/R134a/R32/R22): h = 200 kJ/kg, s = 1 kJ/(kg*K) for the
# saturated liquid at 273.15 K.  The EOS reduces on the critical point itself
# (Tc = 385.12 K, pc = 4.1361 MPa), so the native dome reaches the true critical
# (no wider near-critical exclusion, like R32, contrast R134a).  Envelope:
# 116.099 K <= T <= 525 K, P <= 200 MPa.
# ---------------------------------------------------------------------------

_R12_GAS = "gas"
_R12_LIQ = "liquid"
_R12_SCR = "supercritical"           # T >= Tc (385.12 K)
_R12_NT  = "near_triple_liquid"
_R12_CRN = "envelope_corner"
_R12_SL  = "saturation_liquid"
_R12_SV  = "saturation_vapor"
_R12_TP  = "two_phase"

R12_SPEC = {
    "backend": "HEOS::R12",
    "outputFile": "r12_marxprusswagner1992_reference.json",
    # CoolProp "HEOS::R12" default datum is IIR, carried by the ideal-gas lead
    # and EnthalpyEntropyOffset constants; native output and fixtures agree with
    # no offset.  Genuine ASSIGNED datum (unlike Nitrogen/Ammonia's reported
    # values).
    "referenceState": {
        "convention":      "IIR",
        "description":     ("h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the "
                            "saturated liquid at 273.15 K (IIR reference); "
                            "CoolProp HEOS::R12 default datum, carried by the "
                            "ideal-gas lead and EnthalpyEntropyOffset constants."),
        "referenceT_K":    273.15,
        "referenceP_Pa":   None,        # saturation pressure at 273.15 K
        "referencePhase":  "liquid",
        "assignedH_Jkg":   200000.0,
        "assignedS_JkgK":  1000.0,
        "source": (
            "CoolProp 7.2.0 HEOS::R12 default (IIR) reference state; EOS "
            "from Marx, Pruss & Wagner (1992), VDI Fortschritt-Berichte, "
            "Reihe 19, Nr. 57"
        ),
    },
    "nearZeroThresholds": {
        "T": 1.0,     # K
        "P": 100.0,   # Pa
        "D": 0.01,    # kg/m^3
        "H": 100.0,   # J/kg
        "S": 1.0,     # J/(kg*K)
        "U": 100.0,   # J/kg
        "C": 10.0,    # J/(kg*K)
    },
    "approvedAbsTol": {},
    "statePoints": [
        # --- Gas (superheated vapor, T < Tc, P < psat) -------------------
        ("gas_280K_0p1MPa",     "T",  280.0, "P", 0.1e6,    _R12_GAS, _SINGLE_OUT),
        ("gas_320K_0p5MPa",     "T",  320.0, "P", 0.5e6,    _R12_GAS, _SINGLE_OUT),
        ("gas_360K_1MPa",       "T",  360.0, "P", 1.0e6,    _R12_GAS, _SINGLE_OUT),

        # --- Compressed liquid (T < Tc, P > psat) ------------------------
        ("liquid_250K_5MPa",    "T",  250.0, "P", 5.0e6,    _R12_LIQ, _SINGLE_OUT),
        ("liquid_300K_10MPa",   "T",  300.0, "P", 10.0e6,   _R12_LIQ, _SINGLE_OUT),
        ("liquid_360K_20MPa",   "T",  360.0, "P", 20.0e6,   _R12_LIQ, _SINGLE_OUT),
        ("near_triple_120K_5MPa","T", 120.0, "P", 5.0e6,    _R12_NT,  _SINGLE_OUT),

        # --- Supercritical (T >= Tc = 385.12 K) --------------------------
        ("supercrit_390K_6MPa", "T",  390.0, "P", 6.0e6,    _R12_SCR, _SINGLE_OUT),
        ("supercrit_420K_10MPa","T",  420.0, "P", 10.0e6,   _R12_SCR, _SINGLE_OUT),
        ("supercrit_470K_30MPa","T",  470.0, "P", 30.0e6,   _R12_SCR, _SINGLE_OUT),

        # --- Full-range corners ------------------------------------------
        ("corner_525K_100MPa",  "T",  525.0, "P", 100.0e6,  _R12_CRN, _SINGLE_OUT),
        ("corner_300K_200MPa",  "T",  300.0, "P", 200.0e6,  _R12_CRN, _SINGLE_OUT),
        ("corner_120K_100MPa",  "T",  120.0, "P", 100.0e6,  _R12_CRN, _SINGLE_OUT),

        # --- Saturation via (P,Q) (pc ~ 4.136 MPa) -----------------------
        ("sat_liquid_0p1MPa",   "P", 0.1e6, "Q", 0.0, _R12_SL, _TWOPHASE_OUT),
        ("sat_vapor_0p1MPa",    "P", 0.1e6, "Q", 1.0, _R12_SV, _TWOPHASE_OUT),
        ("sat_liquid_0p5MPa",   "P", 0.5e6, "Q", 0.0, _R12_SL, _TWOPHASE_OUT),
        ("sat_vapor_0p5MPa",    "P", 0.5e6, "Q", 1.0, _R12_SV, _TWOPHASE_OUT),
        ("twophase_Q30_1p5MPa", "P", 1.5e6, "Q", 0.3, _R12_TP, _TWOPHASE_OUT),
        ("sat_liquid_3MPa",     "P", 3.0e6, "Q", 0.0, _R12_SL, _TWOPHASE_OUT),
        ("sat_vapor_3MPa",      "P", 3.0e6, "Q", 1.0, _R12_SV, _TWOPHASE_OUT),

        # --- Saturation via (T,Q) (Tc = 385.12 K) ------------------------
        ("sat_liquid_180K",     "T", 180.0, "Q", 0.0, _R12_SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_180K",      "T", 180.0, "Q", 1.0, _R12_SV, _TWOPHASE_OUT_TQ),
        ("twophase_Q50_280K",   "T", 280.0, "Q", 0.5, _R12_TP, _TWOPHASE_OUT_TQ),
        ("sat_liquid_340K",     "T", 340.0, "Q", 0.0, _R12_SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_340K",      "T", 340.0, "Q", 1.0, _R12_SV, _TWOPHASE_OUT_TQ),
        ("sat_twophase_Q30_375K","T",375.0, "Q", 0.3, _R12_TP, _TWOPHASE_OUT_TQ),
    ],
}

# ---------------------------------------------------------------------------
# R143a (Lemmon & Jacobsen 2000, pure fluid) fluid spec — TASK-026
#
# Residual = power/exponential (17 terms) only (no Gaussian, no GaoB, no
# nonanalytic critical-region terms), so the EOS is COMPLETE in the engine: no
# omitted term family and NO near-critical exclusion band.  CoolProp declares no
# melting line for R143a.  Reference state is IIR (genuine assigned datum, like
# CO2/Propane/Isobutane/R134a/R32/R22/R12): h = 200 kJ/kg, s = 1 kJ/(kg*K) for
# the saturated liquid at 273.15 K.  The EOS reduces on the critical point itself
# (Tc = 345.857 K, pc = 3.761 MPa), so the native dome reaches the true critical
# (no wider near-critical exclusion, like R32, contrast R134a).  Envelope:
# 161.34 K <= T <= 650 K, P <= 150 MPa.
# ---------------------------------------------------------------------------

_R143A_GAS = "gas"
_R143A_LIQ = "liquid"
_R143A_SCR = "supercritical"         # T >= Tc (345.857 K)
_R143A_NT  = "near_triple_liquid"
_R143A_CRN = "envelope_corner"
_R143A_SL  = "saturation_liquid"
_R143A_SV  = "saturation_vapor"
_R143A_TP  = "two_phase"

R143A_SPEC = {
    "backend": "HEOS::R143a",
    "outputFile": "r143a_lemmonjacobsen2000_reference.json",
    # CoolProp "HEOS::R143a" default datum is IIR, carried by the ideal-gas lead
    # and EnthalpyEntropyOffset constants; native output and fixtures agree with
    # no offset.  Genuine ASSIGNED datum (unlike Nitrogen/Ammonia's reported
    # values).
    "referenceState": {
        "convention":      "IIR",
        "description":     ("h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the "
                            "saturated liquid at 273.15 K (IIR reference); "
                            "CoolProp HEOS::R143a default datum, carried by the "
                            "ideal-gas lead and EnthalpyEntropyOffset constants."),
        "referenceT_K":    273.15,
        "referenceP_Pa":   None,        # saturation pressure at 273.15 K
        "referencePhase":  "liquid",
        "assignedH_Jkg":   200000.0,
        "assignedS_JkgK":  1000.0,
        "source": (
            "CoolProp 7.2.0 HEOS::R143a default (IIR) reference state; EOS "
            "from Lemmon & Jacobsen (2000), J. Phys. Chem. Ref. Data 29(4), "
            "521-552"
        ),
    },
    "nearZeroThresholds": {
        "T": 1.0,     # K
        "P": 100.0,   # Pa
        "D": 0.01,    # kg/m^3
        "H": 100.0,   # J/kg
        "S": 1.0,     # J/(kg*K)
        "U": 100.0,   # J/kg
        "C": 10.0,    # J/(kg*K)
    },
    "approvedAbsTol": {},
    "statePoints": [
        # --- Gas (superheated vapor, T < Tc, P < psat) -------------------
        ("gas_260K_0p1MPa",     "T",  260.0, "P", 0.1e6,    _R143A_GAS, _SINGLE_OUT),
        ("gas_300K_0p5MPa",     "T",  300.0, "P", 0.5e6,    _R143A_GAS, _SINGLE_OUT),
        ("gas_330K_1MPa",       "T",  330.0, "P", 1.0e6,    _R143A_GAS, _SINGLE_OUT),

        # --- Compressed liquid (T < Tc, P > psat) ------------------------
        ("liquid_220K_5MPa",    "T",  220.0, "P", 5.0e6,    _R143A_LIQ, _SINGLE_OUT),
        ("liquid_280K_10MPa",   "T",  280.0, "P", 10.0e6,   _R143A_LIQ, _SINGLE_OUT),
        ("liquid_330K_20MPa",   "T",  330.0, "P", 20.0e6,   _R143A_LIQ, _SINGLE_OUT),
        ("near_triple_165K_5MPa","T", 165.0, "P", 5.0e6,    _R143A_NT,  _SINGLE_OUT),

        # --- Supercritical (T >= Tc = 345.857 K) -------------------------
        ("supercrit_350K_5MPa", "T",  350.0, "P", 5.0e6,    _R143A_SCR, _SINGLE_OUT),
        ("supercrit_400K_10MPa","T",  400.0, "P", 10.0e6,   _R143A_SCR, _SINGLE_OUT),
        ("supercrit_500K_30MPa","T",  500.0, "P", 30.0e6,   _R143A_SCR, _SINGLE_OUT),

        # --- Full-range corners ------------------------------------------
        ("corner_650K_100MPa",  "T",  650.0, "P", 100.0e6,  _R143A_CRN, _SINGLE_OUT),
        ("corner_300K_150MPa",  "T",  300.0, "P", 150.0e6,  _R143A_CRN, _SINGLE_OUT),
        ("corner_165K_100MPa",  "T",  165.0, "P", 100.0e6,  _R143A_CRN, _SINGLE_OUT),

        # --- Saturation via (P,Q) (pc ~ 3.761 MPa) -----------------------
        ("sat_liquid_0p1MPa",   "P", 0.1e6, "Q", 0.0, _R143A_SL, _TWOPHASE_OUT),
        ("sat_vapor_0p1MPa",    "P", 0.1e6, "Q", 1.0, _R143A_SV, _TWOPHASE_OUT),
        ("sat_liquid_0p5MPa",   "P", 0.5e6, "Q", 0.0, _R143A_SL, _TWOPHASE_OUT),
        ("sat_vapor_0p5MPa",    "P", 0.5e6, "Q", 1.0, _R143A_SV, _TWOPHASE_OUT),
        ("twophase_Q30_1p5MPa", "P", 1.5e6, "Q", 0.3, _R143A_TP, _TWOPHASE_OUT),
        ("sat_liquid_3MPa",     "P", 3.0e6, "Q", 0.0, _R143A_SL, _TWOPHASE_OUT),
        ("sat_vapor_3MPa",      "P", 3.0e6, "Q", 1.0, _R143A_SV, _TWOPHASE_OUT),

        # --- Saturation via (T,Q) (Tc = 345.857 K) -----------------------
        ("sat_liquid_180K",     "T", 180.0, "Q", 0.0, _R143A_SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_180K",      "T", 180.0, "Q", 1.0, _R143A_SV, _TWOPHASE_OUT_TQ),
        ("twophase_Q50_260K",   "T", 260.0, "Q", 0.5, _R143A_TP, _TWOPHASE_OUT_TQ),
        ("sat_liquid_320K",     "T", 320.0, "Q", 0.0, _R143A_SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_320K",      "T", 320.0, "Q", 1.0, _R143A_SV, _TWOPHASE_OUT_TQ),
        ("sat_twophase_Q30_340K","T",340.0, "Q", 0.3, _R143A_TP, _TWOPHASE_OUT_TQ),
    ],
}

# ---------------------------------------------------------------------------
# R152a (Outcalt & McLinden 1996, pure fluid) fluid spec — TASK-027
#
# Residual = power/exponential (40 terms) only (no Gaussian, no GaoB, no
# nonanalytic critical-region terms), so the EOS is COMPLETE in the engine: no
# omitted term family and NO near-critical exclusion band.  CoolProp declares no
# melting line for R152a.  Reference state is IIR (genuine assigned datum, like
# CO2/Propane/Isobutane/R134a/R32/R22/R12/R143a): h = 200 kJ/kg, s = 1 kJ/(kg*K)
# for the saturated liquid at 273.15 K.  The EOS reduces on the critical point
# itself (Tc = 386.411 K, pc = 4.52 MPa), so the native dome reaches the true
# critical (no wider near-critical exclusion, like R32, contrast R134a).
# Envelope: 154.56 K <= T <= 500 K, P <= 58 MPa.
# ---------------------------------------------------------------------------

_R152A_GAS = "gas"
_R152A_LIQ = "liquid"
_R152A_SCR = "supercritical"         # T >= Tc (386.411 K)
_R152A_NT  = "near_triple_liquid"
_R152A_CRN = "envelope_corner"
_R152A_SL  = "saturation_liquid"
_R152A_SV  = "saturation_vapor"
_R152A_TP  = "two_phase"

R152A_SPEC = {
    "backend": "HEOS::R152a",
    "outputFile": "r152a_outcaltmclinden1996_reference.json",
    # CoolProp "HEOS::R152a" default datum is IIR, carried by the ideal-gas lead
    # and EnthalpyEntropyOffset constants; native output and fixtures agree with
    # no offset.  Genuine ASSIGNED datum (unlike Nitrogen/Ammonia's reported
    # values).
    "referenceState": {
        "convention":      "IIR",
        "description":     ("h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the "
                            "saturated liquid at 273.15 K (IIR reference); "
                            "CoolProp HEOS::R152a default datum, carried by the "
                            "ideal-gas lead and EnthalpyEntropyOffset constants."),
        "referenceT_K":    273.15,
        "referenceP_Pa":   None,        # saturation pressure at 273.15 K
        "referencePhase":  "liquid",
        "assignedH_Jkg":   200000.0,
        "assignedS_JkgK":  1000.0,
        "source": (
            "CoolProp 7.2.0 HEOS::R152a default (IIR) reference state; EOS "
            "from Outcalt & McLinden (1996), J. Phys. Chem. Ref. Data 25(2), "
            "605-636"
        ),
    },
    "nearZeroThresholds": {
        "T": 1.0,     # K
        "P": 100.0,   # Pa
        "D": 0.01,    # kg/m^3
        "H": 100.0,   # J/kg
        "S": 1.0,     # J/(kg*K)
        "U": 100.0,   # J/kg
        "C": 10.0,    # J/(kg*K)
    },
    "approvedAbsTol": {},
    "statePoints": [
        # --- Gas (superheated vapor, T < Tc, P < psat) -------------------
        ("gas_280K_0p1MPa",     "T",  280.0, "P", 0.1e6,    _R152A_GAS, _SINGLE_OUT),
        ("gas_320K_0p5MPa",     "T",  320.0, "P", 0.5e6,    _R152A_GAS, _SINGLE_OUT),
        ("gas_360K_1MPa",       "T",  360.0, "P", 1.0e6,    _R152A_GAS, _SINGLE_OUT),

        # --- Compressed liquid (T < Tc, P > psat) ------------------------
        ("liquid_250K_5MPa",    "T",  250.0, "P", 5.0e6,    _R152A_LIQ, _SINGLE_OUT),
        ("liquid_300K_10MPa",   "T",  300.0, "P", 10.0e6,   _R152A_LIQ, _SINGLE_OUT),
        ("liquid_360K_20MPa",   "T",  360.0, "P", 20.0e6,   _R152A_LIQ, _SINGLE_OUT),
        ("near_triple_160K_5MPa","T", 160.0, "P", 5.0e6,    _R152A_NT,  _SINGLE_OUT),

        # --- Supercritical (T >= Tc = 386.411 K) -------------------------
        ("supercrit_390K_6MPa", "T",  390.0, "P", 6.0e6,    _R152A_SCR, _SINGLE_OUT),
        ("supercrit_420K_10MPa","T",  420.0, "P", 10.0e6,   _R152A_SCR, _SINGLE_OUT),
        ("supercrit_470K_30MPa","T",  470.0, "P", 30.0e6,   _R152A_SCR, _SINGLE_OUT),

        # --- Full-range corners ------------------------------------------
        ("corner_500K_58MPa",   "T",  500.0, "P", 58.0e6,   _R152A_CRN, _SINGLE_OUT),
        ("corner_300K_58MPa",   "T",  300.0, "P", 58.0e6,   _R152A_CRN, _SINGLE_OUT),
        ("corner_160K_58MPa",   "T",  160.0, "P", 58.0e6,   _R152A_CRN, _SINGLE_OUT),

        # --- Saturation via (P,Q) (pc ~ 4.52 MPa) ------------------------
        ("sat_liquid_0p1MPa",   "P", 0.1e6, "Q", 0.0, _R152A_SL, _TWOPHASE_OUT),
        ("sat_vapor_0p1MPa",    "P", 0.1e6, "Q", 1.0, _R152A_SV, _TWOPHASE_OUT),
        ("sat_liquid_0p5MPa",   "P", 0.5e6, "Q", 0.0, _R152A_SL, _TWOPHASE_OUT),
        ("sat_vapor_0p5MPa",    "P", 0.5e6, "Q", 1.0, _R152A_SV, _TWOPHASE_OUT),
        ("twophase_Q30_1p5MPa", "P", 1.5e6, "Q", 0.3, _R152A_TP, _TWOPHASE_OUT),
        ("sat_liquid_3MPa",     "P", 3.0e6, "Q", 0.0, _R152A_SL, _TWOPHASE_OUT),
        ("sat_vapor_3MPa",      "P", 3.0e6, "Q", 1.0, _R152A_SV, _TWOPHASE_OUT),

        # --- Saturation via (T,Q) (Tc = 386.411 K) -----------------------
        ("sat_liquid_180K",     "T", 180.0, "Q", 0.0, _R152A_SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_180K",      "T", 180.0, "Q", 1.0, _R152A_SV, _TWOPHASE_OUT_TQ),
        ("twophase_Q50_280K",   "T", 280.0, "Q", 0.5, _R152A_TP, _TWOPHASE_OUT_TQ),
        ("sat_liquid_340K",     "T", 340.0, "Q", 0.0, _R152A_SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_340K",      "T", 340.0, "Q", 1.0, _R152A_SV, _TWOPHASE_OUT_TQ),
        ("sat_twophase_Q30_375K","T",375.0, "Q", 0.3, _R152A_TP, _TWOPHASE_OUT_TQ),
    ],
}

# ---------------------------------------------------------------------------
# R1234ze(E) (Thol & Lemmon 2016, pure fluid) fluid spec — TASK-028
#
# Residual = power/exponential (10 terms) + Gaussian (6 terms), both supported by
# the engine, so the EOS is COMPLETE: no omitted term family and NO near-critical
# exclusion band.  CoolProp declares no melting line for R1234ze(E).  Reference
# state is IIR (genuine assigned datum): h = 200 kJ/kg, s = 1 kJ/(kg*K) for the
# saturated liquid at 273.15 K.  The EOS reduces on the critical point itself
# (Tc = 382.513 K, pc = 3.635 MPa), so the native dome reaches the true critical
# (no wider near-critical exclusion, like R32/R1234yf, contrast R134a).
# Envelope: 168.62 K <= T <= 420 K, P <= 15 MPa.
# ---------------------------------------------------------------------------

_R1234ZE_GAS = "gas"
_R1234ZE_LIQ = "liquid"
_R1234ZE_SCR = "supercritical"         # T >= Tc (382.513 K)
_R1234ZE_NT  = "near_triple_liquid"
_R1234ZE_CRN = "envelope_corner"
_R1234ZE_SL  = "saturation_liquid"
_R1234ZE_SV  = "saturation_vapor"
_R1234ZE_TP  = "two_phase"

R1234ZE_SPEC = {
    "backend": "HEOS::R1234ze(E)",
    "outputFile": "r1234ze_thollemmon2016_reference.json",
    # CoolProp "HEOS::R1234ze(E)" default datum is IIR, carried by the ideal-gas
    # lead and EnthalpyEntropyOffset constants; native output and fixtures agree
    # with no offset.  Genuine ASSIGNED datum (unlike Nitrogen/Ammonia's reported
    # values).
    "referenceState": {
        "convention":      "IIR",
        "description":     ("h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the "
                            "saturated liquid at 273.15 K (IIR reference); "
                            "CoolProp HEOS::R1234ze(E) default datum, carried by "
                            "the ideal-gas lead and EnthalpyEntropyOffset "
                            "constants."),
        "referenceT_K":    273.15,
        "referenceP_Pa":   None,        # saturation pressure at 273.15 K
        "referencePhase":  "liquid",
        "assignedH_Jkg":   200000.0,
        "assignedS_JkgK":  1000.0,
        "source": (
            "CoolProp 7.2.0 HEOS::R1234ze(E) default (IIR) reference state; EOS "
            "from Thol & Lemmon (2016), Int. J. Thermophys. 37, 28"
        ),
    },
    "nearZeroThresholds": {
        "T": 1.0,     # K
        "P": 100.0,   # Pa
        "D": 0.01,    # kg/m^3
        "H": 100.0,   # J/kg
        "S": 1.0,     # J/(kg*K)
        "U": 100.0,   # J/kg
        "C": 10.0,    # J/(kg*K)
    },
    "approvedAbsTol": {},
    "statePoints": [
        # --- Gas (superheated vapor, T < Tc, P < psat) -------------------
        ("gas_260K_0p1MPa",     "T",  260.0, "P", 0.1e6,    _R1234ZE_GAS, _SINGLE_OUT),
        ("gas_310K_0p5MPa",     "T",  310.0, "P", 0.5e6,    _R1234ZE_GAS, _SINGLE_OUT),
        ("gas_350K_1MPa",       "T",  350.0, "P", 1.0e6,    _R1234ZE_GAS, _SINGLE_OUT),

        # --- Compressed liquid (T < Tc, P > psat) ------------------------
        ("liquid_220K_5MPa",    "T",  220.0, "P", 5.0e6,    _R1234ZE_LIQ, _SINGLE_OUT),
        ("liquid_300K_8MPa",    "T",  300.0, "P", 8.0e6,    _R1234ZE_LIQ, _SINGLE_OUT),
        ("liquid_350K_12MPa",   "T",  350.0, "P", 12.0e6,   _R1234ZE_LIQ, _SINGLE_OUT),
        ("near_triple_175K_5MPa","T", 175.0, "P", 5.0e6,    _R1234ZE_NT,  _SINGLE_OUT),

        # --- Supercritical (T >= Tc = 382.513 K) -------------------------
        ("supercrit_390K_5MPa", "T",  390.0, "P", 5.0e6,    _R1234ZE_SCR, _SINGLE_OUT),
        ("supercrit_400K_8MPa", "T",  400.0, "P", 8.0e6,    _R1234ZE_SCR, _SINGLE_OUT),
        ("supercrit_415K_14MPa","T",  415.0, "P", 14.0e6,   _R1234ZE_SCR, _SINGLE_OUT),

        # --- Full-range corners ------------------------------------------
        ("corner_420K_15MPa",   "T",  420.0, "P", 15.0e6,   _R1234ZE_CRN, _SINGLE_OUT),
        ("corner_300K_15MPa",   "T",  300.0, "P", 15.0e6,   _R1234ZE_CRN, _SINGLE_OUT),
        ("corner_175K_15MPa",   "T",  175.0, "P", 15.0e6,   _R1234ZE_CRN, _SINGLE_OUT),

        # --- Saturation via (P,Q) (pc ~ 3.635 MPa) -----------------------
        ("sat_liquid_0p1MPa",   "P", 0.1e6, "Q", 0.0, _R1234ZE_SL, _TWOPHASE_OUT),
        ("sat_vapor_0p1MPa",    "P", 0.1e6, "Q", 1.0, _R1234ZE_SV, _TWOPHASE_OUT),
        ("sat_liquid_0p5MPa",   "P", 0.5e6, "Q", 0.0, _R1234ZE_SL, _TWOPHASE_OUT),
        ("sat_vapor_0p5MPa",    "P", 0.5e6, "Q", 1.0, _R1234ZE_SV, _TWOPHASE_OUT),
        ("twophase_Q30_1p5MPa", "P", 1.5e6, "Q", 0.3, _R1234ZE_TP, _TWOPHASE_OUT),
        ("sat_liquid_3MPa",     "P", 3.0e6, "Q", 0.0, _R1234ZE_SL, _TWOPHASE_OUT),
        ("sat_vapor_3MPa",      "P", 3.0e6, "Q", 1.0, _R1234ZE_SV, _TWOPHASE_OUT),

        # --- Saturation via (T,Q) (Tc = 382.513 K) -----------------------
        ("sat_liquid_180K",     "T", 180.0, "Q", 0.0, _R1234ZE_SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_180K",      "T", 180.0, "Q", 1.0, _R1234ZE_SV, _TWOPHASE_OUT_TQ),
        ("twophase_Q50_280K",   "T", 280.0, "Q", 0.5, _R1234ZE_TP, _TWOPHASE_OUT_TQ),
        ("sat_liquid_340K",     "T", 340.0, "Q", 0.0, _R1234ZE_SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_340K",      "T", 340.0, "Q", 1.0, _R1234ZE_SV, _TWOPHASE_OUT_TQ),
        ("sat_twophase_Q30_375K","T",375.0, "Q", 0.3, _R1234ZE_TP, _TWOPHASE_OUT_TQ),
    ],
}

# ---------------------------------------------------------------------------
# R23 (Penoncello et al. 2003, pure fluid) fluid spec — TASK-037
#
# Residual = power/exponential (17 terms) only (no Gaussian, no GaoB, no
# nonanalytic critical-region terms), so the EOS is COMPLETE in the engine: no
# omitted term family and NO near-critical exclusion band.  CoolProp declares no
# melting line for R23.  Reference state is IIR (genuine assigned datum, like
# CO2/Propane/Isobutane/R134a/R32/R22/R12/R143a/R152a): h = 200 kJ/kg, s =
# 1 kJ/(kg*K) for the saturated liquid at 273.15 K.  The EOS reduces on the
# critical point itself (Tc = 299.293 K, pc = 4.832 MPa), so the native dome
# reaches the true critical (no wider near-critical exclusion, like R32,
# contrast R134a).  Envelope: 118.02 K <= T <= 475 K, P <= 120 MPa.
# Trifluoromethane (CHF3); low-temperature/cascade refrigerant, R503 component.
# ---------------------------------------------------------------------------

_R23_GAS = "gas"
_R23_LIQ = "liquid"
_R23_SCR = "supercritical"         # T >= Tc (299.293 K)
_R23_NT  = "near_triple_liquid"
_R23_CRN = "envelope_corner"
_R23_SL  = "saturation_liquid"
_R23_SV  = "saturation_vapor"
_R23_TP  = "two_phase"

R23_SPEC = {
    "backend": "HEOS::R23",
    "outputFile": "r23_penoncello2003_reference.json",
    # CoolProp "HEOS::R23" default datum is IIR, carried by the ideal-gas lead
    # constants (a1,a2); native output and fixtures agree with no offset.
    # Genuine ASSIGNED datum (unlike Nitrogen/Ammonia's reported values).
    "referenceState": {
        "convention":      "IIR",
        "description":     ("h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the "
                            "saturated liquid at 273.15 K (IIR reference); "
                            "CoolProp HEOS::R23 default datum, carried by the "
                            "ideal-gas lead constants."),
        "referenceT_K":    273.15,
        "referenceP_Pa":   None,        # saturation pressure at 273.15 K
        "referencePhase":  "liquid",
        "assignedH_Jkg":   200000.0,
        "assignedS_JkgK":  1000.0,
        "source": (
            "CoolProp 7.2.0 HEOS::R23 default (IIR) reference state; EOS from "
            "Penoncello, Lemmon, Jacobsen & Shan (2003), J. Phys. Chem. Ref. "
            "Data 32(4), 1473-1499"
        ),
    },
    "nearZeroThresholds": {
        "T": 1.0,     # K
        "P": 100.0,   # Pa
        "D": 0.01,    # kg/m^3
        "H": 100.0,   # J/kg
        "S": 1.0,     # J/(kg*K)
        "U": 100.0,   # J/kg
        "C": 10.0,    # J/(kg*K)
    },
    "approvedAbsTol": {},
    "statePoints": [
        # --- Gas (superheated vapor, T < Tc, P < psat) -------------------
        ("gas_200K_0p1MPa",     "T",  200.0, "P", 0.1e6,    _R23_GAS, _SINGLE_OUT),
        ("gas_260K_0p5MPa",     "T",  260.0, "P", 0.5e6,    _R23_GAS, _SINGLE_OUT),
        ("gas_290K_2MPa",       "T",  290.0, "P", 2.0e6,    _R23_GAS, _SINGLE_OUT),

        # --- Compressed liquid (T < Tc, P > psat) ------------------------
        ("liquid_150K_5MPa",    "T",  150.0, "P", 5.0e6,    _R23_LIQ, _SINGLE_OUT),
        ("liquid_200K_10MPa",   "T",  200.0, "P", 10.0e6,   _R23_LIQ, _SINGLE_OUT),
        ("liquid_260K_20MPa",   "T",  260.0, "P", 20.0e6,   _R23_LIQ, _SINGLE_OUT),
        ("near_triple_120K_5MPa","T", 120.0, "P", 5.0e6,    _R23_NT,  _SINGLE_OUT),

        # --- Supercritical (T >= Tc = 299.293 K) -------------------------
        ("supercrit_310K_5MPa", "T",  310.0, "P", 5.0e6,    _R23_SCR, _SINGLE_OUT),
        ("supercrit_350K_10MPa","T",  350.0, "P", 10.0e6,   _R23_SCR, _SINGLE_OUT),
        ("supercrit_450K_30MPa","T",  450.0, "P", 30.0e6,   _R23_SCR, _SINGLE_OUT),

        # --- Full-range corners ------------------------------------------
        ("corner_475K_100MPa",  "T",  475.0, "P", 100.0e6,  _R23_CRN, _SINGLE_OUT),
        ("corner_300K_120MPa",  "T",  300.0, "P", 120.0e6,  _R23_CRN, _SINGLE_OUT),
        ("corner_120K_100MPa",  "T",  120.0, "P", 100.0e6,  _R23_CRN, _SINGLE_OUT),

        # --- Saturation via (P,Q) (pc ~ 4.832 MPa) -----------------------
        ("sat_liquid_0p1MPa",   "P", 0.1e6, "Q", 0.0, _R23_SL, _TWOPHASE_OUT),
        ("sat_vapor_0p1MPa",    "P", 0.1e6, "Q", 1.0, _R23_SV, _TWOPHASE_OUT),
        ("sat_liquid_0p5MPa",   "P", 0.5e6, "Q", 0.0, _R23_SL, _TWOPHASE_OUT),
        ("sat_vapor_0p5MPa",    "P", 0.5e6, "Q", 1.0, _R23_SV, _TWOPHASE_OUT),
        ("twophase_Q30_2MPa",   "P", 2.0e6, "Q", 0.3, _R23_TP, _TWOPHASE_OUT),
        ("sat_liquid_4MPa",     "P", 4.0e6, "Q", 0.0, _R23_SL, _TWOPHASE_OUT),
        ("sat_vapor_4MPa",      "P", 4.0e6, "Q", 1.0, _R23_SV, _TWOPHASE_OUT),

        # --- Saturation via (T,Q) (Tc = 299.293 K) -----------------------
        ("sat_liquid_140K",     "T", 140.0, "Q", 0.0, _R23_SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_140K",      "T", 140.0, "Q", 1.0, _R23_SV, _TWOPHASE_OUT_TQ),
        ("twophase_Q50_220K",   "T", 220.0, "Q", 0.5, _R23_TP, _TWOPHASE_OUT_TQ),
        ("sat_liquid_280K",     "T", 280.0, "Q", 0.0, _R23_SL, _TWOPHASE_OUT_TQ),
        ("sat_vapor_280K",      "T", 280.0, "Q", 1.0, _R23_SV, _TWOPHASE_OUT_TQ),
        ("sat_twophase_Q30_295K","T",295.0, "Q", 0.3, _R23_TP, _TWOPHASE_OUT_TQ),
    ],
}

FLUID_SPECS = {"water": WATER_SPEC, "air": AIR_SPEC, "nitrogen": NITROGEN_SPEC,
               "co2": CO2_SPEC, "ammonia": AMMONIA_SPEC, "propane": PROPANE_SPEC,
               "isobutane": ISOBUTANE_SPEC, "r134a": R134A_SPEC, "r32": R32_SPEC,
               "r1234yf": R1234YF_SPEC, "r22": R22_SPEC, "r12": R12_SPEC,
               "r143a": R143A_SPEC, "r152a": R152A_SPEC, "r1234ze": R1234ZE_SPEC,
               "r23": R23_SPEC}

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

def compute_case(backend, output_key, in_key1, in_val1, in_key2, in_val2):
    """Return (value, error_str).  error_str is None on success."""
    try:
        val = CP.PropsSI(output_key, in_key1, in_val1, in_key2, in_val2, backend)
        if not math.isfinite(val):
            return None, f"non-finite result: {val}"
        return val, None
    except Exception as exc:
        return None, str(exc)


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

def generate(spec: dict, output_path: Path) -> None:
    coolprop_version = CoolProp.__version__
    backend = spec["backend"]
    near_zero_thresholds = spec["nearZeroThresholds"]
    approved_abs_tol = spec["approvedAbsTol"]

    cases = []
    skipped = []
    near_zero_flags = []

    for (point_id, ik1, iv1, ik2, iv2, region, out_keys) in spec["statePoints"]:
        for out_key in out_keys:
            case_id = f"{point_id}__{out_key}"
            value, err = compute_case(backend, out_key, ik1, iv1, ik2, iv2)

            if err is not None:
                skipped.append({"id": case_id, "reason": err})
                print(f"  SKIP  {case_id}: {err}", flush=True)
                continue

            threshold = near_zero_thresholds.get(out_key, 1.0)
            # Apply approved abs tol unconditionally when available; for large
            # values relTol dominates and absTol is not binding.
            abs_tol = approved_abs_tol.get(out_key, None)
            if abs(value) < threshold:
                near_zero_flags.append(case_id)
                if abs_tol is not None:
                    print(
                        f"  WARN  {case_id}: |value|={value:.3g} < {threshold} "
                        f"-- abs tol {abs_tol} (owner-approved)",
                        flush=True,
                    )
                else:
                    print(
                        f"  WARN  {case_id}: |value|={value:.3g} < {threshold} "
                        f"-- absolute tolerance requires owner approval",
                        flush=True,
                    )

            cases.append({
                "id":           case_id,
                "outputKey":    out_key,
                "outputUnit":   SI_UNITS.get(out_key, "unknown"),
                "inputKey1":    ik1,
                "inputValue1":  iv1,
                "inputKey2":    ik2,
                "inputValue2":  iv2,
                "expectedValue":     value,
                "relativeTolerance": DEFAULT_REL_TOL,
                "absoluteTolerance": abs_tol,
                "regionLabel":       region,
            })
            print(f"  OK    {case_id} = {value:.6g} {SI_UNITS.get(out_key,'')}", flush=True)

    fixture = {
        "fixtureSchemaVersion":     FIXTURE_SCHEMA_VERSION,
        "generatorVersion":         GENERATOR_VERSION,
        "generatedAt":              datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "referenceLibrary":         "CoolProp",
        "referenceLibraryVersion":  coolprop_version,
        "fluid":                    backend,
        "unitSystem":               "SI",
        "referenceState":           spec["referenceState"],
        "tolerancePolicy": {
            "defaultRelativeTolerance": DEFAULT_REL_TOL,
            "absoluteTolerancePolicy":  (
                "null means owner approval required; "
                "set a numeric value only after owner review"
            ),
            "nearZeroThresholds":       near_zero_thresholds,
            "approvedAbsoluteTolerances": approved_abs_tol,
            "nearZeroFlaggedCases":     near_zero_flags,
        },
        "skippedCases": skipped,
        "cases":        cases,
    }

    output_path.parent.mkdir(parents=True, exist_ok=True)
    with open(output_path, "w", encoding="utf-8") as fh:
        json.dump(fixture, fh, indent=2)
        fh.write("\n")

    print(
        f"\nWrote {len(cases)} cases, skipped {len(skipped)}, "
        f"near-zero flags {len(near_zero_flags)}.\n"
        f"Output: {output_path}",
        flush=True,
    )

    if near_zero_flags:
        print(
            "\nWARNING: the following cases have |value| below the near-zero "
            "threshold and require owner-approved absolute tolerances before "
            "strict MATLAB validation:\n  " + "\n  ".join(near_zero_flags),
            flush=True,
        )


def parse_args():
    here = Path(__file__).parent
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument(
        "--fluid", "-f",
        choices=sorted(FLUID_SPECS),
        required=True,
        help="Which fluid's fixture to generate (one JSON per fluid).",
    )
    p.add_argument(
        "--output", "-o",
        type=Path,
        default=None,
        help="Output JSON path (default: tests/fixtures/<fluid spec outputFile>)",
    )
    args = p.parse_args()
    if args.output is None:
        args.output = here / "fixtures" / FLUID_SPECS[args.fluid]["outputFile"]
    return args


if __name__ == "__main__":
    args = parse_args()
    spec = FLUID_SPECS[args.fluid]
    print(f"CoolProp {CoolProp.__version__} — backend: {spec['backend']}")
    print(f"Generating {len(spec['statePoints'])} state points ...\n")
    generate(spec, args.output)
