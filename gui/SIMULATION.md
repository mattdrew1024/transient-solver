# Simulation backend interface

What the GUI expects from the solver, so the Math and Integration teams can see where the GUI depends on them. The GUI does not contain solver math.

## Call chain

```
Netlist tab (13-column circuit CSV, text cells)
  -> simulationActions   controls, status, display
  -> solveCircuit        checks inputs, picks the path, checks the results
  -> solverBackend       solver.build_mna(T)  ->  runSolver(...)
  -> plotSimulation      draws the result
```

`solverBackend.m` is the only file that names `solver.build_mna` or `runSolver`. If either signature changes, change that file only.

## What the backend must provide

| Item | Expected | Status today |
|---|---|---|
| `solver.build_mna(T)` | function of one input (a table in the circuit CSV format). Returns a struct with `C, dCxdp, G, dGxdp, F, dFdx, B, lnth, x0, names, params` | on `origin/Integration` only; `main` has a placeholder script, which the GUI detects and reports |
| `runSolver(C,dCxdp,G,dGxdp,F,dFdx,B,lnth,h,time,path)` | 11 inputs; returns `[xNomPlot, MPlot, x, M, t]` | in `+solver/solver_LashaVersion` (must be on the path) |
| `lnth` | `[nx np]`: unknowns and sensitivity parameters | |
| `names` | `nx` names, `v(node)` for volts and `i(part)` for amps | |
| `params` | `np` designators (parts with `Sensitivity = 1`) | |

## Supported and unsupported

- Supported: path 0 (resistive) and path 2 (storage). Parts R, C, L, V, I.
- Not supported: `NL` parts, so paths 1 and 3. The GUI refuses them with a message; it never fakes a result.
- `Sensitivity = 1` is accepted on R, C and L only. The parameters are `p = 1/R`, `p = C`, `p = 1/L`.

## Things the GUI works around, and says so

| Solver behaviour | GUI response |
|---|---|
| `time/h` must be exactly an integer in floating point | the step and stop time are nudged by a few ulps for the call; a note gives requested and actual values at full precision. Only roundoff-sized discrepancies are accepted. The result still reports what the user typed. |
| `runSolver` opens figures | they are hidden and closed |
| last column is never filled in paths 2 and 3 | that column is dropped; the actual last time is disclosed. Dynamic plots are marked partial and sensitivities unverified. |
| `runSolver` ignores `x0` | a note is shown if the table has nonzero initial conditions |
| all-zero source gives all-zero unknowns, and the plot call fails | the run is refused with a message |

Exports include a companion `.notes.txt` with requested settings, actual last time and backend warnings. No missing sample is reconstructed.

## Open questions for the solver teams (not decided by the GUI)

- Is `dx/dp` verified for circuits with C or L? The code marks it unfinished.
- Will `runSolver` get an option to skip plotting, and honour `x0`?
- When will `build_mna` reach `main`, and will it support `NL`?

## Mock backend

`tests/runSimulationLogicTests.m` builds a fake backend and passes it to `solveCircuit` as an argument. It is flagged `isMock`, any plot made from it is titled "MOCK DATA (test only)", and the app never uses it. Passing those tests says nothing about the solver's numbers.

## Test categories

- A: rules that need no backend (column names, step and stop checks, sensitivity flags, refused circuits).
- B: GUI logic against the mock (dimension checks, failures, labels, repeated runs, plotting).
- C: the real backend. Each test reports SKIP, not PASS, when the backend is not available.
