%% Getting Started with ThermoPropsMAT
% ThermoPropsMAT is a lean, portable, *native-MATLAB* thermofluid-property
% library with a CoolProp-style query interface. It returns a thermodynamic
% property from two independent state inputs, for 16 fluids, validated against
% CoolProp 7.2.0 reference fixtures to within 1%.
%
% The entire runtime is base-MATLAB code: no Python, CoolProp, MEX, Java, .NET,
% web services, or optional toolboxes are required. Minimum release: R2019b.
%
% This guide shows the basic calls, common use cases, and the primary
% limitations. For the full contract see the User Guide (docs/USER_GUIDE.md).

%% 1. A first property query
% FluidProps is the primary entry point. The 6-argument shape mirrors the
% CoolProp high-level call: an output key, two (key, value) input pairs, and a
% fluid name. SI units are the default.

% Saturation temperature of water at 1 atm (Pa in, K out):
Tsat = FluidProps("T", "P", 101325, "Q", 0, "Water")

% Enthalpy of superheated steam at 500 K, 1 MPa (J/kg):
h = FluidProps("H", "T", 500, "P", 1.0e6, "Water")

%% 2. The PropsSI alias
% PropsSI is a thin, SI-only alias for users familiar with the CoolProp
% convention. It accepts the same 6 arguments and always operates in SI.

h_alias = PropsSI("H", "T", 500, "P", 1.0e6, "Water")

%% 3. All properties at one state
% FluidState returns every supported property at a single state as a struct,
% so you read many properties from one call (drop the leading output key).

S = FluidState("T", 300, "P", 101325, "Air")

%% 4. US customary units (per call)
% Pass "US" as an optional 7th argument to FluidProps or FluidState to read
% inputs and return outputs in US customary units for that call only:
% temperature in degrees Rankine (degR, a pure ratio, no offset), pressure in
% psia, enthalpy in Btu/lbm. The default ("SI") is used when it is omitted.

h_us = FluidProps("H", "T", 900, "P", 145, "Water", "US")   % degR, psia -> Btu/lbm

%% 5. Vectorized sweeps
% The two input values may be equal-length column vectors; the result is a
% matching column vector. Keys and the fluid name stay scalar. Both value
% inputs must be the SAME length (there is no scalar broadcasting), so hold a
% constant pressure with a matching column. This makes property sweeps and
% plots a single call.

T = (300:20:560).';                                  % K, 14 points
P = 1.0e6 * ones(size(T));                            % Pa, same length as T
hsweep = FluidProps("H", "T", T, "P", P, "Water");    % J/kg
plot(T, hsweep/1e3, "-o"); grid on
xlabel("T (K)"); ylabel("h (kJ/kg)")
title("Water enthalpy at 1 MPa")

%% 6. Saturation, quality, and inversion
% Full-dome fluids support saturation queries and vapor quality, plus input
% pairs that invert the model numerically (one anchor T or P plus a constraint
% in {D,H,S,U}, or two such constraints).

psat = FluidProps("P", "T", 350, "Q", 0, "Water")        % saturation pressure at 350 K
Tsup = PropsSI("T", "P", 1.0e6, "H", 2.8e6, "Water")     % T of superheated steam from (P,H)
Q    = PropsSI("Q", "H", 1.5e6, "P", 101325, "Water")    % vapor quality from (H,P)

%% 7. Supported fluids
% Sixteen fluids are registered (short and CoolProp-style aliases, all
% case-insensitive): Water (H2O); Air (R729); Nitrogen (N2, R728);
% CarbonDioxide (CO2, R744); Ammonia (NH3, R717); Propane (R290, C3H8);
% Isobutane (R600a); and the refrigerants R134a, R32, R1234yf, R22, R12,
% R143a, R152a, R1234ze(E), and R23.
%
% Property keys accept short and long aliases: T, P, D/DMASS, H/HMASS,
% S/SMASS, U/UMASS, C/CPMASS, and Q.

D_co2 = FluidProps("D", "T", 320, "P", 5.0e6, "CarbonDioxide")   % supercritical CO2 density
cp_n2 = FluidProps("C", "T", 200, "P", 2.0e6, "Nitrogen")        % nitrogen cp

%% 8. Common use cases
% ThermoPropsMAT is well suited to:
%
% * Thermodynamic cycle analysis written in plain MATLAB (Rankine, Brayton,
%   vapor-compression, liquefaction). See the scripts under examples/.
% * Parametric and design sweeps over temperature, pressure, or quality using
%   the vectorized inputs shown above.
% * Teaching and coursework where a portable, install-free property source is
%   preferable to a compiled library.
% * Replacing CoolProp PropsSI calls in existing SI code via the drop-in
%   PropsSI alias, for the supported fluids and pairs.

%% 9. Primary limitations
% Release 1.0 is a verified, deliberately narrow slice. Keep these in mind:
%
% * No mixtures or humid air. Air is the only mixture and is treated as
%   pseudo-pure: it is single-phase only and has NO vapor quality (any Q query
%   for Air raises an error).
% * No transport properties (viscosity, thermal conductivity) yet.
% * No cycle/process functions inside the library. The examples/ folder has
%   demonstration scripts, but cycles are not part of the shipped tpmat/ code.
% * CO2 has a tiny critical-point guard (2 mK by 400 Pa), and R134a a
%   near-critical saturation cap, where states raise OutOfRange (see the User Guide section 8).
% * The liquid (T,X) -> P direction for X in {H,S,U} is ill-conditioned; prefer
%   the (P,X) direction or a pair that includes D or S.
% * PropsConfig stores a unit-system value but no property call reads it
%   automatically. Pass "SI" (default) or "US" explicitly per call.
% * Not a complete CoolProp replacement: only the documented fluids, pairs, and
%   outputs are supported, each to within 1% of its listed CoolProp backend.

%% 10. Where to go next
% * docs/USER_GUIDE.md  - full API, units, input pairs, per-fluid table, errors.
% * examples/ - runnable cycle and sweep demonstrations.
%
% Get help on any function at the command line, e.g.:  help FluidProps
