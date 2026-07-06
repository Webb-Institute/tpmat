function value = PropsSI(outputKey, inputKey1, inputValue1, inputKey2, inputValue2, fluidName)
% PropsSI  SI-only compatibility alias for FluidProps (CoolProp convention).
%
%   value = PropsSI(outputKey, inputKey1, inputValue1, inputKey2, inputValue2, fluidName)
%
%   PropsSI mirrors the CoolProp high-level call
%   PropsSI(Output, Name1, Prop1, Name2, Prop2, Fluid) and ALWAYS operates in SI.
%   It is a thin wrapper kept for users familiar with CoolProp; the primary
%   MATLAB-native entry point is FluidProps, which takes an optional 7th argument
%   to select the unit system per call (TASK-036).
%
%   PropsSI simply forwards to FluidProps with the SI unit system pinned, so it is
%   independent of any PropsConfig session setting and has no side effect on it.
%
%   Vectorized inputs are forwarded unchanged: inputValue1 and inputValue2 may be
%   equal-length column vectors (see FluidProps).
%
%   Examples
%     h = PropsSI("H", "T", 500, "P", 1e6, "Water");   % always SI in/out
%
%   See also FluidProps, PropsConfig

    value = FluidProps(outputKey, inputKey1, inputValue1, ...
                       inputKey2, inputValue2, fluidName, "SI");
end
