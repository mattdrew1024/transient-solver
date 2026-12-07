function sens = construct_sensitivity_dae(dae, nominal)
% CONSTRUCT_SENSITIVITY_DAE  SECTION 6: Build Equation (6) data.
%
% PURPOSE:
%   Evaluate and store the four Jacobians along the COMPLETE nominal
%   trajectory previously computed by Section 4.
%
% MATHEMATICAL EQUATION:
%   d/dt[ Cx(t)*M(t) + Sq(t) ] + G(t)*M(t) + Sf(t) = 0
%   M(t) = dx(t)/dp, with n rows and np parameter columns.
%
% INPUTS:
%   dae     - Validated DAE from Section 1.
%   nominal - Section 4 result with X(:,k) and t(k).
%
% OUTPUT:
%   sens.Cx{k}, sens.G{k}, sens.Sq{k}, sens.Sf{k} for each time k.
%   sens.t, sens.n, sens.np describe the time grid and dimensions.
%
% IMPORTANT:
%   This function prepares the sensitivity DAE but does not discretize
%   or solve it. Those tasks belong to Sections 7 and 8.

    % STEP 1: Validate the nominal state history supplied by Section 4.
assert(isstruct(nominal) && isfield(nominal,'X') && ...
    isequal(size(nominal.X),[dae.n,dae.N+1]),'Invalid nominal trajectory.');
assert(isfield(nominal,'t') && numel(nominal.t)==dae.N+1, ...
    'Nominal time vector has wrong length.');
    % STEP 2: Allocate storage for the four Jacobians at each time.
    % Cell arrays allow dense or sparse matrices to be stored unchanged.
sens.t=nominal.t;
sens.Cx=cell(1,dae.N+1);
sens.G=cell(1,dae.N+1);
sens.Sq=cell(1,dae.N+1);
sens.Sf=cell(1,dae.N+1);
    % STEP 3: Evaluate the Jacobians at every SOLVED nominal state.
for k=1:dae.N+1
    j=evaluate_sensitivity_jacobians(dae,nominal.X(:,k),nominal.t(k));
    sens.Cx{k}=j.Cx; sens.G{k}=j.G;
    sens.Sq{k}=j.Sq; sens.Sf{k}=j.Sf;
end
    % STEP 4: Save dimensions needed by the Backward Euler builder.
sens.n=dae.n; sens.np=dae.np;
end
