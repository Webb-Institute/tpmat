#!/usr/bin/env python3
"""
audit_native_vs_coolprop.py
Development-only native-vs-CoolProp deviation audit & band-sizing helper (TASK-023).

Reads a native (T,P) grid produced by tests/export_native_grid.m (the raw
native Helmholtz EOS surface, with the fluid wrapper's exclusion-band and
melting-line guards bypassed), evaluates the pinned CoolProp backend at the
same nodes, and reports where the native output deviates from CoolProp by more
than a relative threshold (default 1 %).  It then proposes a CONSERVATIVE
rectangular exclusion band: the (T,P) bounding box of every node whose worst
output exceeds the threshold.

This gives every Helmholtz fluid a systematic accuracy check and, where one is
needed, a defensible derivation of an exclusion band.

Reading the output: a node landing exactly on the critical point (Tc, pc) will
always flag on cp (C), because cp diverges there for ANY equation of state —
that is a physical singularity, not a model defect, and shows up as a
degenerate single-point "band".  A genuine accuracy hole (e.g. an omitted
residual term family) instead produces a BROAD cp-driven region while D,H,S,U
stay small; a fully validated fluid (e.g. Nitrogen) shows D,H,S,U ~0 and only the
critical-point cp singularity.

NOT runtime functionality and NOT invoked by any ordinary MATLAB test.  CoolProp
is used ONLY here as the reference oracle, consistent with the project's
validation rules.  A proposed band is EVIDENCE ONLY and must still be
owner-approved before it is encoded in a fluid's data file.

Typical use:
    # 1) in MATLAB:   addpath("tpmat"); f = export_native_grid("co2");
    # 2) then:
    python tests/audit_native_vs_coolprop.py --native /path/to/native_grid_carbondioxide.json

Options:
    --native PATH      native-grid JSON from export_native_grid.m (required)
    --threshold FLOAT  relative-deviation threshold (default 0.01 = 1 %)
    --outputs LIST     comma-separated subset of D,H,S,U,C (default all present)

Requirements:
    pip install CoolProp==7.2.0
"""

import argparse
import json
import math
import sys

import CoolProp
import CoolProp.CoolProp as CP

# Near-zero floors (SI, mass basis) below which a relative deviation is not
# meaningful; the node is reported on absolute terms instead of inflating the
# relative metric.  Mirrors the near-zero handling in the fixture generator.
NEAR_ZERO = {"D": 1e-3, "H": 1e2, "S": 1.0, "U": 1e2, "C": 1.0}

# Native output key -> CoolProp high-level PropsSI key (all mass basis).
CP_KEY = {"D": "D", "H": "H", "S": "S", "U": "U", "C": "C"}


def rel_dev(native, ref, key):
    """Relative deviation, with a near-zero absolute fallback."""
    if native is None or not math.isfinite(native):
        return None
    denom = abs(ref)
    if denom < NEAR_ZERO.get(key, 0.0):
        # Reference is ~0: fall back to an absolute-vs-floor ratio so a tiny
        # absolute mismatch does not read as a huge relative one.
        return abs(native - ref) / NEAR_ZERO.get(key, 1.0)
    return abs(native - ref) / denom


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--native", required=True,
                    help="native-grid JSON from export_native_grid.m")
    ap.add_argument("--threshold", type=float, default=0.01,
                    help="relative-deviation threshold (default 0.01 = 1%%)")
    ap.add_argument("--outputs", default="",
                    help="comma-separated subset of D,H,S,U,C (default: all present)")
    args = ap.parse_args(argv)

    with open(args.native, "r") as fh:
        grid = json.load(fh)

    backend = grid["backend"]
    fluid = grid.get("fluid", backend)
    outputs = [o for o in (grid.get("outputs") or ["D", "H", "S", "U", "C"])]
    if args.outputs:
        want = [o.strip().upper() for o in args.outputs.split(",") if o.strip()]
        outputs = [o for o in outputs if o in want]

    cases = grid["cases"]
    print(f"Audit: {fluid}  (CoolProp {CoolProp.__version__}, backend {backend!r})")
    print(f"  nodes={len(cases)}  outputs={','.join(outputs)}  "
          f"threshold={args.threshold:.3g}")

    worst = {o: 0.0 for o in outputs}
    worst_at = {o: None for o in outputs}
    flagged = []          # (T, P, worst_output, worst_dev)
    n_native_ok = 0
    n_cp_fail = 0

    for c in cases:
        if not c.get("ok", False):
            continue
        T = c["T_K"]
        P = c["P_Pa"]
        n_native_ok += 1
        node_worst = 0.0
        node_key = None
        for o in outputs:
            try:
                ref = CP.PropsSI(CP_KEY[o], "T", T, "P", P, backend)
            except Exception:
                n_cp_fail += 1
                continue
            d = rel_dev(c.get(o), ref, o)
            if d is None:
                continue
            if d > worst[o]:
                worst[o] = d
                worst_at[o] = (T, P)
            if d > node_worst:
                node_worst = d
                node_key = o
        if node_worst > args.threshold:
            flagged.append((T, P, node_key, node_worst))

    print(f"  native-ok nodes={n_native_ok}  coolprop-eval failures={n_cp_fail}")
    print("\nWorst relative deviation per output:")
    for o in outputs:
        loc = worst_at[o]
        loc_s = f"at T={loc[0]:.3f} K, P={loc[1]:.4g} Pa" if loc else "(n/a)"
        print(f"  {o}: {worst[o]*100:8.4f} %   {loc_s}")

    if not flagged:
        print(f"\nNo node exceeds {args.threshold*100:.3g} % — no exclusion band suggested.")
        return 0

    Ts = [f[0] for f in flagged]
    Ps = [f[1] for f in flagged]
    print(f"\n{len(flagged)} node(s) exceed {args.threshold*100:.3g} %.")
    print("Suggested CONSERVATIVE exclusion band (bounding box of flagged nodes):")
    print(f"  {min(Ts):.3f} K <= T <= {max(Ts):.3f} K")
    print(f"  {min(Ps):.6g} Pa <= P <= {max(Ps):.6g} Pa")
    drivers = sorted({f[2] for f in flagged})
    print(f"  driven by: {', '.join(drivers)}")
    print("\nNOTE: a proposed band is EVIDENCE ONLY; it must be owner-approved "
          "before being encoded in the fluid data file (per TASK-023).")

    # Show the few worst offenders for the record.
    flagged.sort(key=lambda f: f[3], reverse=True)
    print("\nWorst flagged nodes:")
    for T, P, key, dev in flagged[:8]:
        print(f"  T={T:8.3f} K  P={P:12.6g} Pa  {key}={dev*100:7.3f} %")
    return 0


if __name__ == "__main__":
    sys.exit(main())
