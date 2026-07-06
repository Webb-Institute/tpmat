classdef tConversions < matlab.unittest.TestCase
% tConversions  Unit tests for the SI/USCS conversion layer (TASK-002).
%
%   Tests cover:
%     - Round-trip SI → USCS → SI for all eight canonical keys.
%     - Round-trip USCS → SI → USCS for all eight canonical keys.
%     - Explicit Rankine↔Kelvin ratio: T_degR = T_K * 1.8.
%     - Quality (Q) is unchanged in both unit systems.
%     - Long aliases (DMASS, HMASS, etc.) resolve to same canonical factor.
%     - Unrecognized key throws ThermoPropsMAT:InvalidPropertyKey in both
%       convertInputsToSI and convertOutputFromSI.
%     - In SI mode all keys are identity (no conversion).
%
%   Run with:
%     addpath("tpmat"); results = runtests("tests/tConversions.m");

    % =========================================================================
    % Shared tolerances
    % =========================================================================
    properties (Constant)
        % Double-precision multiplication/division round-trip; IEEE 754
        % guarantees the relative error is at most a few ULPs.
        RoundTripRelTol = 1e-12;
    end

    % =========================================================================
    % Helpers
    % =========================================================================
    methods (Access = private)
        function checkRoundTrip(tc, key, siValue)
            % Convert SI → USCS → SI and verify recovery within RelTol.
            uscsValue  = thermoprops.convertOutputFromSI(key, siValue, "US");
            siRecovered = thermoprops.convertInputsToSI(key, uscsValue, "US");
            tc.verifyEqual(siRecovered, siValue, "RelTol", tc.RoundTripRelTol, ...
                sprintf("Round-trip SI→USCS→SI failed for key '%s'", key));
        end

        function checkRoundTripUSCS(tc, key, uscsValue)
            % Convert USCS → SI → USCS and verify recovery within RelTol.
            siValue    = thermoprops.convertInputsToSI(key, uscsValue, "US");
            uscsRecovered = thermoprops.convertOutputFromSI(key, siValue, "US");
            tc.verifyEqual(uscsRecovered, uscsValue, "RelTol", tc.RoundTripRelTol, ...
                sprintf("Round-trip USCS→SI→USCS failed for key '%s'", key));
        end
    end

    % =========================================================================
    % Round-trip SI → USCS → SI for each canonical key
    % =========================================================================

    methods (Test)

        function testRoundTripT(tc)
            tc.checkRoundTrip("T", 500.0);   % 500 K
        end

        function testRoundTripP(tc)
            tc.checkRoundTrip("P", 1.0e6);   % 1 MPa
        end

        function testRoundTripD(tc)
            tc.checkRoundTrip("D", 1000.0);  % liquid water density
        end

        function testRoundTripH(tc)
            tc.checkRoundTrip("H", 2.5e6);   % ~2500 kJ/kg steam
        end

        function testRoundTripS(tc)
            tc.checkRoundTrip("S", 7000.0);  % ~7 kJ/(kg·K)
        end

        function testRoundTripU(tc)
            tc.checkRoundTrip("U", 2.0e6);   % ~2000 kJ/kg
        end

        function testRoundTripC(tc)
            tc.checkRoundTrip("C", 4186.0);  % ~liquid-water cp
        end

        function testRoundTripQ(tc)
            % Q is dimensionless; round-trip must be exact.
            tc.checkRoundTrip("Q", 0.5);
        end

        % =====================================================================
        % Round-trip USCS → SI → USCS
        % =====================================================================

        function testRoundTripUSCS_T(tc)
            tc.checkRoundTripUSCS("T", 900.0);   % 900 degR ≈ 500 K
        end

        function testRoundTripUSCS_P(tc)
            tc.checkRoundTripUSCS("P", 145.0);   % ~145 psia ≈ 1 MPa
        end

        function testRoundTripUSCS_D(tc)
            tc.checkRoundTripUSCS("D", 62.43);   % ~62.4 lbm/ft^3 ≈ 1000 kg/m^3
        end

        function testRoundTripUSCS_H(tc)
            tc.checkRoundTripUSCS("H", 1000.0);  % 1000 Btu/lbm
        end

        function testRoundTripUSCS_S(tc)
            tc.checkRoundTripUSCS("S", 1.0);     % 1 Btu/(lbm·degR)
        end

        function testRoundTripUSCS_U(tc)
            tc.checkRoundTripUSCS("U", 800.0);   % 800 Btu/lbm
        end

        function testRoundTripUSCS_C(tc)
            tc.checkRoundTripUSCS("C", 0.999);   % ~1 Btu/(lbm·degR)
        end

        function testRoundTripUSCS_Q(tc)
            tc.checkRoundTripUSCS("Q", 0.75);
        end

        % =====================================================================
        % Explicit Rankine↔Kelvin ratio check
        % NIST SP 811: 1 degR = (5/9) K; equivalently T_degR = T_K * 1.8
        % =====================================================================

        function testRankineKelvinRatio(tc)
            % 500 K expressed in Rankine must equal 500 * 1.8 = 900 degR.
            T_K    = 500.0;
            T_degR = thermoprops.convertOutputFromSI("T", T_K, "US");
            tc.verifyEqual(T_degR, T_K * 1.8, "RelTol", tc.RoundTripRelTol, ...
                "500 K should convert to 900 degR (ratio 1.8)");
        end

        function testKelvinRankineRatio(tc)
            % 900 degR expressed in Kelvin must equal 900 / 1.8 = 500 K.
            T_degR = 900.0;
            T_K    = thermoprops.convertInputsToSI("T", T_degR, "US");
            tc.verifyEqual(T_K, T_degR / 1.8, "RelTol", tc.RoundTripRelTol, ...
                "900 degR should convert to 500 K (ratio 1/1.8)");
        end

        function testRankineAbsoluteZero(tc)
            % 0 K = 0 degR (no offset in the Rankine scale).
            T_degR = thermoprops.convertOutputFromSI("T", 0.0, "US");
            tc.verifyEqual(T_degR, 0.0, "AbsTol", 1e-15, ...
                "0 K must map to 0 degR (pure ratio, no offset)");
        end

        % =====================================================================
        % Quality Q passes through unchanged in both unit systems
        % =====================================================================

        function testQPassThroughSI(tc)
            tc.verifyEqual(thermoprops.convertInputsToSI("Q", 0.5, "SI"), 0.5);
            tc.verifyEqual(thermoprops.convertOutputFromSI("Q", 0.5, "SI"), 0.5);
        end

        function testQPassThroughUSCS(tc)
            tc.verifyEqual(thermoprops.convertInputsToSI("Q", 0.3, "US"), 0.3);
            tc.verifyEqual(thermoprops.convertOutputFromSI("Q", 0.3, "US"), 0.3);
        end

        % =====================================================================
        % Long aliases resolve to the same conversion as the short form
        % =====================================================================

        function testDMASSEqualsD(tc)
            siVal = thermoprops.convertInputsToSI("DMASS", 62.43, "US");
            tc.verifyEqual(siVal, thermoprops.convertInputsToSI("D", 62.43, "US"), ...
                "RelTol", tc.RoundTripRelTol);
        end

        function testHMASSEqualsH(tc)
            siVal = thermoprops.convertInputsToSI("HMASS", 1000.0, "US");
            tc.verifyEqual(siVal, thermoprops.convertInputsToSI("H", 1000.0, "US"), ...
                "RelTol", tc.RoundTripRelTol);
        end

        function testSMASSEqualsS(tc)
            siVal = thermoprops.convertInputsToSI("SMASS", 1.0, "US");
            tc.verifyEqual(siVal, thermoprops.convertInputsToSI("S", 1.0, "US"), ...
                "RelTol", tc.RoundTripRelTol);
        end

        function testUMASSEqualsU(tc)
            siVal = thermoprops.convertInputsToSI("UMASS", 800.0, "US");
            tc.verifyEqual(siVal, thermoprops.convertInputsToSI("U", 800.0, "US"), ...
                "RelTol", tc.RoundTripRelTol);
        end

        function testCPMASSEqualsC(tc)
            siVal = thermoprops.convertInputsToSI("CPMASS", 0.999, "US");
            tc.verifyEqual(siVal, thermoprops.convertInputsToSI("C", 0.999, "US"), ...
                "RelTol", tc.RoundTripRelTol);
        end

        % =====================================================================
        % SI mode is identity for all keys
        % =====================================================================

        function testSIModeIdentityForAllKeys(tc)
            keys   = ["T", "P", "D", "DMASS", "H", "HMASS", "S", "SMASS", ...
                      "U", "UMASS", "C", "CPMASS", "Q"];
            values = [500, 1e6, 1000, 1000, 2.5e6, 2.5e6, 7000, 7000, ...
                      2e6, 2e6, 4186, 4186, 0.5];
            for i = 1:numel(keys)
                inSI  = thermoprops.convertInputsToSI(keys(i), values(i), "SI");
                outSI = thermoprops.convertOutputFromSI(keys(i), values(i), "SI");
                tc.verifyEqual(inSI,  values(i), "RelTol", tc.RoundTripRelTol, ...
                    sprintf("convertInputsToSI SI-mode identity failed for key '%s'", keys(i)));
                tc.verifyEqual(outSI, values(i), "RelTol", tc.RoundTripRelTol, ...
                    sprintf("convertOutputFromSI SI-mode identity failed for key '%s'", keys(i)));
            end
        end

        % =====================================================================
        % Unrecognized key throws InvalidPropertyKey
        % =====================================================================

        function testUnrecognizedKeyInConvertInputs(tc)
            tc.verifyError( ...
                @() thermoprops.convertInputsToSI("BADKEY", 1.0, "US"), ...
                "ThermoPropsMAT:InvalidPropertyKey");
        end

        function testUnrecognizedKeyInConvertOutput(tc)
            tc.verifyError( ...
                @() thermoprops.convertOutputFromSI("BADKEY", 1.0, "US"), ...
                "ThermoPropsMAT:InvalidPropertyKey");
        end

        function testUnrecognizedKeyInConvertInputsSI(tc)
            tc.verifyError( ...
                @() thermoprops.convertInputsToSI("VISCOSITY", 1.0, "SI"), ...
                "ThermoPropsMAT:InvalidPropertyKey");
        end

        % =====================================================================
        % Specific numeric spot-checks against known conversion values
        % =====================================================================

        function testPressureSpotCheck(tc)
            % 1 atm ≈ 14.696 psia → expected ≈ 101325 Pa
            % More direct: 1 psia * 6894.757 = 6894.757 Pa
            P_SI = thermoprops.convertInputsToSI("P", 1.0, "US");
            tc.verifyEqual(P_SI, 6894.757, "RelTol", 1e-7, ...
                "1 psia should equal 6894.757 Pa (NIST SP 811)");
        end

        function testDensitySpotCheck(tc)
            % 1 lbm/ft^3 * 16.01846 = 16.01846 kg/m^3
            D_SI = thermoprops.convertInputsToSI("D", 1.0, "US");
            tc.verifyEqual(D_SI, 16.01846, "RelTol", 1e-7, ...
                "1 lbm/ft^3 should equal 16.01846 kg/m^3 (NIST SP 811)");
        end

        function testEnthalpySpotCheck(tc)
            % 1 Btu/lbm * 2326.0 = 2326.0 J/kg
            H_SI = thermoprops.convertInputsToSI("H", 1.0, "US");
            tc.verifyEqual(H_SI, 2326.0, "RelTol", 1e-12, ...
                "1 Btu/lbm should equal 2326.0 J/kg (NIST SP 811, IT Btu)");
        end

        function testEntropySpotCheck(tc)
            % 1 Btu/(lbm*degR) * 4186.8 = 4186.8 J/(kg*K)
            S_SI = thermoprops.convertInputsToSI("S", 1.0, "US");
            tc.verifyEqual(S_SI, 4186.8, "RelTol", 1e-12, ...
                "1 Btu/(lbm*degR) should equal 4186.8 J/(kg*K) (NIST SP 811)");
        end

    end
end
