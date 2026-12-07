function result = run_tadsens_direct(model, options)
% RUN_TADSENS_DIRECT  SECTION 9: Run the full Sections 1-8 workflow.
%
% PURPOSE:
%   This is the main entry point for a user of the direct-sensitivity
%   MATLAB solver. It coordinates the existing individual functions.
%   It does not stamp the circuit or hardcode a particular topology.
%
% INPUTS:
%   model   - Circuit model in the Section 1 input format.
%   options - Optional nested settings:
%             options.section1, options.section2,
%             options.nominal, options.sensitivity.
%
% OUTPUT:
%   result.t        time vector, 1 x (N+1).
%   result.X        nominal circuit states, n x (N+1).
%   result.M        sensitivity history, n x np x (N+1).
%   result.xFinal   nominal state at final time.
%   result.Mfinal   sensitivity matrix at final time.
%   result.nominal, result.sensitivity, result.initial, result.dae
%                   detailed intermediate outputs for debugging.
%
% WORKFLOW:
%   Section 1 -> Section 2 -> Sections 3-4 (nominal solve) ->
%   Sections 5-8 (sensitivity solve) -> final result structure.
%   Section 3 is called internally by the Section 4 nominal solver.

    % STEP 1: Validate top-level options and set per-section defaults.
if nargin<2, options=struct(); end
assert(isstruct(options) && isscalar(options),'options must be a scalar struct.');
section1=getoption(options,'section1',struct());
section2=getoption(options,'section2',struct('initialMode','fixed'));
nominalOptions=getoption(options,'nominal',struct());
sensitivityOptions=getoption(options,'sensitivity',struct());
    % STEP 2: Section 1 standardizes and validates the stamped model.
dae=construct_dae(model,section1);
    % STEP 3: Section 2 validates the starting state and sensitivity.
initial=validate_initial_conditions(dae,section2);
    % STEP 4: Sections 3-4 solve the nominal DAE with Backward Euler.
nominal=solve_nominal_transient(dae,initial,nominalOptions);
    % STEP 5: Sections 5-8 construct and solve Equation (6).
sensitivity=solve_sensitivity_transient(dae,initial,nominal,sensitivityOptions);
    % STEP 6: Package the results and intermediate diagnostic data.
result.t=nominal.t;
result.X=nominal.X;
result.M=sensitivity.M;
result.xFinal=nominal.xFinal;
result.Mfinal=sensitivity.Mfinal;
result.nominal=nominal;
result.sensitivity=sensitivity;
result.initial=initial;
result.dae=dae;
end
% HELPER FUNCTION: Read a nested option or use its default value.
function value=getoption(options,key,defaultValue)
if isfield(options,key), value=options.(key); else, value=defaultValue; end
end
