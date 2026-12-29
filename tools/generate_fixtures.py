#!/usr/bin/env python3
"""Generate the CoolProp reference fixtures used by the MATLAB tests.

Development tool only: the toolbox itself never calls Python or CoolProp.

    pip install CoolProp==7.2.0

    # Recompute everything and compare with tests/fixtures (writes nothing):
    python tools/generate_fixtures.py --check

    # Write new fixture files to another folder:
    python tools/generate_fixtures.py --output-dir build/fixtures
    python tools/generate_fixtures.py --output-dir build/fixtures --fluid air r32

Existing files are never overwritten. To replace a checked-in fixture, generate
into another folder, review the differences, and copy the file over yourself.

This script was reconstructed from the checked-in fixtures because the original
generator (versions 1.3.0 to 2.14.0) was not kept in the repository. The state
points, region labels and reference-state text in FLUIDS are transcribed from
those fixtures; every expected value is computed by CoolProp.

To add a fluid, add an entry to FLUIDS. See docs/API_AND_UNITS.md, sections 7
and 9.
"""

import argparse
import json
import math
import sys
from datetime import datetime, timezone
from pathlib import Path

GENERATOR_VERSION = "3.0.0"  # first version of the reconstructed script
COOLPROP_VERSION = "7.2.0"
FIXTURE_DIR = Path(__file__).resolve().parent.parent / "tests" / "fixtures"

RELATIVE_TOLERANCE = 0.01

# Largest relative difference that --check accepts as floating-point noise
# between machines. The MATLAB tests use RELATIVE_TOLERANCE, which is far wider.
CHECK_TOLERANCE = 1e-9

OUTPUT_UNITS = {
    "T": "K",
    "P": "Pa",
    "D": "kg/m^3",
    "H": "J/kg",
    "S": "J/(kg*K)",
    "U": "J/kg",
    "C": "J/(kg*K)",
}

# Outputs recorded for each input pair. C is left out of saturation and
# two-phase states, and of the near_critical region, where it diverges.
OUTPUTS = {
    ("T", "P"): "DHSUC",
    ("P", "Q"): "TDHSU",
    ("T", "Q"): "PDHSU",
}

# A case whose expected value is smaller than this is listed in
# nearZeroFlaggedCases, because a relative tolerance means little there.
NEAR_ZERO = {"T": 1.0, "P": 100.0, "D": 0.01, "H": 100.0, "S": 1.0, "U": 100.0, "C": 10.0}

# Each state is (id, input key 1, value 1, input key 2, value 2, region label),
# in SI units.
FLUIDS = {
    "water": {
        "file": "water_if97_reference.json",
        "fluid": "IF97::Water",
        "absoluteTolerances": {"D": 0.001},
        "referenceState": {
            "convention": "IAPWS-IF97",
            "description": "H=0 and S=0 at triple point of water (T=273.16 K, P=611.657 Pa, liquid phase)",
            "referenceT_K": 273.16,
            "referenceP_Pa": 611.657,
            "referencePhase": "triple-point",
            "assignedH_Jkg": 0.0,
            "assignedS_JkgK": 0.0,
            "source": "IAPWS Release on the IAPWS Industrial Formulation 1997 for the Thermodynamic Properties of Water and Steam (IF97), Table 1",
        },
        "states": [
            ("liquid_300K_1MPa", "T", 300.0, "P", 1000000.0, "liquid"),
            ("liquid_400K_10MPa", "T", 400.0, "P", 10000000.0, "liquid"),
            ("sat_liquid_101325Pa", "P", 101325.0, "Q", 0.0, "saturation_liquid"),
            ("sat_liquid_1MPa", "P", 1000000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_101325Pa", "P", 101325.0, "Q", 1.0, "saturation_vapor"),
            ("sat_vapor_1MPa", "P", 1000000.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q50_101325Pa", "P", 101325.0, "Q", 0.5, "two_phase"),
            ("twophase_Q20_1MPa", "P", 1000000.0, "Q", 0.2, "two_phase"),
            ("vapor_500K_1MPa", "T", 500.0, "P", 1000000.0, "superheated_vapor"),
            ("vapor_700K_500kPa", "T", 700.0, "P", 500000.0, "superheated_vapor"),
            ("supercrit_700K_25MPa", "T", 700.0, "P", 25000000.0, "supercritical"),
            ("supercrit_800K_30MPa", "T", 800.0, "P", 30000000.0, "supercritical"),
            ("sat_liquid_10MPa", "P", 10000000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_10MPa", "P", 10000000.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q40_10MPa", "P", 10000000.0, "Q", 0.4, "two_phase"),
            ("sat_liquid_630K", "T", 630.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_630K", "T", 630.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q50_630K", "T", 630.0, "Q", 0.5, "two_phase"),
            ("sat_liquid_640K", "T", 640.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_640K", "T", 640.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q30_640K", "T", 640.0, "Q", 0.3, "two_phase"),
            ("sat_liquid_645K", "T", 645.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_645K", "T", 645.0, "Q", 1.0, "saturation_vapor"),
            ("nearcrit_647.0K_22.0MPa", "T", 647.0, "P", 22000000.0, "near_critical"),
            ("nearcrit_647.2K_22.1MPa", "T", 647.2, "P", 22100000.0, "near_critical"),
            ("nearcrit_646.0K_22.064MPa", "T", 646.0, "P", 22064000.0, "near_critical"),
            ("r3_650K_25.5837MPa", "T", 650.0, "P", 25583700.0, "supercritical"),
            ("r3_750K_78MPa", "T", 750.0, "P", 78000000.0, "supercritical"),
            ("near_triple_273.20K_1kPa", "T", 273.2, "P", 1000.0, "near_triple_liquid"),
            ("b23_680K_22MPa", "T", 680.0, "P", 22000000.0, "b23_region2"),
            ("r3_vapor_640K_20MPa", "T", 640.0, "P", 20000000.0, "region3_near_sat_vapor"),
            ("sat_liquid_15MPa", "P", 15000000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_15MPa", "P", 15000000.0, "Q", 1.0, "saturation_vapor"),
            ("sat_liquid_16MPa", "P", 16000000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_16MPa", "P", 16000000.0, "Q", 1.0, "saturation_vapor"),
        ],
    },
    "air": {
        "file": "air_lemmon2000_reference.json",
        "fluid": "HEOS::Air",
        "referenceState": {
            "convention": "NBP",
            "description": "h=0 and s=0 for the saturated liquid at the normal boiling point (101.325 kPa, Tnbp=78.903 K); CoolProp HEOS::Air default datum",
            "referenceT_K": 78.903,
            "referenceP_Pa": 101325.0,
            "referencePhase": "liquid",
            "assignedH_Jkg": 0.0,
            "assignedS_JkgK": 0.0,
            "source": "CoolProp 7.2.0 HEOS::Air default reference state; NBP fixed point from Lemmon, Jacobsen, Penoncello & Friend (2000), J. Phys. Chem. Ref. Data 29(3), 'Fixed Points for Air' table",
        },
        "states": [
            ("gas_300K_101325Pa", "T", 300.0, "P", 101325.0, "gas"),
            ("gas_300K_1MPa", "T", 300.0, "P", 1000000.0, "gas"),
            ("hotgas_800K_1MPa", "T", 800.0, "P", 1000000.0, "gas"),
            ("hotgas_1000K_10MPa", "T", 1000.0, "P", 10000000.0, "gas"),
            ("highP_300K_50MPa", "T", 300.0, "P", 50000000.0, "gas"),
            ("highP_1000K_100MPa", "T", 1000.0, "P", 100000000.0, "gas"),
            ("coldgas_130K_1MPa", "T", 130.0, "P", 1000000.0, "gas"),
            ("liquid_100K_5MPa", "T", 100.0, "P", 5000000.0, "liquid"),
            ("liquid_110K_10MPa", "T", 110.0, "P", 10000000.0, "liquid"),
            ("liquid_60K_1MPa", "T", 60.0, "P", 1000000.0, "liquid"),
            ("supercrit_140K_10MPa", "T", 140.0, "P", 10000000.0, "supercritical"),
            ("supercrit_135K_5MPa", "T", 135.0, "P", 5000000.0, "supercritical"),
            ("near_mct_liquid_130K_5MPa", "T", 130.0, "P", 5000000.0, "near_maxcondentherm"),
            ("near_mct_liquid_132K_8MPa", "T", 132.0, "P", 8000000.0, "near_maxcondentherm"),
            ("near_mct_vapor_132K_0p5MPa", "T", 132.0, "P", 500000.0, "near_maxcondentherm"),
            ("above_mct_133K_4MPa", "T", 133.0, "P", 4000000.0, "supercritical"),
            ("corner_2000K_100MPa", "T", 2000.0, "P", 100000000.0, "envelope_corner"),
            ("corner_300K_1000MPa", "T", 300.0, "P", 1000000000.0, "envelope_corner"),
            ("corner_2000K_2000MPa", "T", 2000.0, "P", 2000000000.0, "envelope_corner"),
        ],
    },
    "nitrogen": {
        "file": "nitrogen_span2000_reference.json",
        "fluid": "HEOS::Nitrogen",
        "referenceState": {
            "convention": "CoolProp-default (Span 2000 ideal-gas reference); H/S are REPORTED at the reference state, not assigned",
            "description": "CoolProp HEOS::Nitrogen default datum, fixed by the Span-2000 ideal-gas lead constants a1,a2 (no h=0/s=0 point). assignedH_Jkg/assignedS_JkgK are REPORTED (characterizing) values at the saturated-liquid state at the normal boiling point (77.355 K, 101.325 kPa), not assigned zeros. See docs/API_AND_UNITS.md §6a.",
            "referenceT_K": 77.355,
            "referenceP_Pa": 101325.0,
            "referencePhase": "liquid",
            "assignedH_Jkg": -122018.0,
            "assignedS_JkgK": 2834.18,
            "source": "CoolProp 7.2.0 HEOS::Nitrogen default reference state; EOS from Span, Lemmon, Jacobsen, Wagner & Yokozeki (2000), J. Phys. Chem. Ref. Data 29(6), 1361-1433",
        },
        "states": [
            ("gas_300K_101325Pa", "T", 300.0, "P", 101325.0, "gas"),
            ("gas_300K_1MPa", "T", 300.0, "P", 1000000.0, "gas"),
            ("gas_200K_1MPa", "T", 200.0, "P", 1000000.0, "gas"),
            ("hotgas_500K_10MPa", "T", 500.0, "P", 10000000.0, "gas"),
            ("hotgas_1000K_50MPa", "T", 1000.0, "P", 50000000.0, "gas"),
            ("hotgas_1000K_100MPa", "T", 1000.0, "P", 100000000.0, "gas"),
            ("liquid_70K_2MPa", "T", 70.0, "P", 2000000.0, "liquid"),
            ("liquid_80K_5MPa", "T", 80.0, "P", 5000000.0, "liquid"),
            ("liquid_100K_10MPa", "T", 100.0, "P", 10000000.0, "liquid"),
            ("near_triple_64K_3MPa", "T", 64.0, "P", 3000000.0, "near_triple_liquid"),
            ("supercrit_130K_5MPa", "T", 130.0, "P", 5000000.0, "supercritical"),
            ("supercrit_130K_10MPa", "T", 130.0, "P", 10000000.0, "supercritical"),
            ("supercrit_150K_10MPa", "T", 150.0, "P", 10000000.0, "supercritical"),
            ("corner_2000K_100MPa", "T", 2000.0, "P", 100000000.0, "envelope_corner"),
            ("corner_300K_1000MPa", "T", 300.0, "P", 1000000000.0, "envelope_corner"),
            ("corner_2000K_2000MPa", "T", 2000.0, "P", 2000000000.0, "envelope_corner"),
            ("sat_liquid_0p1MPa", "P", 100000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_0p1MPa", "P", 100000.0, "Q", 1.0, "saturation_vapor"),
            ("sat_liquid_1MPa", "P", 1000000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_1MPa", "P", 1000000.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q30_1MPa", "P", 1000000.0, "Q", 0.3, "two_phase"),
            ("sat_liquid_2MPa", "P", 2000000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_2MPa", "P", 2000000.0, "Q", 1.0, "saturation_vapor"),
            ("sat_liquid_80K", "T", 80.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_80K", "T", 80.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q50_100K", "T", 100.0, "Q", 0.5, "two_phase"),
            ("sat_liquid_120K", "T", 120.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_120K", "T", 120.0, "Q", 1.0, "saturation_vapor"),
            ("sat_twophase_Q30_125K", "T", 125.0, "Q", 0.3, "two_phase"),
        ],
    },
    "co2": {
        "file": "co2_spanwagner1996_reference.json",
        "fluid": "HEOS::CarbonDioxide",
        "referenceState": {
            "convention": "IIR",
            "description": "h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the saturated liquid at 273.15 K (IIR reference); CoolProp HEOS::CarbonDioxide default datum",
            "referenceT_K": 273.15,
            "referenceP_Pa": None,
            "referencePhase": "liquid",
            "assignedH_Jkg": 200000.0,
            "assignedS_JkgK": 1000.0,
            "source": "CoolProp 7.2.0 HEOS::CarbonDioxide default (IIR) reference state; EOS from Span & Wagner (1996), J. Phys. Chem. Ref. Data 25(6), 1509-1596",
        },
        "states": [
            ("gas_300K_0p1MPa", "T", 300.0, "P", 100000.0, "gas"),
            ("gas_320K_1MPa", "T", 320.0, "P", 1000000.0, "gas"),
            ("gas_350K_5MPa", "T", 350.0, "P", 5000000.0, "gas"),
            ("hotgas_500K_10MPa", "T", 500.0, "P", 10000000.0, "gas"),
            ("hotgas_800K_50MPa", "T", 800.0, "P", 50000000.0, "gas"),
            ("hotgas_1100K_100MPa", "T", 1100.0, "P", 100000000.0, "gas"),
            ("liquid_230K_5MPa", "T", 230.0, "P", 5000000.0, "liquid"),
            ("liquid_250K_10MPa", "T", 250.0, "P", 10000000.0, "liquid"),
            ("liquid_270K_20MPa", "T", 270.0, "P", 20000000.0, "liquid"),
            ("near_triple_220K_3MPa", "T", 220.0, "P", 3000000.0, "near_triple_liquid"),
            ("supercrit_320K_12MPa", "T", 320.0, "P", 12000000.0, "supercritical"),
            ("supercrit_350K_20MPa", "T", 350.0, "P", 20000000.0, "supercritical"),
            ("supercrit_400K_30MPa", "T", 400.0, "P", 30000000.0, "supercritical"),
            ("corner_2000K_100MPa", "T", 2000.0, "P", 100000000.0, "envelope_corner"),
            ("corner_350K_800MPa", "T", 350.0, "P", 800000000.0, "envelope_corner"),
            ("corner_2000K_800MPa", "T", 2000.0, "P", 800000000.0, "envelope_corner"),
            ("sat_liquid_1MPa", "P", 1000000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_1MPa", "P", 1000000.0, "Q", 1.0, "saturation_vapor"),
            ("sat_liquid_3MPa", "P", 3000000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_3MPa", "P", 3000000.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q30_3MPa", "P", 3000000.0, "Q", 0.3, "two_phase"),
            ("sat_liquid_5MPa", "P", 5000000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_5MPa", "P", 5000000.0, "Q", 1.0, "saturation_vapor"),
            ("sat_liquid_240K", "T", 240.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_240K", "T", 240.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q50_270K", "T", 270.0, "Q", 0.5, "two_phase"),
            ("sat_liquid_290K", "T", 290.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_290K", "T", 290.0, "Q", 1.0, "saturation_vapor"),
        ],
    },
    "ammonia": {
        "file": "ammonia_gao2020_reference.json",
        "fluid": "HEOS::Ammonia",
        "referenceState": {
            "convention": "CoolProp-default (Gao 2020 ideal-gas reference); H/S are REPORTED at the reference state, not assigned",
            "description": "CoolProp HEOS::Ammonia default datum, fixed by the Gao-2020 ideal-gas lead constants a1,a2 (no h=0/s=0 point; not IIR). assignedH_Jkg/assignedS_JkgK are REPORTED (characterizing) values at the saturated-liquid state at 273.15 K, not assigned zeros. See docs/API_AND_UNITS.md §6a.",
            "referenceT_K": 273.15,
            "referenceP_Pa": None,
            "referencePhase": "liquid",
            "assignedH_Jkg": 345674.939,
            "assignedS_JkgK": 1483.4915,
            "source": "CoolProp 7.2.0 HEOS::Ammonia default reference state; EOS from Gao, Wu, Bell, Harvey & Lemmon (2020), J. Phys. Chem. Ref. Data (BibTeX Gao-JPCRD-2020)",
        },
        "states": [
            ("gas_300K_0p1MPa", "T", 300.0, "P", 100000.0, "gas"),
            ("gas_300K_1MPa", "T", 300.0, "P", 1000000.0, "gas"),
            ("gas_400K_2MPa", "T", 400.0, "P", 2000000.0, "gas"),
            ("hotgas_500K_10MPa", "T", 500.0, "P", 10000000.0, "gas"),
            ("hotgas_700K_50MPa", "T", 700.0, "P", 50000000.0, "gas"),
            ("hotgas_700K_100MPa", "T", 700.0, "P", 100000000.0, "gas"),
            ("liquid_250K_5MPa", "T", 250.0, "P", 5000000.0, "liquid"),
            ("liquid_300K_10MPa", "T", 300.0, "P", 10000000.0, "liquid"),
            ("liquid_350K_20MPa", "T", 350.0, "P", 20000000.0, "liquid"),
            ("near_triple_200K_3MPa", "T", 200.0, "P", 3000000.0, "near_triple_liquid"),
            ("supercrit_410K_12MPa", "T", 410.0, "P", 12000000.0, "supercritical"),
            ("supercrit_420K_15MPa", "T", 420.0, "P", 15000000.0, "supercritical"),
            ("supercrit_450K_30MPa", "T", 450.0, "P", 30000000.0, "supercritical"),
            ("corner_700K_100MPa", "T", 700.0, "P", 100000000.0, "envelope_corner"),
            ("corner_300K_500MPa", "T", 300.0, "P", 500000000.0, "envelope_corner"),
            ("corner_700K_1000MPa", "T", 700.0, "P", 1000000000.0, "envelope_corner"),
            ("sat_liquid_0p5MPa", "P", 500000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_0p5MPa", "P", 500000.0, "Q", 1.0, "saturation_vapor"),
            ("sat_liquid_2MPa", "P", 2000000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_2MPa", "P", 2000000.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q30_2MPa", "P", 2000000.0, "Q", 0.3, "two_phase"),
            ("sat_liquid_5MPa", "P", 5000000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_5MPa", "P", 5000000.0, "Q", 1.0, "saturation_vapor"),
            ("sat_liquid_240K", "T", 240.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_240K", "T", 240.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q50_300K", "T", 300.0, "Q", 0.5, "two_phase"),
            ("sat_liquid_350K", "T", 350.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_350K", "T", 350.0, "Q", 1.0, "saturation_vapor"),
            ("sat_twophase_Q30_390K", "T", 390.0, "Q", 0.3, "two_phase"),
        ],
    },
    "propane": {
        "file": "propane_lemmon2009_reference.json",
        "fluid": "HEOS::n-Propane",
        "referenceState": {
            "convention": "IIR",
            "description": "h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the saturated liquid at 273.15 K (IIR reference); CoolProp HEOS::n-Propane default datum, folded into the ideal-gas lead constants a1,a2.",
            "referenceT_K": 273.15,
            "referenceP_Pa": None,
            "referencePhase": "liquid",
            "assignedH_Jkg": 200000.0,
            "assignedS_JkgK": 1000.0,
            "source": "CoolProp 7.2.0 HEOS::n-Propane default (IIR) reference state; EOS from Lemmon, McLinden & Wagner (2009), J. Chem. Eng. Data 54(12), 3141-3180",
        },
        "states": [
            ("gas_300K_0p1MPa", "T", 300.0, "P", 100000.0, "gas"),
            ("gas_300K_1MPa", "T", 300.0, "P", 1000000.0, "gas"),
            ("gas_350K_2MPa", "T", 350.0, "P", 2000000.0, "gas"),
            ("hotgas_500K_5MPa", "T", 500.0, "P", 5000000.0, "gas"),
            ("hotgas_600K_10MPa", "T", 600.0, "P", 10000000.0, "gas"),
            ("hotgas_650K_50MPa", "T", 650.0, "P", 50000000.0, "gas"),
            ("liquid_250K_5MPa", "T", 250.0, "P", 5000000.0, "liquid"),
            ("liquid_300K_10MPa", "T", 300.0, "P", 10000000.0, "liquid"),
            ("liquid_350K_20MPa", "T", 350.0, "P", 20000000.0, "liquid"),
            ("near_triple_100K_3MPa", "T", 100.0, "P", 3000000.0, "near_triple_liquid"),
            ("supercrit_380K_6MPa", "T", 380.0, "P", 6000000.0, "supercritical"),
            ("supercrit_400K_10MPa", "T", 400.0, "P", 10000000.0, "supercritical"),
            ("supercrit_450K_30MPa", "T", 450.0, "P", 30000000.0, "supercritical"),
            ("corner_650K_100MPa", "T", 650.0, "P", 100000000.0, "envelope_corner"),
            ("corner_300K_500MPa", "T", 300.0, "P", 500000000.0, "envelope_corner"),
            ("corner_600K_1000MPa", "T", 600.0, "P", 1000000000.0, "envelope_corner"),
            ("sat_liquid_0p5MPa", "P", 500000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_0p5MPa", "P", 500000.0, "Q", 1.0, "saturation_vapor"),
            ("sat_liquid_1MPa", "P", 1000000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_1MPa", "P", 1000000.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q30_2MPa", "P", 2000000.0, "Q", 0.3, "two_phase"),
            ("sat_liquid_3MPa", "P", 3000000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_3MPa", "P", 3000000.0, "Q", 1.0, "saturation_vapor"),
            ("sat_liquid_200K", "T", 200.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_200K", "T", 200.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q50_280K", "T", 280.0, "Q", 0.5, "two_phase"),
            ("sat_liquid_330K", "T", 330.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_330K", "T", 330.0, "Q", 1.0, "saturation_vapor"),
            ("sat_twophase_Q30_355K", "T", 355.0, "Q", 0.3, "two_phase"),
        ],
    },
    "isobutane": {
        "file": "isobutane_buckerwagner2006_reference.json",
        "fluid": "HEOS::IsoButane",
        "referenceState": {
            "convention": "IIR",
            "description": "h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the saturated liquid at 273.15 K (IIR reference); CoolProp HEOS::IsoButane default datum, the EnthalpyEntropyOffset folded into the ideal-gas lead constants a1,a2.",
            "referenceT_K": 273.15,
            "referenceP_Pa": None,
            "referencePhase": "liquid",
            "assignedH_Jkg": 200000.0,
            "assignedS_JkgK": 1000.0,
            "source": "CoolProp 7.2.0 HEOS::IsoButane default (IIR) reference state; EOS from Bucker & Wagner (2006), J. Phys. Chem. Ref. Data 35(2), 929-1019",
        },
        "states": [
            ("gas_300K_0p1MPa", "T", 300.0, "P", 100000.0, "gas"),
            ("gas_300K_0p3MPa", "T", 300.0, "P", 300000.0, "gas"),
            ("gas_350K_1MPa", "T", 350.0, "P", 1000000.0, "gas"),
            ("hotgas_450K_2MPa", "T", 450.0, "P", 2000000.0, "gas"),
            ("hotgas_500K_5MPa", "T", 500.0, "P", 5000000.0, "gas"),
            ("hotgas_575K_10MPa", "T", 575.0, "P", 10000000.0, "gas"),
            ("liquid_250K_5MPa", "T", 250.0, "P", 5000000.0, "liquid"),
            ("liquid_300K_10MPa", "T", 300.0, "P", 10000000.0, "liquid"),
            ("liquid_350K_20MPa", "T", 350.0, "P", 20000000.0, "liquid"),
            ("near_triple_130K_3MPa", "T", 130.0, "P", 3000000.0, "near_triple_liquid"),
            ("supercrit_410K_4MPa", "T", 410.0, "P", 4000000.0, "supercritical"),
            ("supercrit_420K_10MPa", "T", 420.0, "P", 10000000.0, "supercritical"),
            ("supercrit_450K_30MPa", "T", 450.0, "P", 30000000.0, "supercritical"),
            ("corner_575K_35MPa", "T", 575.0, "P", 35000000.0, "envelope_corner"),
            ("corner_300K_35MPa", "T", 300.0, "P", 35000000.0, "envelope_corner"),
            ("corner_200K_35MPa", "T", 200.0, "P", 35000000.0, "envelope_corner"),
            ("sat_liquid_0p3MPa", "P", 300000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_0p3MPa", "P", 300000.0, "Q", 1.0, "saturation_vapor"),
            ("sat_liquid_1MPa", "P", 1000000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_1MPa", "P", 1000000.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q30_2MPa", "P", 2000000.0, "Q", 0.3, "two_phase"),
            ("sat_liquid_3MPa", "P", 3000000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_3MPa", "P", 3000000.0, "Q", 1.0, "saturation_vapor"),
            ("sat_liquid_200K", "T", 200.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_200K", "T", 200.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q50_300K", "T", 300.0, "Q", 0.5, "two_phase"),
            ("sat_liquid_360K", "T", 360.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_360K", "T", 360.0, "Q", 1.0, "saturation_vapor"),
            ("sat_twophase_Q30_390K", "T", 390.0, "Q", 0.3, "two_phase"),
        ],
    },
    "r134a": {
        "file": "r134a_tillnerroth1994_reference.json",
        "fluid": "HEOS::R134a",
        "referenceState": {
            "convention": "IIR",
            "description": "h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the saturated liquid at 273.15 K (IIR reference); CoolProp HEOS::R134a default datum, carried by the ideal-gas lead constants a1,a2.",
            "referenceT_K": 273.15,
            "referenceP_Pa": None,
            "referencePhase": "liquid",
            "assignedH_Jkg": 200000.0,
            "assignedS_JkgK": 1000.0,
            "source": "CoolProp 7.2.0 HEOS::R134a default (IIR) reference state; EOS from Tillner-Roth & Baehr (1994), J. Phys. Chem. Ref. Data 23(5), 657-729",
        },
        "states": [
            ("gas_300K_0p1MPa", "T", 300.0, "P", 100000.0, "gas"),
            ("gas_320K_0p5MPa", "T", 320.0, "P", 500000.0, "gas"),
            ("gas_350K_1MPa", "T", 350.0, "P", 1000000.0, "gas"),
            ("liquid_250K_5MPa", "T", 250.0, "P", 5000000.0, "liquid"),
            ("liquid_300K_10MPa", "T", 300.0, "P", 10000000.0, "liquid"),
            ("liquid_350K_20MPa", "T", 350.0, "P", 20000000.0, "liquid"),
            ("near_triple_180K_3MPa", "T", 180.0, "P", 3000000.0, "near_triple_liquid"),
            ("supercrit_380K_5MPa", "T", 380.0, "P", 5000000.0, "supercritical"),
            ("supercrit_400K_10MPa", "T", 400.0, "P", 10000000.0, "supercritical"),
            ("supercrit_420K_30MPa", "T", 420.0, "P", 30000000.0, "supercritical"),
            ("corner_455K_70MPa", "T", 455.0, "P", 70000000.0, "envelope_corner"),
            ("corner_300K_70MPa", "T", 300.0, "P", 70000000.0, "envelope_corner"),
            ("corner_200K_70MPa", "T", 200.0, "P", 70000000.0, "envelope_corner"),
            ("sat_liquid_0p3MPa", "P", 300000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_0p3MPa", "P", 300000.0, "Q", 1.0, "saturation_vapor"),
            ("sat_liquid_1MPa", "P", 1000000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_1MPa", "P", 1000000.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q30_2MPa", "P", 2000000.0, "Q", 0.3, "two_phase"),
            ("sat_liquid_3MPa", "P", 3000000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_3MPa", "P", 3000000.0, "Q", 1.0, "saturation_vapor"),
            ("sat_liquid_200K", "T", 200.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_200K", "T", 200.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q50_280K", "T", 280.0, "Q", 0.5, "two_phase"),
            ("sat_liquid_340K", "T", 340.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_340K", "T", 340.0, "Q", 1.0, "saturation_vapor"),
            ("sat_twophase_Q30_360K", "T", 360.0, "Q", 0.3, "two_phase"),
        ],
    },
    "r32": {
        "file": "r32_tillnerrothyokozeki1997_reference.json",
        "fluid": "HEOS::R32",
        "referenceState": {
            "convention": "IIR",
            "description": "h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the saturated liquid at 273.15 K (IIR reference); CoolProp HEOS::R32 default datum, carried by the ideal-gas lead constants a1,a2.",
            "referenceT_K": 273.15,
            "referenceP_Pa": None,
            "referencePhase": "liquid",
            "assignedH_Jkg": 200000.0,
            "assignedS_JkgK": 1000.0,
            "source": "CoolProp 7.2.0 HEOS::R32 default (IIR) reference state; EOS from Tillner-Roth & Yokozeki (1997), J. Phys. Chem. Ref. Data 26(6), 1273-1328",
        },
        "states": [
            ("gas_280K_0p1MPa", "T", 280.0, "P", 100000.0, "gas"),
            ("gas_300K_0p5MPa", "T", 300.0, "P", 500000.0, "gas"),
            ("gas_330K_1MPa", "T", 330.0, "P", 1000000.0, "gas"),
            ("liquid_240K_5MPa", "T", 240.0, "P", 5000000.0, "liquid"),
            ("liquid_280K_10MPa", "T", 280.0, "P", 10000000.0, "liquid"),
            ("liquid_320K_20MPa", "T", 320.0, "P", 20000000.0, "liquid"),
            ("near_triple_150K_3MPa", "T", 150.0, "P", 3000000.0, "near_triple_liquid"),
            ("supercrit_360K_6MPa", "T", 360.0, "P", 6000000.0, "supercritical"),
            ("supercrit_400K_10MPa", "T", 400.0, "P", 10000000.0, "supercritical"),
            ("supercrit_420K_30MPa", "T", 420.0, "P", 30000000.0, "supercritical"),
            ("corner_435K_70MPa", "T", 435.0, "P", 70000000.0, "envelope_corner"),
            ("corner_280K_70MPa", "T", 280.0, "P", 70000000.0, "envelope_corner"),
            ("corner_150K_70MPa", "T", 150.0, "P", 70000000.0, "envelope_corner"),
            ("sat_liquid_0p3MPa", "P", 300000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_0p3MPa", "P", 300000.0, "Q", 1.0, "saturation_vapor"),
            ("sat_liquid_1MPa", "P", 1000000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_1MPa", "P", 1000000.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q30_2MPa", "P", 2000000.0, "Q", 0.3, "two_phase"),
            ("sat_liquid_4MPa", "P", 4000000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_4MPa", "P", 4000000.0, "Q", 1.0, "saturation_vapor"),
            ("sat_liquid_180K", "T", 180.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_180K", "T", 180.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q50_260K", "T", 260.0, "Q", 0.5, "two_phase"),
            ("sat_liquid_320K", "T", 320.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_320K", "T", 320.0, "Q", 1.0, "saturation_vapor"),
            ("sat_twophase_Q30_340K", "T", 340.0, "Q", 0.3, "two_phase"),
        ],
    },
    "r1234yf": {
        "file": "r1234yf_richtermclindenlemmon2011_reference.json",
        "fluid": "HEOS::R1234yf",
        "referenceState": {
            "convention": "IIR",
            "description": "h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the saturated liquid at 273.15 K (IIR reference); CoolProp HEOS::R1234yf default datum, carried by the ideal-gas lead constants a1,a2.",
            "referenceT_K": 273.15,
            "referenceP_Pa": None,
            "referencePhase": "liquid",
            "assignedH_Jkg": 200000.0,
            "assignedS_JkgK": 1000.0,
            "source": "CoolProp 7.2.0 HEOS::R1234yf default (IIR) reference state; EOS from Richter, McLinden & Lemmon (2011), J. Chem. Eng. Data 56(7), 3254-3264",
        },
        "states": [
            ("gas_240K_0p1MPa", "T", 240.0, "P", 100000.0, "gas"),
            ("gas_300K_0p5MPa", "T", 300.0, "P", 500000.0, "gas"),
            ("gas_330K_1MPa", "T", 330.0, "P", 1000000.0, "gas"),
            ("liquid_230K_5MPa", "T", 230.0, "P", 5000000.0, "liquid"),
            ("liquid_280K_10MPa", "T", 280.0, "P", 10000000.0, "liquid"),
            ("liquid_340K_20MPa", "T", 340.0, "P", 20000000.0, "liquid"),
            ("near_triple_222K_3MPa", "T", 222.0, "P", 3000000.0, "near_triple_liquid"),
            ("supercrit_370K_4MPa", "T", 370.0, "P", 4000000.0, "supercritical"),
            ("supercrit_390K_10MPa", "T", 390.0, "P", 10000000.0, "supercritical"),
            ("supercrit_405K_30MPa", "T", 405.0, "P", 30000000.0, "supercritical"),
            ("corner_410K_30MPa", "T", 410.0, "P", 30000000.0, "envelope_corner"),
            ("corner_280K_30MPa", "T", 280.0, "P", 30000000.0, "envelope_corner"),
            ("corner_222K_30MPa", "T", 222.0, "P", 30000000.0, "envelope_corner"),
            ("sat_liquid_0p2MPa", "P", 200000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_0p2MPa", "P", 200000.0, "Q", 1.0, "saturation_vapor"),
            ("sat_liquid_1MPa", "P", 1000000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_1MPa", "P", 1000000.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q30_1p5MPa", "P", 1500000.0, "Q", 0.3, "two_phase"),
            ("sat_liquid_2p5MPa", "P", 2500000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_2p5MPa", "P", 2500000.0, "Q", 1.0, "saturation_vapor"),
            ("sat_liquid_240K", "T", 240.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_240K", "T", 240.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q50_280K", "T", 280.0, "Q", 0.5, "two_phase"),
            ("sat_liquid_330K", "T", 330.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_330K", "T", 330.0, "Q", 1.0, "saturation_vapor"),
            ("sat_twophase_Q30_350K", "T", 350.0, "Q", 0.3, "two_phase"),
        ],
    },
    "r22": {
        "file": "r22_kameibeyerleinjacobsen1995_reference.json",
        "fluid": "HEOS::R22",
        "referenceState": {
            "convention": "IIR",
            "description": "h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the saturated liquid at 273.15 K (IIR reference); CoolProp HEOS::R22 default datum, carried by the ideal-gas lead and EnthalpyEntropyOffset constants.",
            "referenceT_K": 273.15,
            "referenceP_Pa": None,
            "referencePhase": "liquid",
            "assignedH_Jkg": 200000.0,
            "assignedS_JkgK": 1000.0,
            "source": "CoolProp 7.2.0 HEOS::R22 default (IIR) reference state; EOS from Kamei, Beyerlein & Jacobsen (1995), Int. J. Thermophys. 16(5), 1155-1164",
        },
        "states": [
            ("gas_250K_0p1MPa", "T", 250.0, "P", 100000.0, "gas"),
            ("gas_300K_0p5MPa", "T", 300.0, "P", 500000.0, "gas"),
            ("gas_350K_1MPa", "T", 350.0, "P", 1000000.0, "gas"),
            ("liquid_240K_5MPa", "T", 240.0, "P", 5000000.0, "liquid"),
            ("liquid_300K_10MPa", "T", 300.0, "P", 10000000.0, "liquid"),
            ("liquid_350K_20MPa", "T", 350.0, "P", 20000000.0, "liquid"),
            ("near_triple_120K_3MPa", "T", 120.0, "P", 3000000.0, "near_triple_liquid"),
            ("supercrit_375K_6MPa", "T", 375.0, "P", 6000000.0, "supercritical"),
            ("supercrit_400K_10MPa", "T", 400.0, "P", 10000000.0, "supercritical"),
            ("supercrit_450K_30MPa", "T", 450.0, "P", 30000000.0, "supercritical"),
            ("corner_550K_60MPa", "T", 550.0, "P", 60000000.0, "envelope_corner"),
            ("corner_300K_60MPa", "T", 300.0, "P", 60000000.0, "envelope_corner"),
            ("corner_120K_60MPa", "T", 120.0, "P", 60000000.0, "envelope_corner"),
            ("sat_liquid_0p3MPa", "P", 300000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_0p3MPa", "P", 300000.0, "Q", 1.0, "saturation_vapor"),
            ("sat_liquid_1MPa", "P", 1000000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_1MPa", "P", 1000000.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q30_2MPa", "P", 2000000.0, "Q", 0.3, "two_phase"),
            ("sat_liquid_4MPa", "P", 4000000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_4MPa", "P", 4000000.0, "Q", 1.0, "saturation_vapor"),
            ("sat_liquid_180K", "T", 180.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_180K", "T", 180.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q50_270K", "T", 270.0, "Q", 0.5, "two_phase"),
            ("sat_liquid_330K", "T", 330.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_330K", "T", 330.0, "Q", 1.0, "saturation_vapor"),
            ("sat_twophase_Q30_360K", "T", 360.0, "Q", 0.3, "two_phase"),
        ],
    },
    "r12": {
        "file": "r12_marxprusswagner1992_reference.json",
        "fluid": "HEOS::R12",
        "referenceState": {
            "convention": "IIR",
            "description": "h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the saturated liquid at 273.15 K (IIR reference); CoolProp HEOS::R12 default datum, carried by the ideal-gas lead and EnthalpyEntropyOffset constants.",
            "referenceT_K": 273.15,
            "referenceP_Pa": None,
            "referencePhase": "liquid",
            "assignedH_Jkg": 200000.0,
            "assignedS_JkgK": 1000.0,
            "source": "CoolProp 7.2.0 HEOS::R12 default (IIR) reference state; EOS from Marx, Pruss & Wagner (1992), VDI Fortschritt-Berichte, Reihe 19, Nr. 57",
        },
        "states": [
            ("gas_280K_0p1MPa", "T", 280.0, "P", 100000.0, "gas"),
            ("gas_320K_0p5MPa", "T", 320.0, "P", 500000.0, "gas"),
            ("gas_360K_1MPa", "T", 360.0, "P", 1000000.0, "gas"),
            ("liquid_250K_5MPa", "T", 250.0, "P", 5000000.0, "liquid"),
            ("liquid_300K_10MPa", "T", 300.0, "P", 10000000.0, "liquid"),
            ("liquid_360K_20MPa", "T", 360.0, "P", 20000000.0, "liquid"),
            ("near_triple_120K_5MPa", "T", 120.0, "P", 5000000.0, "near_triple_liquid"),
            ("supercrit_390K_6MPa", "T", 390.0, "P", 6000000.0, "supercritical"),
            ("supercrit_420K_10MPa", "T", 420.0, "P", 10000000.0, "supercritical"),
            ("supercrit_470K_30MPa", "T", 470.0, "P", 30000000.0, "supercritical"),
            ("corner_525K_100MPa", "T", 525.0, "P", 100000000.0, "envelope_corner"),
            ("corner_300K_200MPa", "T", 300.0, "P", 200000000.0, "envelope_corner"),
            ("corner_120K_100MPa", "T", 120.0, "P", 100000000.0, "envelope_corner"),
            ("sat_liquid_0p1MPa", "P", 100000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_0p1MPa", "P", 100000.0, "Q", 1.0, "saturation_vapor"),
            ("sat_liquid_0p5MPa", "P", 500000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_0p5MPa", "P", 500000.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q30_1p5MPa", "P", 1500000.0, "Q", 0.3, "two_phase"),
            ("sat_liquid_3MPa", "P", 3000000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_3MPa", "P", 3000000.0, "Q", 1.0, "saturation_vapor"),
            ("sat_liquid_180K", "T", 180.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_180K", "T", 180.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q50_280K", "T", 280.0, "Q", 0.5, "two_phase"),
            ("sat_liquid_340K", "T", 340.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_340K", "T", 340.0, "Q", 1.0, "saturation_vapor"),
            ("sat_twophase_Q30_375K", "T", 375.0, "Q", 0.3, "two_phase"),
        ],
    },
    "r143a": {
        "file": "r143a_lemmonjacobsen2000_reference.json",
        "fluid": "HEOS::R143a",
        "referenceState": {
            "convention": "IIR",
            "description": "h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the saturated liquid at 273.15 K (IIR reference); CoolProp HEOS::R143a default datum, carried by the ideal-gas lead and EnthalpyEntropyOffset constants.",
            "referenceT_K": 273.15,
            "referenceP_Pa": None,
            "referencePhase": "liquid",
            "assignedH_Jkg": 200000.0,
            "assignedS_JkgK": 1000.0,
            "source": "CoolProp 7.2.0 HEOS::R143a default (IIR) reference state; EOS from Lemmon & Jacobsen (2000), J. Phys. Chem. Ref. Data 29(4), 521-552",
        },
        "states": [
            ("gas_260K_0p1MPa", "T", 260.0, "P", 100000.0, "gas"),
            ("gas_300K_0p5MPa", "T", 300.0, "P", 500000.0, "gas"),
            ("gas_330K_1MPa", "T", 330.0, "P", 1000000.0, "gas"),
            ("liquid_220K_5MPa", "T", 220.0, "P", 5000000.0, "liquid"),
            ("liquid_280K_10MPa", "T", 280.0, "P", 10000000.0, "liquid"),
            ("liquid_330K_20MPa", "T", 330.0, "P", 20000000.0, "liquid"),
            ("near_triple_165K_5MPa", "T", 165.0, "P", 5000000.0, "near_triple_liquid"),
            ("supercrit_350K_5MPa", "T", 350.0, "P", 5000000.0, "supercritical"),
            ("supercrit_400K_10MPa", "T", 400.0, "P", 10000000.0, "supercritical"),
            ("supercrit_500K_30MPa", "T", 500.0, "P", 30000000.0, "supercritical"),
            ("corner_650K_100MPa", "T", 650.0, "P", 100000000.0, "envelope_corner"),
            ("corner_300K_150MPa", "T", 300.0, "P", 150000000.0, "envelope_corner"),
            ("corner_165K_100MPa", "T", 165.0, "P", 100000000.0, "envelope_corner"),
            ("sat_liquid_0p1MPa", "P", 100000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_0p1MPa", "P", 100000.0, "Q", 1.0, "saturation_vapor"),
            ("sat_liquid_0p5MPa", "P", 500000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_0p5MPa", "P", 500000.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q30_1p5MPa", "P", 1500000.0, "Q", 0.3, "two_phase"),
            ("sat_liquid_3MPa", "P", 3000000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_3MPa", "P", 3000000.0, "Q", 1.0, "saturation_vapor"),
            ("sat_liquid_180K", "T", 180.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_180K", "T", 180.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q50_260K", "T", 260.0, "Q", 0.5, "two_phase"),
            ("sat_liquid_320K", "T", 320.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_320K", "T", 320.0, "Q", 1.0, "saturation_vapor"),
            ("sat_twophase_Q30_340K", "T", 340.0, "Q", 0.3, "two_phase"),
        ],
    },
    "r152a": {
        "file": "r152a_outcaltmclinden1996_reference.json",
        "fluid": "HEOS::R152a",
        "referenceState": {
            "convention": "IIR",
            "description": "h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the saturated liquid at 273.15 K (IIR reference); CoolProp HEOS::R152a default datum, carried by the ideal-gas lead and EnthalpyEntropyOffset constants.",
            "referenceT_K": 273.15,
            "referenceP_Pa": None,
            "referencePhase": "liquid",
            "assignedH_Jkg": 200000.0,
            "assignedS_JkgK": 1000.0,
            "source": "CoolProp 7.2.0 HEOS::R152a default (IIR) reference state; EOS from Outcalt & McLinden (1996), J. Phys. Chem. Ref. Data 25(2), 605-636",
        },
        "states": [
            ("gas_280K_0p1MPa", "T", 280.0, "P", 100000.0, "gas"),
            ("gas_320K_0p5MPa", "T", 320.0, "P", 500000.0, "gas"),
            ("gas_360K_1MPa", "T", 360.0, "P", 1000000.0, "gas"),
            ("liquid_250K_5MPa", "T", 250.0, "P", 5000000.0, "liquid"),
            ("liquid_300K_10MPa", "T", 300.0, "P", 10000000.0, "liquid"),
            ("liquid_360K_20MPa", "T", 360.0, "P", 20000000.0, "liquid"),
            ("near_triple_160K_5MPa", "T", 160.0, "P", 5000000.0, "near_triple_liquid"),
            ("supercrit_390K_6MPa", "T", 390.0, "P", 6000000.0, "supercritical"),
            ("supercrit_420K_10MPa", "T", 420.0, "P", 10000000.0, "supercritical"),
            ("supercrit_470K_30MPa", "T", 470.0, "P", 30000000.0, "supercritical"),
            ("corner_500K_58MPa", "T", 500.0, "P", 58000000.0, "envelope_corner"),
            ("corner_300K_58MPa", "T", 300.0, "P", 58000000.0, "envelope_corner"),
            ("corner_160K_58MPa", "T", 160.0, "P", 58000000.0, "envelope_corner"),
            ("sat_liquid_0p1MPa", "P", 100000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_0p1MPa", "P", 100000.0, "Q", 1.0, "saturation_vapor"),
            ("sat_liquid_0p5MPa", "P", 500000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_0p5MPa", "P", 500000.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q30_1p5MPa", "P", 1500000.0, "Q", 0.3, "two_phase"),
            ("sat_liquid_3MPa", "P", 3000000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_3MPa", "P", 3000000.0, "Q", 1.0, "saturation_vapor"),
            ("sat_liquid_180K", "T", 180.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_180K", "T", 180.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q50_280K", "T", 280.0, "Q", 0.5, "two_phase"),
            ("sat_liquid_340K", "T", 340.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_340K", "T", 340.0, "Q", 1.0, "saturation_vapor"),
            ("sat_twophase_Q30_375K", "T", 375.0, "Q", 0.3, "two_phase"),
        ],
    },
    "r1234ze": {
        "file": "r1234ze_thollemmon2016_reference.json",
        "fluid": "HEOS::R1234ze(E)",
        "referenceState": {
            "convention": "IIR",
            "description": "h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the saturated liquid at 273.15 K (IIR reference); CoolProp HEOS::R1234ze(E) default datum, carried by the ideal-gas lead and EnthalpyEntropyOffset constants.",
            "referenceT_K": 273.15,
            "referenceP_Pa": None,
            "referencePhase": "liquid",
            "assignedH_Jkg": 200000.0,
            "assignedS_JkgK": 1000.0,
            "source": "CoolProp 7.2.0 HEOS::R1234ze(E) default (IIR) reference state; EOS from Thol & Lemmon (2016), Int. J. Thermophys. 37, 28",
        },
        "states": [
            ("gas_260K_0p1MPa", "T", 260.0, "P", 100000.0, "gas"),
            ("gas_310K_0p5MPa", "T", 310.0, "P", 500000.0, "gas"),
            ("gas_350K_1MPa", "T", 350.0, "P", 1000000.0, "gas"),
            ("liquid_220K_5MPa", "T", 220.0, "P", 5000000.0, "liquid"),
            ("liquid_300K_8MPa", "T", 300.0, "P", 8000000.0, "liquid"),
            ("liquid_350K_12MPa", "T", 350.0, "P", 12000000.0, "liquid"),
            ("near_triple_175K_5MPa", "T", 175.0, "P", 5000000.0, "near_triple_liquid"),
            ("supercrit_390K_5MPa", "T", 390.0, "P", 5000000.0, "supercritical"),
            ("supercrit_400K_8MPa", "T", 400.0, "P", 8000000.0, "supercritical"),
            ("supercrit_415K_14MPa", "T", 415.0, "P", 14000000.0, "supercritical"),
            ("corner_420K_15MPa", "T", 420.0, "P", 15000000.0, "envelope_corner"),
            ("corner_300K_15MPa", "T", 300.0, "P", 15000000.0, "envelope_corner"),
            ("corner_175K_15MPa", "T", 175.0, "P", 15000000.0, "envelope_corner"),
            ("sat_liquid_0p1MPa", "P", 100000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_0p1MPa", "P", 100000.0, "Q", 1.0, "saturation_vapor"),
            ("sat_liquid_0p5MPa", "P", 500000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_0p5MPa", "P", 500000.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q30_1p5MPa", "P", 1500000.0, "Q", 0.3, "two_phase"),
            ("sat_liquid_3MPa", "P", 3000000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_3MPa", "P", 3000000.0, "Q", 1.0, "saturation_vapor"),
            ("sat_liquid_180K", "T", 180.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_180K", "T", 180.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q50_280K", "T", 280.0, "Q", 0.5, "two_phase"),
            ("sat_liquid_340K", "T", 340.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_340K", "T", 340.0, "Q", 1.0, "saturation_vapor"),
            ("sat_twophase_Q30_375K", "T", 375.0, "Q", 0.3, "two_phase"),
        ],
    },
    "r23": {
        "file": "r23_penoncello2003_reference.json",
        "fluid": "HEOS::R23",
        "referenceState": {
            "convention": "IIR",
            "description": "h = 200 kJ/kg and s = 1 kJ/(kg*K) assigned to the saturated liquid at 273.15 K (IIR reference); CoolProp HEOS::R23 default datum, carried by the ideal-gas lead constants.",
            "referenceT_K": 273.15,
            "referenceP_Pa": None,
            "referencePhase": "liquid",
            "assignedH_Jkg": 200000.0,
            "assignedS_JkgK": 1000.0,
            "source": "CoolProp 7.2.0 HEOS::R23 default (IIR) reference state; EOS from Penoncello, Lemmon, Jacobsen & Shan (2003), J. Phys. Chem. Ref. Data 32(4), 1473-1499",
        },
        "states": [
            ("gas_200K_0p1MPa", "T", 200.0, "P", 100000.0, "gas"),
            ("gas_260K_0p5MPa", "T", 260.0, "P", 500000.0, "gas"),
            ("gas_290K_2MPa", "T", 290.0, "P", 2000000.0, "gas"),
            ("liquid_150K_5MPa", "T", 150.0, "P", 5000000.0, "liquid"),
            ("liquid_200K_10MPa", "T", 200.0, "P", 10000000.0, "liquid"),
            ("liquid_260K_20MPa", "T", 260.0, "P", 20000000.0, "liquid"),
            ("near_triple_120K_5MPa", "T", 120.0, "P", 5000000.0, "near_triple_liquid"),
            ("supercrit_310K_5MPa", "T", 310.0, "P", 5000000.0, "supercritical"),
            ("supercrit_350K_10MPa", "T", 350.0, "P", 10000000.0, "supercritical"),
            ("supercrit_450K_30MPa", "T", 450.0, "P", 30000000.0, "supercritical"),
            ("corner_475K_100MPa", "T", 475.0, "P", 100000000.0, "envelope_corner"),
            ("corner_300K_120MPa", "T", 300.0, "P", 120000000.0, "envelope_corner"),
            ("corner_120K_100MPa", "T", 120.0, "P", 100000000.0, "envelope_corner"),
            ("sat_liquid_0p1MPa", "P", 100000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_0p1MPa", "P", 100000.0, "Q", 1.0, "saturation_vapor"),
            ("sat_liquid_0p5MPa", "P", 500000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_0p5MPa", "P", 500000.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q30_2MPa", "P", 2000000.0, "Q", 0.3, "two_phase"),
            ("sat_liquid_4MPa", "P", 4000000.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_4MPa", "P", 4000000.0, "Q", 1.0, "saturation_vapor"),
            ("sat_liquid_140K", "T", 140.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_140K", "T", 140.0, "Q", 1.0, "saturation_vapor"),
            ("twophase_Q50_220K", "T", 220.0, "Q", 0.5, "two_phase"),
            ("sat_liquid_280K", "T", 280.0, "Q", 0.0, "saturation_liquid"),
            ("sat_vapor_280K", "T", 280.0, "Q", 1.0, "saturation_vapor"),
            ("sat_twophase_Q30_295K", "T", 295.0, "Q", 0.3, "two_phase"),
        ],
    },
}

def build_fixture(spec, props_si):
    """Return one fixture as a dict with the same key order as the JSON file."""
    fluid = spec["fluid"]
    absolute = spec.get("absoluteTolerances", {})
    thresholds = dict(NEAR_ZERO)
    if fluid == "IF97::Water":
        thresholds["Q"] = 0.01  # only the water fixture lists a quality threshold

    cases = []
    near_zero = []
    for state_id, key1, value1, key2, value2, region in spec["states"]:
        outputs = OUTPUTS[key1, key2]
        if region == "near_critical":
            outputs = outputs.replace("C", "")
        for output in outputs:
            case_id = f"{state_id}__{output}"
            value = props_si(output, key1, value1, key2, value2, fluid)
            if not math.isfinite(value):
                raise ValueError(f"{fluid} {case_id}: CoolProp returned {value}")
            if abs(value) < thresholds[output]:
                near_zero.append(case_id)
            cases.append({
                "id": case_id,
                "outputKey": output,
                "outputUnit": OUTPUT_UNITS[output],
                "inputKey1": key1,
                "inputValue1": value1,
                "inputKey2": key2,
                "inputValue2": value2,
                "expectedValue": value,
                "relativeTolerance": RELATIVE_TOLERANCE,
                "absoluteTolerance": absolute.get(output),
                "regionLabel": region,
            })

    return {
        "fixtureSchemaVersion": 1,
        "generatorVersion": GENERATOR_VERSION,
        "generatedAt": datetime.now(timezone.utc).isoformat(),
        "referenceLibrary": "CoolProp",
        "referenceLibraryVersion": COOLPROP_VERSION,
        "fluid": fluid,
        "unitSystem": "SI",
        "referenceState": spec["referenceState"],
        "tolerancePolicy": {
            "defaultRelativeTolerance": RELATIVE_TOLERANCE,
            "absoluteTolerancePolicy": "null means owner approval required; "
                                       "set a numeric value only after owner review",
            "nearZeroThresholds": thresholds,
            "approvedAbsoluteTolerances": absolute,
            "nearZeroFlaggedCases": near_zero,
        },
        # A state that CoolProp cannot evaluate stops the run instead.
        "skippedCases": [],
        "cases": cases,
    }


def to_text(fixture):
    return json.dumps(fixture, indent=2) + "\n"


def compare(new, old_text):
    """Compare a new fixture with an existing file.

    Returns (problems, identical, largest): messages for real differences, the
    number of bit-identical expected values, and the largest relative
    difference. Only generatorVersion and generatedAt may differ freely.
    """
    old = json.loads(old_text)
    problems = []
    identical = 0
    largest = 0.0

    if len(new["cases"]) != len(old["cases"]):
        problems.append(f"{len(new['cases'])} cases, existing file has {len(old['cases'])}")
    for new_case, old_case in zip(new["cases"], old["cases"]):
        a, b = new_case["expectedValue"], old_case["expectedValue"]
        if a == b:
            identical += 1
            continue
        difference = abs(a - b) / max(abs(a), abs(b))
        largest = max(largest, difference)
        if difference > CHECK_TOLERANCE:
            problems.append(f"{new_case['id']}: {a!r}, existing {b!r} (relative {difference:.1e})")

    # With the fields that may differ copied across, the text must match exactly.
    # This covers metadata, key order, case order and formatting.
    masked = dict(new, generatorVersion=old["generatorVersion"], generatedAt=old["generatedAt"])
    masked["cases"] = [
        dict(new_case, expectedValue=old_case["expectedValue"])
        for new_case, old_case in zip(new["cases"], old["cases"])
    ]
    if to_text(masked) != old_text:
        problems.append("metadata, case definitions or formatting differ")
    return problems, identical, largest


def main():
    parser = argparse.ArgumentParser(description="Generate or check the CoolProp reference fixtures.")
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--check", action="store_true",
                      help="compare with tests/fixtures and write nothing")
    mode.add_argument("--output-dir", type=Path,
                      help="write fixtures here; existing files are never overwritten")
    parser.add_argument("--fluid", nargs="+", choices=sorted(FLUIDS), default=list(FLUIDS),
                        metavar="NAME", help="only these fluids: " + ", ".join(sorted(FLUIDS)))
    args = parser.parse_args()

    try:
        import CoolProp
        from CoolProp.CoolProp import PropsSI
    except ImportError:
        sys.exit(f"CoolProp is not installed. Run: pip install CoolProp=={COOLPROP_VERSION}")
    if CoolProp.__version__ != COOLPROP_VERSION:
        sys.exit(f"CoolProp {COOLPROP_VERSION} is required, found {CoolProp.__version__}.")

    specs = [FLUIDS[name] for name in args.fluid]

    if args.output_dir:
        existing = [s["file"] for s in specs if (args.output_dir / s["file"]).exists()]
        if existing:
            sys.exit("Nothing written. These files already exist in "
                     f"{args.output_dir}: {', '.join(existing)}")
        texts = [(s["file"], to_text(build_fixture(s, PropsSI))) for s in specs]
        args.output_dir.mkdir(parents=True, exist_ok=True)
        for name, text in texts:
            # Mode "x" fails if the file has appeared in the meantime.
            with open(args.output_dir / name, "x", encoding="utf-8", newline="\n") as handle:
                handle.write(text)
            print(f"wrote {args.output_dir / name}")
        return 0

    failed = False
    for spec in specs:
        path = FIXTURE_DIR / spec["file"]
        if not path.exists():
            print(f"FAIL {spec['file']}: no existing file")
            failed = True
            continue
        fixture = build_fixture(spec, PropsSI)
        problems, identical, largest = compare(fixture, path.read_text(encoding="utf-8"))
        failed = failed or bool(problems)
        print(f"{'FAIL' if problems else 'ok  '} {spec['file']}: {identical} of "
              f"{len(fixture['cases'])} values identical, "
              f"largest relative difference {largest:.1e}")
        for problem in problems:
            print(f"     {problem}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
