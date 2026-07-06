function value = FluidProps(outputKey, inputKey1, inputValue1, inputKey2, inputValue2, fluidName, unitSystem)
% FluidProps  Query a thermodynamic property from two independent state inputs.
%
%   value = FluidProps(outputKey, inputKey1, inputValue1, inputKey2, inputValue2, fluidName)
%   value = FluidProps(outputKey, inputKey1, inputValue1, inputKey2, inputValue2, fluidName, unitSystem)
%
%   FluidProps is the primary, MATLAB-native property-query entry point. It shares
%   the same first-6-argument shape as the CoolProp high-level call
%   (Output, Name1, Prop1, Name2, Prop2, Fluid), plus an optional 7th argument that
%   selects the unit system for that call only.
%   All internal calculations and model evaluations use SI.
%
%   Unit system (per-call; TASK-036)
%     The optional 7th argument unitSystem is "SI" (default) or "US" and applies
%     to that call only. When omitted, FluidProps operates in SI REGARDLESS of any
%     PropsConfig("setUnitSystem", ...) session setting — each call is explicit and
%     side-effect-free with respect to unit system. To use a session setting, pass
%     it explicitly, e.g. FluidProps(..., PropsConfig("get").unitSystem).
%
%   PropsSI is retained as a thin, SI-only compatibility alias for users familiar
%   with the CoolProp convention; see PropsSI.
%
%   Arguments
%     outputKey    Property to compute.                 String or char, e.g. "H".
%     inputKey1    First input property key.            String or char, e.g. "T".
%     inputValue1  First input property value.          Finite scalar or column vector.
%     inputKey2    Second input property key.           String or char, e.g. "P".
%     inputValue2  Second input property value.         Finite scalar or column vector.
%     fluidName    Fluid identifier.                    String or char, e.g. "Water".
%     unitSystem   Unit system for this call (optional). "SI" (default) or "US".
%
%   Returns
%     value        Computed property in the selected unit system. A scalar when
%                  both inputs are scalar; a column vector matching the input length
%                  when the inputs are column vectors.
%
%   Vectorized inputs
%     inputValue1 and inputValue2 may be equal-length column vectors; the property
%     is evaluated element-wise and a column vector is returned. The two value
%     vectors must have the same length (no broadcasting) — unequal lengths throw
%     ThermoPropsMAT:InvalidInputValue. outputKey, the input keys, and fluidName
%     remain scalar. Hoisting key validation and the unit-config read out of the
%     element loop makes a vectorized call faster than a scalar FluidProps loop.
%
%   Property keys (case-insensitive; short and long aliases accepted)
%     T / —        Absolute temperature     SI: K           US: degR
%     P / —        Absolute pressure        SI: Pa          US: psia
%     D / DMASS    Mass density             SI: kg/m^3      US: lbm/ft^3
%     H / HMASS    Specific enthalpy        SI: J/kg        US: Btu/lbm
%     S / SMASS    Specific entropy         SI: J/(kg*K)    US: Btu/(lbm*degR)
%     U / UMASS    Specific internal energy SI: J/kg        US: Btu/lbm
%     C / CPMASS   Isobaric specific heat   SI: J/(kg*K)    US: Btu/(lbm*degR)
%     Q / —        Vapor quality            dimensionless   dimensionless
%
%   US (USCS) note: temperature uses absolute Rankine (degR), NOT degrees Fahrenheit.
%
%   Errors thrown
%     ThermoPropsMAT:InvalidPropertyKey   – key or alias is unrecognized
%     ThermoPropsMAT:InvalidInputValue    – input value is non-finite (Inf or NaN)
%     ThermoPropsMAT:InvalidUnitSystem    – unitSystem is not "SI" or "US"
%     ThermoPropsMAT:UnsupportedFluid     – fluid has no registry entry
%     ThermoPropsMAT:NoImplementedModel   – fluid registered; native model pending
%
%   Examples
%     h = FluidProps("H", "T", 500,    "P", 1e6,  "Water");          % SI (default)
%     h = FluidProps("H", "T", 900,    "P", 145,  "Water", "US");  % degR, psia -> Btu/lbm
%     h = FluidProps("HMASS", "t", 500, "p", 1e6, "Water");          % long alias, lowercase
%
%   See also PropsConfig, PropsSI

    arguments
        outputKey   (1,1) string
        inputKey1   (1,1) string
        inputValue1 (:,1) double
        inputKey2   (1,1) string
        inputValue2 (:,1) double
        fluidName   (1,1) string
        unitSystem  (1,1) string = "SI"
    end

    % --- Step 1: validate the unit system (per-call; default SI). -------------
    % PropsConfig is intentionally NOT read here: each FluidProps call is explicit
    % about its unit system (TASK-036). Pass PropsConfig("get").unitSystem to honour
    % a session setting.
    if ~ismember(unitSystem, ["SI", "US"])
        error("ThermoPropsMAT:InvalidUnitSystem", ...
            "Unit system ""%s"" is not supported.\n" + ...
            "  Supported unit systems: SI, US\n" + ...
            "  Omit the 7th argument for SI, or pass ""SI"" / ""US"".", ...
            unitSystem);
    end

    % --- Step 2: validate keys and numeric inputs. ----------------------------
    % Throws ThermoPropsMAT:InvalidPropertyKey or ThermoPropsMAT:InvalidInputValue.
    % Also enforces the equal-length requirement for vector inputs (no broadcasting).
    thermoprops.validateQuery(outputKey, inputKey1, inputValue1, ...
                              inputKey2, inputValue2, fluidName);

    % dispatch carries a cfg struct for forward compatibility; build it from the
    % per-call unit system (no PropsConfig read).
    cfg = struct("unitSystem", unitSystem);

    % --- Step 3 (hoisted; TASK-044 O3): resolve the SI conversion factors once. -
    % inputKey1/inputKey2/outputKey are constant across elements, so the
    % canonical-key lookup and toSI factor (thermoprops.convertInputsToSI /
    % convertOutputFromSI's own logic) only need to run once per call, not once
    % per vector element. In SI mode the factors are exactly 1, so multiplying/
    % dividing by them is bit-identical to the unconverted value.
    if unitSystem == "SI"
        factor1 = 1; factor2 = 1; outFactor = 1;
    else
        defs = thermoprops.unitDefinitions();
        factor1   = defs.toSI.(defs.canonical.(upper(inputKey1)));
        factor2   = defs.toSI.(defs.canonical.(upper(inputKey2)));
        outFactor = defs.toSI.(defs.canonical.(upper(outputKey)));
    end

    % --- Steps 3–5: evaluate element-wise. ------------------------------------
    % validateQuery has confirmed numel(inputValue1) == numel(inputValue2). The
    % per-call fixed overhead (validation, factor resolution) is paid once above;
    % the element loop only repeats the unavoidable per-state model evaluation.
    n = numel(inputValue1);
    value = zeros(n, 1);
    for i = 1:n
        % Step 3: convert inputs from the selected unit system to SI.
        inputValue1_SI = inputValue1(i) * factor1;
        inputValue2_SI = inputValue2(i) * factor2;

        % Step 4: dispatch to the native fluid model (SI in/out).
        value_SI = thermoprops.dispatch(outputKey, inputKey1, inputValue1_SI, ...
                                        inputKey2, inputValue2_SI, fluidName, cfg);

        % Step 5: convert SI result back to the selected unit system.
        value(i) = value_SI / outFactor;
    end
end
