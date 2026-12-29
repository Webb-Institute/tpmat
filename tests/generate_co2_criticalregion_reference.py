"""Generate tests/fixtures/co2_criticalregion_reference.json (CO2 near critical).

Usage:  pip install CoolProp==7.2.0
        python tests/generate_co2_criticalregion_reference.py [output.json]

Single-phase values take density from a PT flash and then re-evaluate the state
at that density with DmolarT_INPUTS. Near the critical point CoolProp 7.2.0
evaluates cp slightly off its converged density after a PT flash alone.
"""
import datetime
import json
import pathlib
import sys

import CoolProp
import CoolProp.CoolProp as CP

UNITS = dict(T="K", P="Pa", D="kg/m^3", H="J/kg", S="J/(kg*K)", U="J/kg", C="J/(kg*K)")
TC, PC = 304.1282, 7377300.0
TOL = 1e-6
FIXTURES = pathlib.Path(__file__).resolve().parent / "fixtures"

state = CP.AbstractState("HEOS", "CarbonDioxide")
cases = []


def add(case_id, out, k1, v1, k2, v2, expected, region):
    cases.append(dict(
        id=case_id, outputKey=out, outputUnit=UNITS[out],
        inputKey1=k1, inputValue1=v1, inputKey2=k2, inputValue2=v2,
        expectedValue=expected, relativeTolerance=TOL, absoluteTolerance=None,
        regionLabel=region))


def single_phase(T, P):
    state.unspecify_phase()
    state.update(CP.PT_INPUTS, P, T)
    rho = state.rhomolar()
    state.specify_phase(CoolProp.iphase_supercritical if T >= state.T_critical()
                        else CoolProp.iphase_gas)  # skips the flash; density is given
    state.update(CP.DmolarT_INPUTS, rho, T)
    return dict(D=state.rhomass(), H=state.hmass(), S=state.smass(),
                U=state.umass(), C=state.cpmass())


def saturated(inputs, a, b):
    state.unspecify_phase()
    state.update(inputs, a, b)
    return dict(T=state.T(), P=state.p(), D=state.rhomass(), H=state.hmass(),
                S=state.smass(), U=state.umass())


def region(T, P):
    if T >= TC:
        return "critical_supercritical" if P >= PC else "critical_gas"
    psat = saturated(CP.QT_INPUTS, 0, T)["P"]
    return "critical_liquid" if P > psat else "critical_gas"


def label(x):
    return f"{x:.8g}".replace(".", "p")


points = [(T, P * 1e6) for T in (296., 300., 303., 304., 304.5, 305., 308., 312., 316.)
          for P in (6.6, 7.0, 7.3, 7.4, 7.7, 8.5, 10.)]
points += [(304.1282, 7.36e6), (304.1282, 7.39e6), (304.14, 7.38e6),
           (304.13, 7.3776e6), (304.12, 7.37e6), (304.12, 7.38e6)]
# Outside 296-316 K / 6.6-10 MPa, but the nonanalytic terms still move cp by 1-4 %.
points += [(298.05, 6.49e6), (316.29, 9.7e6), (319.34, 10.4e6), (322.38, 10.6e6)]
for T, P in points:
    for out, value in single_phase(T, P).items():
        add(f"crit_{label(T)}K_{label(P / 1e6)}MPa__{out}", out, "T", T, "P", P,
            value, region(T, P))

for T, P in [(300., 7.4e6), (305., 7.4e6), (305., 8e6), (308., 8.5e6),
             (312., 9e6), (304.5, 7.4e6), (303., 7.0e6)]:
    ref = single_phase(T, P)
    base = f"crit_{label(T)}K_{label(P / 1e6)}MPa"
    for x in "DHSU":
        add(f"{base}__T_from_P{x}", "T", "P", P, x, ref[x], T, "critical_inversion")
    if T > TC:  # (T,X) -> P is ill-conditioned in the liquid
        for x in "DHSU":
            add(f"{base}__P_from_T{x}", "P", "T", T, x, ref[x], P, "critical_inversion")

for T in (296., 300., 303., 304., 304.1, 304.12):
    for Q in (0., .5, 1.):
        ref = saturated(CP.QT_INPUTS, Q, T)
        for out in "PDHSU":
            add(f"critsat_{label(T)}K_Q{int(Q * 100)}__{out}", out, "T", T, "Q", Q,
                ref[out], "critical_saturation")
for P in (6.7e6, 7.2e6, 7.37e6, 7.377e6):
    for Q in (0., 1.):
        ref = saturated(CP.PQ_INPUTS, P, Q)
        for out in "TDHSU":
            add(f"critsat_{label(P / 1e6)}MPa_Q{int(Q * 100)}__{out}", out, "P", P, "Q", Q,
                ref[out], "critical_saturation")

assert len({c["id"] for c in cases}) == len(cases)

# Reference-state and policy metadata are shared with the main CO2 fixture.
doc = json.loads((FIXTURES / "co2_spanwagner1996_reference.json").read_text("utf-8"))
doc["generatorVersion"] = "critical-region-1.0"
doc["generatedAt"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
doc["referenceLibraryVersion"] = CoolProp.__version__
doc["tolerancePolicy"]["defaultRelativeTolerance"] = TOL
doc["cases"] = cases
target = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else FIXTURES / "co2_criticalregion_reference.json"
target.write_text(json.dumps(doc, indent=2, ensure_ascii=False) + "\n", "utf-8")
print(f"{len(cases)} cases -> {target}")
