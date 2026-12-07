function jac = evaluate_sensitivity_jacobians(dae, x, t)
% EVALUATE_SENSITIVITY_JACOBIANS  SECTION 5: Evaluate the four Jacobians.
%
% PURPOSE:
%   Evaluate the stamped state and parameter derivatives at a known
%   nominal state x and time t. This function does NOT create stamps,
%   calculate numerical derivatives, or solve a circuit equation.
%
% INPUTS:
%   dae - Validated model returned by construct_dae (Section 1).
%   x   - Nominal state vector at this time, size n x 1.
%   t   - Time at which the derivatives are evaluated.
%
% OUTPUT:
%   jac.Cx = dq/dx, size n x n (storage/state Jacobian).
%   jac.G  = df/dx, size n x n (algebraic/state Jacobian).
%   jac.Sq = dq/dp, size n x np (storage/parameter Jacobian).
%   jac.Sf = df/dp, size n x np (algebraic/parameter Jacobian).
%   jac.t  = evaluation time.
%
% WHY WE NEED IT:
%   TADsens Equation (6) uses all four Jacobians. They must be
%   evaluated at the solved nominal trajectory, not at an arbitrary
%   initial guess. Section 6 calls this function at each time point.

    % STEP 1: Confirm that the nominal state has n finite entries.
assert(isnumeric(x) && isequal(size(x),[dae.n,1]) && all(isfinite(x(:))), ...
    'Invalid nominal state size or values.');
    % STEP 2: Use the parameter vector associated with this DAE.
p=dae.p;
    % STEP 3: Evaluate the stamped derivatives and validate their sizes.
    % State derivatives are n-by-n; parameter derivatives are n-by-np.
jac.Cx=checked(dae.Cx(x,p,t),dae.n,dae.n,'Cx');
jac.G=checked(dae.G(x,p,t),dae.n,dae.n,'G');
jac.Sq=checked(dae.Sq(x,p,t),dae.n,dae.np,'Sq');
jac.Sf=checked(dae.Sf(x,p,t),dae.n,dae.np,'Sf');
    % STEP 4: Record when these Jacobians were evaluated.
jac.t=t;
end
% HELPER FUNCTION: Reject malformed or nonfinite derivative matrices.
function A=checked(A,n,m,name)
assert(isnumeric(A) && isreal(A) && isequal(size(A),[n,m]) && ...
    all(isfinite(nonzeros(A))), '%s has invalid size or values.',name);
end
