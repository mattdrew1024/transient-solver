# Circuit Inspector (MATLAB R2026b)

Turns a Simscape circuit model into the single circuit CSV that the transient solver reads, and tells you whether the circuit is linear.

## Workflow

1. **Run CircuitInspectorApp.m**
2. **Select Model.** Pick your `.slx` file. The Diagram tab shows the preview Simulink saved in the file, along with its path and save date, so you can check it's the right model. Click "Open in Simulink" to open the model itself.
3. **Inspect.** The app reads the model without simulating or changing it. The bold result line says one of the following:
   - `LINEAR_CANDIDATE`: no nonlinear parts were found.
   - `NONLINEAR_COMPONENTS_PRESENT`: see the Components tab for which parts.
   - `UNKNOWN`: a block has no rule yet, or there's a feedback path the app can't analyze.
4. **Review the tabs.**
   - **Netlist:** the circuit CSV, one row per part. You can type into the Sensitivity, IC, Expression and Derivative columns.
   - **Warnings:** read these first. `ERROR` rows, such as a missing Solver Configuration, mean the model won't simulate.
   - **Components, Ports, Nets:** show how the CSV was derived. Use them to track down a wrong node.
5. **Export CSV.** Saves the Netlist tab, including your edits, as one file, for example `test_circuits/<model>.csv`.

If something fails, the Messages box and the Command Window show every file, function and line involved. The same report is saved to `tempdir/CircuitInspector_lastError.txt`.

## Simulate and Results tabs

After **Inspect**, the Simulate tab shows the solver path the circuit needs, the parts with `Sensitivity = 1` on the Netlist tab, and whether the solver backend is available.

1. Type a **time step** and a **stop time** in seconds. Stop time / time step must be a whole number.
2. Click **Run simulation**. It reads the Netlist tab as it is now (so Sensitivity edits count), runs it through `solveCircuit`, and switches to the Results tab. Run is disabled, with the reason shown, if the backend is not available.
3. On the Results tab pick `x(t)` or one `dx/dp` and the signals to plot. **Export plot** saves a PDF or PNG; **Export data (CSV)** saves the plotted rows with a time column.

Every run starts by clearing the old result, so a failed run never leaves a stale plot. Notes about anything the solver adjusted or ignored appear in the Messages box and in companion export notes. Dynamic plots are marked partial; dynamic sensitivities are unverified.

Limits: paths 0 and 2 only (no `NL` parts, because `build_mna` does not support them yet). At least one source must be nonzero. `runSolver` starts from zero, so IC values are ignored (a message says so). `dx/dp` for circuits with a capacitor or inductor is unverified. The backend needs `+solver/build_mna.m` from the Integration branch, which is not on `main` yet. Details: [SIMULATION.md](SIMULATION.md). Tests: `runSimulationLogicTests`.

## Circuit CSV

```
Designator,Type,NodePos,NodeNeg,Value,Waveform,Amplitude,Frequency,Phase,IC,Sensitivity,Expression,Derivative
```

How each column is filled from the model:

| Column | Filled from |
|---|---|
| Designator | R1, C1, L1, V1, I1, D1, ..., numbered in block order |
| Type | Resistor `R`, Capacitor `C`, Inductor `L`, voltage source `V`, current source `I`, and `NL` for nonlinear two-terminal parts (diode, thermal-port variants) |
| NodePos / NodeNeg | The block's `+` / `-` terminal. Every Electrical Reference is node `0`; other nodes are `n1`, `n2`, ... |
| Value | R, C, L or the source's DC level, converted to SI units (Ohm, F, H, V, A). Workspace variables are resolved. |
| Waveform, Amplitude, Frequency, Phase | `SIN` when the source's AC amplitude isn't 0, otherwise `DC`. Phase is in rad. |
| IC | The capacitor voltage or inductor current, only when its initial target is enabled in the block. Otherwise blank (= 0). |
| Sensitivity, Expression, Derivative | Not in the model; fill them in on the Netlist tab |

Notes:
- **Current sources:** Simscape Electrical's Current Source pushes current through the source from - to +. That matches the CSV rule (injected into NodePos), so NodePos is the block's `+`.
- **Current sensors:** each is exported as a 0 V source named `V<designator>`, which keeps the short circuit and gives the solver the sensor current.
- **Not exported:** voltage sensors, solver and ground blocks. Parts with more than two terminals, and signal-controlled parts, are also skipped, with a `NOT_IN_CSV` warning.
- **Export is blocked** if two parts share a designator or a terminal is unconnected (node `?`).
- **Not generated:** `IC` rows (starting node voltages) aren't generated. Add them to the CSV by hand if you need them.

## Command line and tests

```matlab
r = inspectCircuit('test_linear_RC.slx', 'test_circuits');   % writes test_circuits/test_linear_RC.csv
r.Netlist, r.Warnings
runInspectorSmokeTests                                        % builds demo circuits, prints PASS/FAIL
```

## Files

| File | Purpose |
|---|---|
| `gui/app_source/CircuitInspectorApp.m`, `.xml` | the app (layout and one-line callbacks) |
| `gui/circuitInspectorActions.m` | everything the buttons do |
| `gui/inspectCircuit.m` | reads the model: parts, wiring, linearity, circuit CSV rows |
| `gui/writeCircuitCsv.m` | checks and writes the circuit CSV |
| `gui/renderModelDiagram.m` | gets the stored model preview for the Diagram tab |
| `gui/simulationActions.m` | Simulate and Results tabs (controls, status, export) |
| `gui/solveCircuit.m`, `gui/suggestSolverPath.m` | input checks, solver path, result checks and labels |
| `gui/solverBackend.m` | the only file that calls `solver.build_mna` and `runSolver` |
| `gui/plotSimulation.m` | draws `x(t)` or `dx/dp` |
| `gui/formatErrorReport.m` | error report with file, function and line |
| `gui/buildInspectorDemo.m`, `tests/runInspectorSmokeTests.m` | demo models and tests |
| `gui/tests/runSimulationLogicTests.m` | tests: A (rules), B (mock backend), C (real backend, skipped if unavailable); MATLAB only, no Simulink |
| `gui/SIMULATION.md` | the backend interface the GUI expects |

## Transient Solver library and validation tests

From the repository root, run `addpath(fullfile(pwd,'gui','library'))` and
`sl_refresh_customizations`. The **Transient Solver** entry uses the standard
`slblocks.m` registration. Open `TransientSolverLib.slx` or
`TransientSolverRC.slx` directly from `gui/library` to inspect the diagrams.

In MATLAB R2026b with Simscape, add `gui/tests` to the MATLAB path and run
`runCircuitEligibilityTests()`. The runner copies the checked-in models to a
temporary directory. The broken-link library ships with
a disabled extension and is enabled only for the linked-library freshness test. Inspection, callback guards, and CSV tests run without
a numerical backend. To also run the positive numerical cases, pass the root
of a checkout with a callable `solver.build_mna(T)` and the 11-input
`runSolver` under `+solver/solver_LashaVersion`. For example, the functional
stamper and solver at Integration commit `38eed55` meet this contract.
