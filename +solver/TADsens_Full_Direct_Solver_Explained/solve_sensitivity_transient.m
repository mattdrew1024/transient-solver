function result = solve_sensitivity_transient(dae, initial, nominal, options)
% SOLVE_SENSITIVITY_TRANSIENT  SECTION 8: Solve M at every timestep.
%
% PURPOSE:
%   Starting from the initial sensitivity matrix M0, repeatedly
%   construct the Backward Euler sensitivity equation and solve it.
%   The matrix solve handles ALL parameters as multiple right-hand
%   sides, so there is no separate solver for each parameter.
%
% INPUTS:
%   dae     - Section 1 validated model and simulation settings.
%   initial - Section 2 output containing initial.M0.
%   nominal - Section 4 solved nominal state trajectory.
%   options - Optional settings; options.linearOptions are passed to
%             the robust linear solver from Section 4.
%
% OUTPUT:
%   result.M(:,:,k)       sensitivity matrix at time column k.
%   result.Mfinal         sensitivity matrix at final time.
%   result.backwardError  normalized sensitivity equation residual.
%   result.poorConditioning  per-step conditioning warning flag.
%   result.sensitivityDAE  coefficients assembled by Section 6.
%
% IMPORTANT:
%   The input nominal trajectory must already be solved. This function
%   computes direct sensitivities, not the paper's adjoint algorithm.

    % STEP 1: Read optional solver settings and validate inputs.
if nargin<4, options=struct(); end
assert(isstruct(options) && isscalar(options),'options must be a struct.');
assert(isfield(initial,'M0') && isequal(size(initial.M0),[dae.n,dae.np]), ...
    'Section 2 must provide initial.M0.');
if isfield(options,'linearOptions'), linearOptions=options.linearOptions;
else, linearOptions=struct(); end
assert(isstruct(linearOptions) && isscalar(linearOptions), ...
    'linearOptions must be a scalar structure.');
    % STEP 2: Evaluate Section 5 Jacobians along the nominal trajectory.
    % Section 6 stores them for use by Backward Euler.
sens=construct_sensitivity_dae(dae,nominal);
    % STEP 3: Allocate the n-by-np-by-(N+1) sensitivity history.
    % The first time slice is the validated initial sensitivity M0.
M=zeros(dae.n,dae.np,dae.N+1);
M(:,:,1)=initial.M0;
backwardError=zeros(1,dae.N);
poorConditioning=false(1,dae.N);
    % STEP 4: Advance through time, solving A*M_k = B at each interval.
for k=1:dae.N
    % Section 7 constructs A and B from the discrete sensitivity DAE.
    step=construct_sensitivity_backward_euler(sens,M(:,:,k),k,dae.h);
    % Reuse the robust Section 4 linear solver for multiple RHS columns.
    try
        [Mk,info]=solve_linear_robust(step.A,step.B,linearOptions);
    catch ME
        error('Section 8 sensitivity solve failed at step %d (t=%.9g): %s', ...
            k,step.t,ME.message);
    end
    M(:,:,k+1)=Mk;
    % Check the resulting matrix equation using a normalized residual.
    denom=norm(step.A,'fro')*norm(Mk,'fro')+norm(step.B,'fro');
    backwardError(k)=norm(step.A*Mk-step.B,'fro')/max(denom,realmin);
    poorConditioning(k)=info.poorConditioning;
end
    % STEP 5: Return the full history, final matrix, and diagnostics.
result.t=sens.t;
result.M=M;
result.Mfinal=M(:,:,end);
result.sensitivityDAE=sens;
result.backwardError=backwardError;
result.poorConditioning=poorConditioning;
result.converged=true;
end
