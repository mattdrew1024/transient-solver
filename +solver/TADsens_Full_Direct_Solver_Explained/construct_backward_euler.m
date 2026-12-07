function step = construct_backward_euler(dae, xPrevious, xTrial, k, options)
% CONSTRUCT_BACKWARD_EULER  Section 3: Form the Backward Euler system.
%
% The circuit DAE from Section 1 is:
%   d/dt q(x,p,t) + f(x,p,t) + b(t) = 0
%
% Backward Euler at timestep k gives:
%   F = (q(xTrial,p,tNow) - q(xPrevious,p,tPrevious))/h ...
%       + f(xTrial,p,tNow) + b(tNow)
%
% The Jacobian used in the next section is:
%   J = Cx(xTrial,p,tNow)/h + G(xTrial,p,tNow)
%
% This function does NOT solve for xTrial. Section 4 will solve F=0.
%
% INPUTS:
%   dae       - Validated DAE structure from Section 1
%   xPrevious - State at the previous timestep (n x 1)
%   xTrial    - Candidate state at the current timestep (n x 1)
%   k         - Current timestep number (1 through dae.N)
%   options   - Optional Jacobian numerical verification settings
%
% OUTPUT:
%   step      - Structure containing residual F, Jacobian J, and times

    % STEP 1: Check the inputs and read optional settings.
    if nargin < 4
        error('Provide dae, xPrevious, xTrial, and timestep number k.');
    end
    if nargin < 5
        options = struct();
    end

    assert(isstruct(dae) && isscalar(dae), 'dae must be a scalar structure.');
    assert(isstruct(options) && isscalar(options), 'options must be a scalar structure.');

    required = {'n','np','p','h','N','t0','q','f','b','Cx','G'};
    for i = 1:numel(required)
        assert(isfield(dae,required{i}), 'Missing dae field: %s',required{i});
    end

    n = dae.n;
    p = dae.p(:);
    h = dae.h;

    validateattributes(n,{'numeric'},{'scalar','integer','positive','finite'});
    validateattributes(h,{'numeric'},{'scalar','real','positive','finite'});
    validateattributes(k,{'numeric'},{'scalar','integer','finite','>=',1,'<=',dae.N});
    assert(numel(p)==dae.np && all(isfinite(p)) && isreal(p), ...
        'Parameter vector does not match dae.np.');

    xPrevious = checkArray(xPrevious,[n,1],'xPrevious');
    xTrial = checkArray(xTrial,[n,1],'xTrial');

    checkJacobian = getSetting(options,'checkJacobian',false);
    differenceStep = getSetting(options,'differenceStep',1e-6);
    jacobianTolerance = getSetting(options,'jacobianTolerance',2e-4);
    assert(islogical(checkJacobian) && isscalar(checkJacobian), ...
        'checkJacobian must be true or false.');
    validateattributes(differenceStep,{'numeric'}, ...
        {'scalar','real','positive','finite'});
    validateattributes(jacobianTolerance,{'numeric'}, ...
        {'scalar','real','positive','finite'});

    % STEP 2: Determine the previous and current simulation times.
    tPrevious = dae.t0 + (k-1)*h;
    tNow = dae.t0 + k*h;

    % STEP 3: Evaluate the charge/storage terms at both timesteps.
    qPrevious = checkArray(dae.q(xPrevious,p,tPrevious),[n,1],'qPrevious');
    qNow = checkArray(dae.q(xTrial,p,tNow),[n,1],'qNow');

    % STEP 4: Evaluate the algebraic and source terms at the new time.
    fNow = checkArray(dae.f(xTrial,p,tNow),[n,1],'fNow');
    bNow = checkArray(dae.b(tNow),[n,1],'bNow');

    % STEP 5: Construct the Backward Euler residual F(xTrial).
    chargeDerivative = (qNow-qPrevious)/h;
    F = chargeDerivative+fNow+bNow;
    F = checkArray(F,[n,1],'Backward Euler residual');

    % STEP 6: Construct the Jacobian J = dF/dxTrial.
    CxNow = checkArray(dae.Cx(xTrial,p,tNow),[n,n],'CxNow');
    GNow = checkArray(dae.G(xTrial,p,tNow),[n,n],'GNow');
    J = CxNow/h+GNow;
    J = checkArray(J,[n,n],'Backward Euler Jacobian');

    % STEP 7: Optionally check J against numerical differentiation of F.
    jacobianError = NaN;
    if checkJacobian
        numericalJ = zeros(n,n);
        for j = 1:n
            delta = differenceStep*max(abs(xTrial(j)),1e-8);
            xPlus = xTrial;
            xMinus = xTrial;
            xPlus(j) = xPlus(j)+delta;
            xMinus(j) = xMinus(j)-delta;

            qPlus = checkArray(dae.q(xPlus,p,tNow),[n,1],'qPlus');
            qMinus = checkArray(dae.q(xMinus,p,tNow),[n,1],'qMinus');
            fPlus = checkArray(dae.f(xPlus,p,tNow),[n,1],'fPlus');
            fMinus = checkArray(dae.f(xMinus,p,tNow),[n,1],'fMinus');

            FPlus = (qPlus-qPrevious)/h+fPlus+bNow;
            FMinus = (qMinus-qPrevious)/h+fMinus+bNow;
            numericalJ(:,j) = (FPlus-FMinus)/(2*delta);
        end
        jacobianError = norm(J-numericalJ,'fro') / ...
            max([1,norm(J,'fro'),norm(numericalJ,'fro')]);
        assert(jacobianError <= jacobianTolerance, ...
            'Backward Euler Jacobian check failed: %.3e exceeds %.3e.', ...
            jacobianError,jacobianTolerance);
    end

    % STEP 8: Return the mathematical data to the Section 4 solver.
    step.F = F;
    step.J = J;
    step.qPrevious = qPrevious;
    step.qNow = qNow;
    step.fNow = fNow;
    step.bNow = bNow;
    step.chargeDerivative = chargeDerivative;
    step.xPrevious = xPrevious;
    step.xTrial = xTrial;
    step.tPrevious = tPrevious;
    step.tNow = tNow;
    step.k = k;
    step.jacobianError = jacobianError;
end

% HELPER 1: Read a user setting or return its default value.
function value = getSetting(options,name,defaultValue)
    if isfield(options,name)
        value = options.(name);
    else
        value = defaultValue;
    end
end

% HELPER 2: Validate the size and numerical values of a vector/matrix.
function value = checkArray(value,dimensions,name)
    assert(isnumeric(value) && isreal(value) && ...
        isequal(size(value),dimensions) && all(isfinite(value(:))), ...
        '%s must be a finite real numeric array with size %s.', ...
        name,mat2str(dimensions));
    value = double(value);
end
