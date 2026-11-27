# Transient solver

MATLAB transient circuit solver with sensitivity analysis (DoE capstone).

## Run it

Open `transient-solver.prj` in MATLAB R2026b, then:

```matlab
main                            % Circuit Inspector + Run panel
main('tests/test_linear_RC.csv') % solve a circuit CSV and plot it
main('test')                    % run every saved test (do this before a pull request)
main(..., 'h', 1e-5, 'time', 5e-3)   % time step and end time in s (default: automatic)
```

**In the GUI:**
1. Select a Simscape model and click **Inspect**.
2. Optionally edit Sensitivity, IC, Expression or Derivative on the Netlist tab.
3. Click **Run circuit** in the Run panel.

The results appear as plots, and as the variable `results` in the workspace.

## How it fits together

```
main ──> CircuitInspectorApp (gui/)        pick and inspect a .slx model
     └─> runCircuit (pipeline/)            circuit table -> results; never opens a window
           ├─ build_mna (stamping/)        circuit table -> mna struct      [integration]
           └─ solveCircuit (pipeline/)     mna -> t, x, M (calls runSolver) [math]
     └─> showResults (pipeline/)           labelled plots and a printed summary
```

| Folder | What's in it |
| --- | --- |
| `gui/` | Circuit Inspector app; writes the circuit CSV (see `gui/README.md`) |
| `stamping/` | `build_mna` and the CSV format spec (`stamping/README.md`) |
| `pipeline/` | `runCircuit`, `solveCircuit`, `showResults` |
| `+solver/` | the math team's solvers |
| `tests/` | `runAllTests`, saved test circuits (`tests/circuits/`) and baselines (`tests/golden_reference/`) |

## Tests

`main('test')` runs three suites:

1. **Stamping vs Lasha:** `build_mna` against the four circuits in `testRun.mlx`.
2. **Known circuits:** ten textbook circuits with hand-worked answers (`tests/circuits/known/README.md`).
3. **Baselines:** every CSV under `tests/` is re-solved and compared with its saved answer. Any change shows up as CHANGED.

If a change is meant to alter an answer, update the baselines in their own pull request with `main('test', 'UpdateBaselines', true)`, and say why.
