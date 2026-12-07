function step = construct_sensitivity_backward_euler(sens, Mprevious, k, h)
% CONSTRUCT_SENSITIVITY_BACKWARD_EULER  SECTION 7: Discretize Eq. (6).
%
% PURPOSE:
%   Turn the continuous sensitivity DAE into one linear matrix equation
%   for the NEXT sensitivity matrix M_k using Backward Euler.
%
% CONTINUOUS EQUATION:
%   d/dt(Cx*M + Sq) + G*M + Sf = 0
%
% BACKWARD EULER EQUATION:
%   A*M_k = B
%   A = Cx_k/h + G_k
%   B = (Cx_(k-1)*M_(k-1) + Sq_(k-1) - Sq_k)/h - Sf_k
%
% INPUTS:
%   sens      - Section 6 Jacobians at all time points.
%   Mprevious - Previously computed sensitivity, size n x np.
%   k         - Interval index, 1 through number of intervals.
%   h         - Positive timestep.
%
% OUTPUT:
%   step.A, step.B, step.k, step.t. Section 8 solves A*M_k = B.
%
% INDEX NOTE:
%   MATLAB column 1 represents t0. Interval k goes from time column
%   k to column k+1, so current Jacobians use cell index k+1.

    % STEP 1: Validate the interval number, Mprevious, and timestep.
assert(isscalar(k) && k==floor(k) && k>=1 && k<numel(sens.t), ...
    'Invalid sensitivity timestep index.');
assert(isnumeric(Mprevious) && isequal(size(Mprevious),[sens.n,sens.np]) && ...
    all(isfinite(Mprevious(:))), 'Invalid previous sensitivity matrix.');
assert(isscalar(h) && isfinite(h) && h>0,'Invalid timestep.');
    % STEP 2: Read Jacobians at the previous and current time points.
Cprevious=sens.Cx{k}; Ccurrent=sens.Cx{k+1};
Sqprevious=sens.Sq{k}; Sqcurrent=sens.Sq{k+1};
Gcurrent=sens.G{k+1}; Sfcurrent=sens.Sf{k+1};
    % STEP 3: Form the coefficient matrix for the new sensitivity M_k.
step.A=Ccurrent/h+Gcurrent;
    % STEP 4: Form the right-hand side using previous M and both Sq values.
step.B=(Cprevious*Mprevious+Sqprevious-Sqcurrent)/h-Sfcurrent;
    % STEP 5: Attach interval/time information for diagnostics.
step.k=k; step.t=sens.t(k+1);
end
