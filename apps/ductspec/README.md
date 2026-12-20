# DuctSpec

Native iPhone and Android calculators for field commissioning. Both use `com.lauraco.ductspec` and the one-time product `com.lauraco.ductspec.pro_unlock`. The stores supply prices and process purchases. Calculations and saved work orders run on the device.

## Field workflow

- Tap the pressure value or either charge reading to edit both line readings and targets. Tap bubble or dew to enter saturation temperature and solve for suction pressure. Pressures are gauge values in all three unit systems.
- Select a metering device to change the gauge calculation. Enter measured cooling airflow in the ΔT panel or Ductulator. Both use the same airflow.
- Choose equal friction, known round or known rectangular dimensions. The two cross sections share one drawing scale. In sizing and round modes the velocity is for the round duct. In rectangular mode it uses the actual rectangular area.
- Reports capture current calculations with equipment and technician details. Set the verdict yourself. Share cards omit notes and model. Address export is off by default. Names and notes may contain identifying information.
- Free access includes R-454B, R-410A, duct sizing, two saved jobs and PNG sharing. Pro adds the remaining fluids, elevation, unlimited jobs, PDF and CSV.

## Engineering basis

The bundled CSV files have identical rows in °F, bubble PSIG and dew PSIG. The apps interpolate the two monotone pressure columns independently. They require both columns to cover the measured pressure and do not extrapolate. Elevation correction uses the standard tropospheric pressure model, with inputs from −1,500 to 30,000 ft. Actual local atmospheric pressure can differ.

| Fluid | Table interval (°F) | Source |
| --- | --- | --- |
| R-454B | −38 to 150 | Daikin / Weitron PM-A2LPTC-USA_04-24, 2°F steps through 100°F, then 5°F |
| R-32 | −90 to 171 | CoolProp R32 |
| R-410A | −90 to 159 | CoolProp R410A |
| R-22 | −90 to 204 | CoolProp R22 |
| R-134a | −90 to 212 | CoolProp R134a |
| R-404A | −90 to 160 | CoolProp R404A |
| R-407C | −90 to 186 | CoolProp R407C |

The R-454B measurements came from a [transcription](https://github.com/Om3ni/Om3ni.github.io/blob/b28d557400beb32506eb8fa1e6204da510d0ae81/project-hermes/refrigerants/data/r454b.js) of the [manufacturer chart](https://cms.hvaclearningcampus.com/docs/default-source/default-document-library/pm-a2lptc-usa_04-24.pdf). At 118 PSIG, interpolation gives 42.09°F liquid and 44.76°F vapor. The UI reference uses illustrative readings. The remaining rows use [CoolProp saturation correlations](https://github.com/CoolProp/CoolProp/tree/ef20ca6ba030b72b545f60233b91c778d79527d5/dev/fluids) sampled at 1°F intervals. For pS or each of pL and pV, evaluate `Pr * exp((Tr/T) * sum(n_i * (1 - T/Tr)^t_i))` in kelvin and pascals, divide by 6894.757293, subtract 14.695949 and round to five decimals. These are engineering approximations. Review the original charts and equipment limits before field use.

Superheat uses suction dew temperature. Subcooling uses liquid bubble temperature. The gauge uses subcooling minus target for TXV and target minus superheat for fixed orifice. The fixed-orifice target is `(3 × indoor wet bulb − 80 − outdoor dry bulb) / 2` in °F. The initial 12°F SH and 10°F SC values are examples. The indication band is ±3°F. The cooling check assumes 16–22°F return-to-supply difference and 400 CFM per refrigeration ton within ±10%. These are screening rules. Follow equipment-specific targets and A2L safety procedures.

Standard air uses kinematic viscosity 0.000162 ft²/s and velocity pressure `(FPM/4005)²` in inches of water. Loss per 100 ft uses Darcy–Weisbach with Altshul–Tsal and a laminar branch below Re 2300. Roughness is 0.0005 ft for galvanized steel and 0.01 ft for flex. Rectangular friction uses the Huebscher equivalent diameter. The sizing solver bisects 0.5–600 inches. The aspect ratio range is 1–20. The velocity warnings use 900 FPM for mains and 600 FPM for branches. Fittings and compressed flex require separate allowances.

## Verification

`Audit.ps1` checks the source tree on Windows. The CI workflow runs XCTest, JVM JUnit, an instrumented Android PDF test, lint, package builds and permission checks. TestFlight checks the signed IPA, including both localized string files in each of the ten locales. The workflows are scoped to `noobclaw/laura_12_18` on `app/ductspec`. Signing and upload depend on the repository secrets referenced in the workflows. The static policy belongs at `https://256btc.com/privacy/ductspec/` and uses the support contact from the reference project.
