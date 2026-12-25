function initial = validate_initial_conditions(dae, options)
% VALIDATE_INITIAL_CONDITIONS  Section 2 of the TADsens math solver.
%
% Verify x(t0) and M(t0) = dx(t0,p)/dp before Backward Euler.
% This function does NOT stamp circuits or integrate in time.
%
% Required Section 1 data: dae.x0, dae.M0, dae.p, dae.t0,
% dae.q, dae.f, dae.b, dae.Cx, dae.n, dae.np.
%
% IMPORTANT: Choose how the initial sensitivity is justified:
%   options.initialMode = 'fixed'    : x0 is independent of p; M0 must be zero.
%   options.initialMode = 'function' : supply options.initialStateFunction(p)
%                                      and verify M0 = d(x0)/dp.
%   options.initialMode = 'supplied' : M0 supplied independently; check
%                                      algebraic tangent consistency only.
%
% For 'function', you may supply options.initialSensitivityFunction(p)
% to obtain an analytical derivative, or use central differences.
%
% The algebraic checks below are local, index-1 consistency checks.
% They do not establish existence of a smooth solution for every DAE.

    % STEP 1: Read inputs and validation settings.
    if nargin < 1
        error('Pass the validated dae structure from construct_dae.');
    end
    if nargin < 2
        options = struct();
    end
    assert(isstruct(dae) && isscalar(dae), 'dae must be a scalar structure.');
    assert(isstruct(options) && isscalar(options), 'options must be a scalar structure.');

    required = {'n','np','p','x0','M0','t0','q','f','b','Cx'};
    for k = 1:numel(required)
        assert(isfield(dae,required{k}), 'Missing dae field: %s', required{k});
    end

    tolerance = setting(options,'consistencyTolerance',1e-8);
    derivativeTolerance = setting(options,'sensitivityTolerance',2e-4);
    relativeStep = setting(options,'differenceStep',1e-6);
    timeStep = setting(options,'timeDifferenceStep',1e-6);
    mode = setting(options,'initialMode','');

    validateattributes(tolerance,{'numeric'},{'scalar','real','finite','positive'});
    validateattributes(derivativeTolerance,{'numeric'},{'scalar','real','finite','positive'});
    validateattributes(relativeStep,{'numeric'},{'scalar','real','finite','positive'});
    validateattributes(timeStep,{'numeric'},{'scalar','real','finite','positive'});
    assert(ischar(mode) || (isstring(mode) && isscalar(mode)), ...
        'initialMode must be fixed, function, or supplied.');
    mode = char(mode);
    assert(any(strcmp(mode,{'fixed','function','supplied'})), ...
        'Specify options.initialMode as fixed, function, or supplied.');

    % STEP 2: Read the initial state and sensitivity matrix.
    n = dae.n;
    np = dae.np;
    p = dae.p(:);
    t0 = dae.t0;
    x0 = checkArray(dae.x0,[n,1],'x0');
    M0 = checkArray(dae.M0,[n,np],'M0');

    % STEP 3: Check how M0 was determined.
    if strcmp(mode,'fixed')
        % A parameter-independent initial state has zero sensitivities.
        discrepancy = norm(M0,inf);
        assert(discrepancy <= derivativeTolerance, ...
            'Fixed initial state requires M0 = 0.');
        sensitivityCheck = 'verified: fixed initial state';

    elseif strcmp(mode,'function')
        assert(isfield(options,'initialStateFunction') && ...
            isa(options.initialStateFunction,'function_handle'), ...
            'Function mode requires options.initialStateFunction(p).');
        x0fun = options.initialStateFunction;
        x0expected = checkArray(x0fun(p),[n,1],'initialStateFunction(p)');
        stateError = norm(x0-x0expected,inf)/max(1,norm(x0expected,inf));
        assert(stateError <= tolerance, ...
            'Supplied x0 disagrees with initialStateFunction(p).');

        if isfield(options,'initialSensitivityFunction')
            derivativeFun = options.initialSensitivityFunction;
            assert(isa(derivativeFun,'function_handle'), ...
                'initialSensitivityFunction must be a function handle.');
            Mexpected = checkArray(derivativeFun(p),[n,np], ...
                'initialSensitivityFunction(p)');
        else
            % Central differences of the supplied initial-state map.
            Mexpected = zeros(n,np);
            for j = 1:np
                delta = relativeStep*max(abs(p(j)),1e-8);
                pPlus = p;
                pMinus = p;
                pPlus(j) = pPlus(j)+delta;
                pMinus(j) = pMinus(j)-delta;
                xPlus = checkArray(x0fun(pPlus),[n,1],'perturbed x0 (+)');
                xMinus = checkArray(x0fun(pMinus),[n,1],'perturbed x0 (-)');
                Mexpected(:,j) = (xPlus-xMinus)/(2*delta);
            end
        end
        difference = norm(M0-Mexpected,'fro');
        scale = max([norm(M0,'fro'),norm(Mexpected,'fro'),1e-12]);
        assert(difference/scale <= derivativeTolerance, ...
            'M0 disagrees with the derivative of the initial-state function.');
        sensitivityCheck = 'verified: parameter-dependent initial state';

    else
        % No initial-state map exists to independently verify M0.
        % The tangent check in Step 6 still detects many bad M0 values.
        sensitivityCheck = 'supplied M0: algebraic tangent check only';
    end

    % STEP 4: Evaluate the initial DAE and its explicit time derivative.
    Cx0 = checkArray(dae.Cx(x0,p,t0),[n,n],'Cx at t0');
    f0 = checkArray(dae.f(x0,p,t0),[n,1],'f at t0');
    b0 = checkArray(dae.b(t0),[n,1],'b at t0');

    if isfield(options,'qTimeDerivative')
        qtfun = options.qTimeDerivative;
        assert(isa(qtfun,'function_handle'), ...
            'qTimeDerivative must be a function handle.');
        qt0 = checkArray(qtfun(x0,p,t0),[n,1],'qTimeDerivative');
    else
        % Partial derivative dq/dt with x and p held constant.
        % q must be smooth and defined on both sides of t0.
        qPlus = checkArray(dae.q(x0,p,t0+timeStep),[n,1],'q(t0+dt)');
        qMinus = checkArray(dae.q(x0,p,t0-timeStep),[n,1],'q(t0-dt)');
        qt0 = (qPlus-qMinus)/(2*timeStep);
    end

    % STEP 5: Check that some initial xdot satisfies the nominal DAE.
    %     Cx0*xdot0 = -(qt0 + f0 + b0).
    rhs = -(qt0+f0+b0);
    xdot0 = pinv(full(Cx0))*rhs;
    residual = Cx0*xdot0-rhs;
    relativeResidual = norm(residual,inf)/max(1,norm(rhs,inf));
    assert(relativeResidual <= tolerance, ...
        'Initial state is inconsistent with the DAE (residual %.3e).', ...
        relativeResidual);

    % STEP 6: Check the sensitivity of the initial algebraic constraints.
    % Differentiate the initial DAE residual w.r.t. each parameter.
    % If Cx is singular, an initial Mdot must exist such that
    % Cx0*Mdot + derivative_of_residual = 0.
    % This checks the local tangent condition without assuming Mdot=0.
    tangentResidual = zeros(n,np);
    for j = 1:np
        delta = relativeStep*max(abs(p(j)),1e-8);
        pPlus = p;
        pMinus = p;
        pPlus(j) = pPlus(j)+delta;
        pMinus(j) = pMinus(j)-delta;

        xPlus = x0+M0(:,j)*delta;
        xMinus = x0-M0(:,j)*delta;

        plusResidual = initialResidual(dae,options,xPlus,pPlus,t0,xdot0,timeStep,n);
        minusResidual = initialResidual(dae,options,xMinus,pMinus,t0,xdot0,timeStep,n);
        derivative = (plusResidual-minusResidual)/(2*delta);

        candidateMdot = -pinv(full(Cx0))*derivative;
        tangentResidual(:,j) = Cx0*candidateMdot+derivative;
    end
    tangentError = norm(tangentResidual,'fro')/ ...
        max(1,norm([Cx0, f0, b0],'fro'));
    assert(tangentError <= tolerance, ...
        'Initial sensitivity violates an algebraic tangent constraint (%.3e).', ...
        tangentError);

    % STEP 7: Return initial data for the transient solver.
    initial.x0 = x0;
    initial.M0 = M0;
    initial.p = p;
    initial.t0 = t0;
    initial.Cx0 = Cx0;
    initial.qTimeDerivative0 = qt0;
    initial.xdot0Candidate = xdot0;
    initial.consistencyResidual = residual;
    initial.relativeResidual = relativeResidual;
    initial.tangentResidual = tangentResidual;
    initial.tangentError = tangentError;
    initial.M0Source = sensitivityCheck;

    fprintf('Section 2: initial state consistency passed. Residual = %.3e.\n', ...
        relativeResidual);
    fprintf('Section 2: initial sensitivity check passed (%s).\n', ...
        sensitivityCheck);
    fprintf('Section 2: algebraic tangent check passed. Residual = %.3e.\n', ...
        tangentError);
end

% HELPER 1: Read a setting, or use its default value.
function value = setting(options,name,defaultValue)
    if isfield(options,name)
        value = options.(name);
    else
        value = defaultValue;
    end
end

% HELPER 2: Check dimensions and numerical values.
function value = checkArray(value,dimensions,name)
    assert(isnumeric(value) && isreal(value) && ...
        isequal(size(value),dimensions) && all(isfinite(value(:))), ...
        '%s must be a finite real numeric array with size %s.', ...
        name,mat2str(dimensions));
    value = double(value);
end

% HELPER 3: Evaluate the nominal DAE residual at a trial point.
function r = initialResidual(dae,options,x,p,t,xdot,timeStep,n)
    Cx = checkArray(dae.Cx(x,p,t),[n,n],'perturbed Cx');
    f = checkArray(dae.f(x,p,t),[n,1],'perturbed f');
    b = checkArray(dae.b(t),[n,1],'perturbed b');
    if isfield(options,'qTimeDerivative')
        qt = checkArray(options.qTimeDerivative(x,p,t),[n,1], ...
            'perturbed qTimeDerivative');
    else
        qPlus = checkArray(dae.q(x,p,t+timeStep),[n,1],'perturbed q+');
        qMinus = checkArray(dae.q(x,p,t-timeStep),[n,1],'perturbed q-');
        qt = (qPlus-qMinus)/(2*timeStep);
    end
    r = Cx*xdot+qt+f+b;
end
