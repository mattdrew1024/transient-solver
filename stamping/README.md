# Circuit CSV format and `build_mna`

One CSV describes one circuit. The GUI writes it; the integration team's
`build_mna` reads it and produces exactly the inputs Lasha's `runSolver`
takes. This replaces the seven inspector CSVs for the solver pipeline.

```matlab
mna = build_mna('my_circuit.csv');          % or build_mna(T) with a table
[xPlot, MPlot, x, M, t] = runSolver(mna.C, mna.dCxdp, mna.G, mna.dGxdp, ...
    mna.F, mna.dFdx, mna.B, mna.lnth, h, time, mna.path);
```

Two tests check it (both run as part of `main('test')`):

- `test_build_mna` compares it against the four hand-built circuits in
  `testRun.mlx`.
- `test_known_circuits` runs ten textbook circuits, from a voltage divider
  up to a diode-clamped RC circuit. For each one it checks that the stamps
  match a hand-stamped reference, and that the solver's x(t) and dx/dp
  match the known answer. The circuits, their matrices and the maths are
  in `tests/circuits/known/README.md`.

## Input: the circuit CSV

One row per part. The first line is the header, in this order:

```csv
Designator,Type,NodePos,NodeNeg,Value,Waveform,Amplitude,Frequency,Phase,IC,Sensitivity,Expression,Derivative
```

| Column | Used by | Meaning | Units |
| --- | --- | --- | --- |
| `Designator` | all | Unique name: R1, C2, V1, … | |
| `Type` | all | `R`, `C`, `L`, `V`, `I`, `NL` or `IC` (table below) | |
| `NodePos` | all | First terminal's node name. Ground is `0` (or `gnd`) | |
| `NodeNeg` | all except IC | Second terminal's node name | |
| `Value` | R, C, L, V, I, IC | Resistance, capacitance, inductance, DC level of a source, or node voltage for IC | Ω, F, H, V, A |
| `Waveform` | V, I | `DC` (default) or `SIN` | |
| `Amplitude` | V, I | SIN peak amplitude. The source is `Value + Amplitude·sin(2π·Frequency·t + Phase)` | V, A |
| `Frequency` | V, I | SIN frequency | Hz |
| `Phase` | V, I | SIN phase shift (default 0) | rad |
| `IC` | C, L | Initial capacitor voltage (NodePos − NodeNeg) or inductor current. Blank = 0 | V, A |
| `Sensitivity` | R, C, L | `1` to include this part's value as a sensitivity parameter p. Blank = 0 | |
| `Expression` | NL | Current through the part as a MATLAB expression in `v`, e.g. `v.^2` | A |
| `Derivative` | NL | dI/dv as a MATLAB expression in `v`, e.g. `2*v`. If blank, a numeric derivative is used, with a warning | A/V |

Rules:

- **All values in base SI units**, as plain numbers: `1e-6`, not `1 uF`. The GUI converts.
- Leave unused cells empty. Column order matters only for readability; names matter.
- Node names can be anything (`n1`, `out`, `3`). They are numbered in natural order (n1, n2, …, n10).
- Sensitivity parameters are numbered in the order their rows appear.

| Type | Part | Notes |
| --- | --- | --- |
| `R` | Resistor | Sensitivity is with respect to the conductance g = 1/R, as in Lasha's examples |
| `C` | Capacitor | `IC` sets the starting voltage, if one terminal is ground |
| `L` | Inductor | Adds a current unknown. Stamped as in the MNA notes, section 1.9; still to confirm with Lasha |
| `V` | Voltage source | Adds a current unknown. NodePos is the + terminal |
| `I` | Current source | Current flows through the source from NodeNeg to NodePos, so it is injected into NodePos |
| `NL` | Nonlinear two-terminal part (diode, nonlinear resistor) | Current `Expression(v)` flows from NodePos to NodeNeg through the part, v = v(NodePos) − v(NodeNeg). A diode is `1e-14*(exp(v/0.02585)-1)` with Derivative `1e-14/0.02585*exp(v/0.02585)` |
| `IC` | Starting node voltage | `NodePos` = the node, `Value` = its voltage at t = 0. Wins over part ICs |

Example: Lasha's Path 3 circuit (`tests/circuits/lasha/lasha_path3.csv`):

```csv
Designator,Type,NodePos,NodeNeg,Value,Waveform,Amplitude,Frequency,Phase,IC,Sensitivity,Expression,Derivative
V1,V,n1,0,6,DC,,,,,,,
R1,R,n1,n2,0.2,,,,,,1,,
C1,C,n2,0,3,,,,,,1,,
NL1,NL,n2,0,,,,,,,,v.^2,2*v
```

A charged capacitor and a sine source, for comparison:

```csv
V1,V,in,0,0,SIN,5,1000,0,,,,
C1,C,out,0,1e-6,,,,,2.5,,,
```

### For the GUI team: mapping from Simscape blocks

| Simscape block | Type | Value | Other columns |
| --- | --- | --- | --- |
| Resistor | R | `R` | |
| Capacitor | C | `c` | IC from `vc` when its "specify" option is on |
| Inductor | L | `l` | IC from `i_L` when specified |
| DC Voltage Source / Voltage Source (DC) | V | `dc_voltage` | Waveform `DC` |
| AC Voltage Source / Voltage Source (AC) | V | `dc_voltage` (0 if absent) | `SIN`, Amplitude `ac_voltage`, Frequency `ac_frequency`, Phase `ac_shift` |
| Current sources | I | same as voltage, with the `*_current` parameters | check Simscape's current direction matches the I rule above |
| Diode | NL | | Expression and Derivative from the diode's parameters |
| Electrical Reference | — | becomes node `0` | |

Solver Configuration, sensors and converter blocks don't appear in the CSV.

Parameter names are as they appear in the inspector's `parameters.csv`. `R`, `c`,
`vc`, `dc_voltage`, `ac_voltage`, `ac_frequency` and `ac_shift` are confirmed
from `test_linear_RC`; check the inductor and current-source names on a real
model.

## Output: the `mna` struct

| Field | Size | Contents |
| --- | --- | --- |
| `G` | n × n | Resistor conductances and the ±1 entries of voltage sources and inductors |
| `C` | n × n | Capacitances, and −L on each inductor's current row |
| `B` | sources × 3 cell | `{stamp, value or @(t), 0 = constant / 1 = function of t}` |
| `F` | nonlinear × 3 cell | `{stamp, @(vH,vL) I, [H L]}` |
| `dFdx` | nonlinear × 3 cell | `{stamp·stampᵀ, @(vH,vL) dI/dv, [H L]}` |
| `dGxdp` | p × 2 cell | `{stamp, [H L]}`: derivative of G·x with respect to each parameter |
| `dCxdp` | p × 2 cell | same, for C·x. Zero rows where a parameter isn't in that matrix |
| `lnth` | 1 × 2 | `[n, p]` |
| `path` | scalar | 0 = no C or NL, 1 = NL only, 2 = C only, 3 = both |
| `x0` | n × 1 | Starting state from `IC` values; zeros by default |
| `names` | 1 × n cell | Row labels for x: `v(n1)`, `v(n2)`, …, `i(V1)`, `i(L1)` |
| `nodes` | cell | Node names in numbering order |
| `params` | cell | Designators of the sensitivity parameters, in order |

x is ordered as node voltages, then voltage-source currents, then inductor
currents. In every `[H L]` pair, 0 means ground, and H is never 0 (Lasha's
`assemble` needs that), so `build_mna` puts the non-ground node first.

`x0` isn't an input to `runSolver` yet; Lasha plans to add it.

## Not supported yet

Controlled sources, op-amps, mutual inductors, waveforms other than DC and
SIN, and sensitivity to source values or nonlinear-part parameters.
