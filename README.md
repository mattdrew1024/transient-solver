# Transient solver

MATLAB transient circuit solver with sensitivity analysis (DoE capstone).

## Run it

Open `transient-solver.prj` in MATLAB R2026b, then:

```matlab
main                            % Circuit Inspector + Run panel
main('tests/circuits/known/04_rc_charging.csv')  % solve a circuit CSV and plot it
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
     └─> runCircuit (pipeline/)            circuit table -> results
           ├─ solver.build_mna (+solver/)  circuit table -> model           [integration]
           └─ run_tadsens_direct (Evan's)  model -> t, x, M = dx/dp         [math]
     └─> showResults (pipeline/)           labelled plots and a printed summary
```

The solver works on `d/dt q(x,p) + f(x,p) + b(t) = 0`, the form used in the TADsens paper. Each sensitivity is with respect to the part's own value: `p = R`, `C` or `L`.

| Folder | What's in it |
| --- | --- |
| `gui/` | Circuit Inspector app; writes the circuit CSV and has the Simulate tab (see `gui/README.md`) |
| `pipeline/` | `runCircuit`, `readCircuitTable`, `showResults` |
| `+solver/` | `build_mna` and the solver, in `TADsens_Full_Direct_Solver_Explained/` |
| `tests/` | `runAllTests`, saved test circuits (`tests/circuits/`) and baselines (`tests/golden_reference/`) |

## Tests

`main('test')` runs four suites:

1. **Stamping:** `solver.build_mna` against four circuits stamped by hand.
2. **Known circuits:** ten textbook circuits with hand-worked answers (`tests/circuits/known/README.md`).
3. **GUI logic:** input checks, labels and plots of the Simulate tab.
4. **Baselines:** every CSV under `tests/` is re-solved and compared with its saved answer. Any change shows up as CHANGED.

If a change is meant to alter an answer, update the baselines in their own pull request with `main('test', 'UpdateBaselines', true)`, and say why.
