# Known test circuits

Ten textbook circuits, easiest first, in the one-CSV format that `build_mna` reads.
Each one has an answer you can work out by hand. That lets one test check both halves of the pipeline:

1. **Stamping:** `build_mna(csv)` must give exactly the matrices below. They were stamped by hand, the same way Lasha typed the Path 0–3 inputs in `testRun.mlx`.
2. **Solving:** `runSolver` must reproduce the known response x(t), and the known sensitivities dx/dp where there are any.

`main('test')` runs them together with every other saved test. To run only these, with the project open:

```matlab
results = test_known_circuits();      % all ten
results = test_known_circuits(4:7);   % only some
```

The hand-stamped matrices and known answers live in `tests/knownCircuits.m`. This file explains them.

## Conventions

- **Unknowns:** x = [node voltages n1, n2, …; voltage-source currents; inductor currents], in that order. Branch currents are numbered in the order their rows appear in the CSV.
- **Source current sign:** `i(V1)` is the current flowing *into* the source's + terminal from the circuit. A source delivering power therefore has a **negative** current: −2 mA means 2 mA flows out of the + terminal.
- **Sensitivity parameters:** for a resistor, the parameter is the conductance g = 1/R, as in Lasha's examples. For C and L it is the value itself.
- **Time scaling:** values are scaled so every time constant is 1 s (1 kΩ with 1 mF, 10 Ω with 10 H). The step sizes h = 1/64 and 1/256 are exact binary fractions, so `time/h` is always a whole number.
- **Accuracy:** backward Euler is first-order, so the transient checks allow an error of about 2× what h = 1/64 actually produces (about 0.3% of the signal). The DC checks (Paths 0 and 1) are exact, to Newton's tolerance.

| # | Circuit | Path | What it exercises |
| --- | --- | --- | --- |
| 01 | Voltage divider | 0 | R, V source, two sensitivities |
| 02 | Current divider | 0 | I source direction, a node with no source |
| 03 | Balanced Wheatstone bridge | 0 | 3 nodes, a resistor between two non-ground nodes |
| 04 | RC charging | 2 | C, dCxdp, transient sensitivities |
| 05 | RC discharge from an IC | 2 | IC column → x0, no sources at all |
| 06 | RL step | 2 | Inductor current unknown, −L in C, L sensitivity |
| 07 | Series RLC (underdamped) | 2 | L and C together, oscillation |
| 08 | Square-law device + load | 1 | Nonlinear F and dFdx between two nodes |
| 09 | Diode + resistor | 1 | Exponential nonlinearity, Newton from a cold start |
| 10 | RC charging clamped by a diode | 3 | C and a nonlinear part together |

---

## 01 Voltage divider (easy, Path 0)

```
 n1 ──R1 2k──┬── n2
 │           │
 V1 10V      R2 3k
 │           │
 0 ──────────┴── 0
```

```csv
V1,V,n1,0,10,DC,,,,,,,
R1,R,n1,n2,2000,,,,,,1,,
R2,R,n2,0,3000,,,,,,1,,
```

x = [v(n1); v(n2); i(V1)], with g1 = 1/2000 and g2 = 1/3000.

```
G = [  g1   -g1    1        B = { [0;0;1], 10, 0 }
      -g1  g1+g2   0
       1     0     0 ]      C = 0 (3×3)

dGxdp = { [1;-1;0], [1 2]      (R1, between n1 and n2)
          [0; 1;0], [2 0] }    (R2, n2 to ground)
dCxdp = two zero rows          lnth = [3 2], path = 0
```

**Known answer:**
- v(n2) = V·R2/(R1+R2) = **6 V**
- i(V1) = −10 V / 5 kΩ = **−2 mA**
- dv(n2)/dg1 = V·g2/(g1+g2)² and dv(n2)/dg2 = −V·g1/(g1+g2)²

## 02 Current divider (easy, Path 0)

```
      ┌───────┬──R2 2k── n2
  I1 ↑ 2mA    R1 1k      R3 2k
      0       0          0
```

```csv
I1,I,n1,0,0.002,DC,,,,,,,
R1,R,n1,0,1000,,,,,,1,,
R2,R,n1,n2,2000,,,,,,,,
R3,R,n2,0,2000,,,,,,,,
```

The I1 row is NodePos = n1, NodeNeg = 0, so the 2 mA is pushed **into** n1. x = [v(n1); v(n2)], with no branch currents.

```
G = [ g1+g2   -g2           B = { [1;0], 0.002, 0 }
       -g2   g2+g3 ]
dGxdp = { [1;0], [1 0] }     lnth = [2 1], path = 0
```

**Known answer:**
- R2 + R3 = 4 kΩ in parallel with R1 = 1 kΩ gives 800 Ω, so v(n1) = **1.6 V** and v(n2) = **0.8 V**.
- dv(n1)/dg1 = −I/(g1 + g23)², with g23 = 1/(R2+R3). dv(n2)/dg1 is half of that.

## 03 Balanced Wheatstone bridge (medium, Path 0)

```
        ┌──R1 1k── n2 ──R2 2k──┐
 n1 ────┤           │R5 500    ├── 0        V1 = 12 V from n1 to 0
        └──R3 2k── n3 ──R4 4k──┘
```

x = [v(n1); v(n2); v(n3); i(V1)].

```
G = [ g1+g3     -g1        -g3      1
       -g1   g1+g2+g5      -g5      0
       -g3      -g5     g3+g4+g5    0
        1        0          0       0 ]
B = { [0;0;0;1], 12, 0 }
dGxdp = { [1;-1;0;0], [1 2] }   (R1)      lnth = [4 1], path = 0
```

**Known answer:**
- R1/R2 = R3/R4, so the bridge is balanced: v(n2) = v(n3) = **8 V** and **no current flows through R5**.
- i(V1) = −(12/3k + 12/6k) = **−6 mA**.
- The R1 sensitivities came from symbolic nodal analysis (sympy): dv(n2)/dg1 = 17600/9, dv(n3)/dg1 = 12800/9, di(V1)/dg1 = −4/3.

## 04 RC charging (medium, Path 2)

```
 n1 ──R1 1k── n2
 V1 5V        C1 1mF        tau = R·C = 1 s
 0 ─────────── 0
```

```csv
V1,V,n1,0,5,DC,,,,,,,
R1,R,n1,n2,1000,,,,,,1,,
C1,C,n2,0,1e-3,,,,,,1,,
```

```
G = [  g  -g   1          C = [ 0  0  0
      -g   g   0                0  c  0
       1   0   0 ]              0  0  0 ]      g = c = 1e-3
B = { [0;0;1], 5, 0 }
dGxdp = { [1;-1;0],[1 2] ; zeros,[0 0] }       (R1, then C1)
dCxdp = { zeros,[0 0]    ; [0;1;0],[2 0] }     lnth = [3 2], path = 2
```

**Known answer:**
- v(n2) = 5(1 − e^−t) and i(V1) = −5 mA·e^−t.
- From v = 5(1 − e^(−gt/C)): dv/dg = 5000·t·e^−t and dv/dC = −5000·t·e^−t.

## 05 RC discharge from an initial charge (medium, Path 2, IC)

```csv
C1,C,n1,0,1e-3,,,,,5,,,
R1,R,n1,0,1000,,,,,,,,
```

- G = [1e-3] and C = [1e-3].
- B is empty: the circuit has no source.
- **x0 = [5]**, from the IC column.
- lnth = [1 0], path = 2.

**Known answer:** v(n1) = 5·e^−t.

runSolver has no x0 input yet, so the test only checks the stamping (including x0). It will solve this circuit automatically once runSolver takes x0 as a 12th input.

## 06 RL step (medium, Path 2, inductor)

```
 n1 ──R1 10Ω── n2
 V1 10V        L1 10H       tau = L/R = 1 s
```

x = [v(n1); v(n2); i(V1); i(L1)]. The inductor current is an extra unknown, and its row says v(n2) − L·di/dt = 0.

```
G = [  g  -g   1   0          C = zeros(4), C(4,4) = -10
      -g   g   0   1          B = { [0;0;1;0], 10, 0 }
       1   0   0   0
       0   1   0   0 ]   g = 0.1
dCxdp = { [0;0;0;-1], [4 0] }   (L1)     lnth = [4 1], path = 2
```

**Known answer:**
- i(L1) = 1 − e^−t
- v(n2) = L·di/dt = 10·e^−t
- di(L1)/dL = −0.1·t·e^−t

## 07 Series RLC, underdamped (hard, Path 2)

```
 n1 ──R1 0.5Ω── n2 ──L1 1H── n3
 V1 1V                        C1 1F
```

x = [v(n1); v(n2); v(n3); i(V1); i(L1)].
- ω0 = 1/√(LC) = 1 rad/s
- ζ = (R/2)·√(C/L) = 0.25
- ωd = √(1 − ζ²) ≈ 0.968 rad/s

```
G = [  2  -2   0   1   0          C(3,3) = 1   (C1)
      -2   2   0   0   1          C(5,5) = -1  (L1)
       0   0   0   0  -1          B = { e4, 1, 0 }
       1   0   0   0   0          lnth = [5 0], path = 2
       0   1  -1   0   0 ]
```

**Known answer:**
- v(C1) = 1 − e^(−ζt)·(cos ωd·t + (ζ/ωd)·sin ωd·t), which overshoots to **1.44 V**
- i(L1) = e^(−ζt)·sin(ωd·t)/ωd

Uses h = 1/256, because backward Euler damps oscillations artificially when the step is coarse.

## 08 Square-law device with a load (hard, Path 1)

```csv
V1,V,n1,0,10,DC,,,,,,,
NL1,NL,n1,n2,,,,,,,,1e-3*v.^2,2e-3*v
R1,R,n2,0,1000,,,,,,1,,
```

I = k·v² with k = 1e-3 A/V², like a MOSFET in saturation.

```
G = [0 0 1; 0 g 0; 1 0 0]                      B = { [0;0;1], 10, 0 }
F    = { [1;-1;0],            @(vH,vL) 1e-3*(vH-vL).^2, [1 2] }
dFdx = { [1 -1 0;-1 1 0;0 0 0], @(vH,vL) 2e-3*(vH-vL), [1 2] }
dGxdp = { [0;1;0], [2 0] }      lnth = [3 1], path = 1
```

**Known answer:**
- k(10 − v)² = v/1000 gives v² − 21v + 100 = 0, so v(n2) = (21 − √41)/2 = **7.298 V**.
- Implicit differentiation gives dv/dg = −v/(2k(V − v) + g).

## 09 Diode and resistor (hard, Path 1)

```csv
V1,V,n1,0,5,DC,,,,,,,
R1,R,n1,n2,1000,,,,,,1,,
D1,NL,n2,0,,,,,,,,1e-14*(exp(v/0.02585)-1),1e-14/0.02585*exp(v/0.02585)
```

```
G = [g -g 1; -g g 0; 1 0 0]
F    = { [0;1;0], @(vH,vL) Is*(exp((vH-vL)/Vt)-1), [2 0] }
dFdx = { e2*e2',  @(vH,vL) Is/Vt*exp((vH-vL)/Vt),  [2 0] }
```

**Known answer:**
- (5 − v)/R = Is·(e^(v/Vt) − 1) is solved with `fzero`, giving v(n2) ≈ **0.6925 V** and I ≈ **4.31 mA**.
- dv/dg = (V − v)/(g + I_D′(v)).

**This is the hardest test for Newton's method.** It starts from x = 0, where the diode is off. The first step therefore jumps the diode to nearly 5 V, where e^(5/0.026) is enormous. Plain Newton then walks back down by only about one Vt per iteration, which takes far more than 20 iterations.

SPICE solves this with *junction voltage limiting*: it caps how far a diode voltage may move in one Newton step. If this test fails with "Does not converge", that is the reason.

## 10 RC charging clamped by a diode (hardest, Path 3)

Circuit 04 with the circuit 09 diode across C1.

```
G = [g -g 1; -g g 0; 1 0 0]       C = [0 0 0; 0 1e-3 0; 0 0 0]
F, dFdx as in circuit 09          dGxdp = { [1;-1;0], [1 2] }
lnth = [3 1], path = 3
```

**Known answer:**
- **Early:** while the diode is still off (t ≤ 0.1 s), C1 charges like plain RC, 5(1 − e^−t).
- **Final:** it settles at the circuit 09 operating point, 0.6925 V, and dv/dg matches circuit 09.

The capacitor keeps the voltage from jumping, so each Newton solve starts close to its answer. That's why Path 3 can handle the diode even if Path 1 can't.
