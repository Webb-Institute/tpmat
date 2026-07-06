classdef tWaterSaturation < matlab.unittest.TestCase
% tWaterSaturation  Full saturation-line coverage for Water/IF97 (TASK-006 mod).
%
%   Verifies the extended saturation support:
%     - (T,Q) input pair (in addition to (P,Q));
%     - Region 3 saturated densities (623.15 K < Tsat <= Tc) via the
%       phase-equilibrium construction, cross-checked against CoolProp;
%     - (T,Q) and (P,Q) agree on the saturation curve;
%     - states above the critical point raise OutOfRange.
%
%   Numeric Region 3 reference values are CoolProp "IF97::Water" (7.2.0).

    methods (TestClassSetup)
        function forceSIUnits(tc)
            original = thermoprops.getConfig();
            PropsConfig("setUnitSystem", "SI");
            tc.addTeardown(@() PropsConfig("setUnitSystem", original.unitSystem));
        end
    end

    methods (Test)

        % (T,Q) saturated densities in Region 3 vs CoolProp "IF97::Water".
        function testRegion3SatDensity(tc)
            % {T, rhoL_CP, rhoV_CP}
            rows = {
                630.0, 544.327, 132.894
                640.0, 481.612, 177.400
                645.0, 422.569, 225.018
            };
            for i = 1:size(rows,1)
                T = rows{i,1};
                tc.verifyEqual(PropsSI("D","T",T,"Q",0,"Water"), rows{i,2}, ...
                    "RelTol", 1e-2, sprintf("rhoL at T=%g", T));
                tc.verifyEqual(PropsSI("D","T",T,"Q",1,"Water"), rows{i,3}, ...
                    "RelTol", 1e-2, sprintf("rhoV at T=%g", T));
            end
        end

        % (T,Q) and (P,Q) describe the same saturation curve.
        function testTQmatchesPQ(tc)
            for T = [350, 500, 600, 640]
                ps = PropsSI("P","T",T,"Q",0,"Water");      % psat via (T,Q)
                % Feed psat back through (P,Q); recovered T must match.
                tc.verifyEqual(PropsSI("T","P",ps,"Q",0.3,"Water"), T, ...
                    "RelTol", 1e-6, sprintf("Tsat round trip at T=%g", T));
                % Mixture enthalpy agrees between the two anchorings.
                tc.verifyEqual(PropsSI("H","T",T,"Q",0.3,"Water"), ...
                    PropsSI("H","P",ps,"Q",0.3,"Water"), "RelTol", 1e-9, ...
                    sprintf("Hmix agreement at T=%g", T));
            end
        end

        % Saturated vapor + liquid bracket the mixture; quality recovered.
        function testHighPressureTwoPhase(tc)
            % Region 3 two-phase point at 640 K, Q=0.3 (CoolProp H reference).
            Href = 2.00771e6;
            tc.verifyEqual(PropsSI("H","T",640,"Q",0.3,"Water"), Href, "RelTol", 1e-2);
            % Recover Q from (H,P) at the same saturation pressure.
            ps = PropsSI("P","T",640,"Q",0,"Water");
            tc.verifyEqual(PropsSI("Q","H",PropsSI("H","T",640,"Q",0.3,"Water"), ...
                "P",ps,"Water"), 0.3, "AbsTol", 1e-6);
        end

        % Above the critical point there is no two-phase state.
        function testAboveCriticalTemperatureOutOfRange(tc)
            tc.verifyError(@() PropsSI("D","T",648,"Q",0,"Water"), ...
                "ThermoPropsMAT:OutOfRange");
        end

        function testAboveCriticalPressureOutOfRange(tc)
            tc.verifyError(@() PropsSI("D","P",23e6,"Q",0,"Water"), ...
                "ThermoPropsMAT:OutOfRange");
        end

        % Quality outside [0,1] is rejected on the (T,Q) path.
        function testInvalidQualityTQ(tc)
            tc.verifyError(@() PropsSI("D","T",500,"Q",1.5,"Water"), ...
                "ThermoPropsMAT:OutOfRange");
        end
    end
end
