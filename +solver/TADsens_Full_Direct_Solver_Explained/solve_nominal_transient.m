function result = solve_nominal_transient(dae, initial, options)
% SOLVE_NOMINAL_TRANSIENT  Section 4: solve the nominal DAE at every time.
%
% Uses the Section 3 Backward Euler residual:
%   F_k(x) = (q(x,p,t_k)-q(xPrevious,p,t_{k-1}))/h + f(x,p,t_k)+b(t_k)
% and Jacobian:
%   J_k(x) = Cx(x,p,t_k)/h + G(x,p,t_k).
%
% The solver contains NO circuit-specific equations or stamping.
% Matrix mode (affine in x): one direct Newton/linear solve per step.
% Sparse stamped matrices are preserved through the linear solve.
% Function mode: damped Newton iterations, also handles linear functions.
%
% result.t                 time vector (1 x N+1)
% result.X                 nominal states (n x N+1)
% result.iterations        iterations per step (1 x N)
% result.residualNorm      final infinity norm per step (1 x N)
% result.converged         true if every step converged
%
% options.maxIterations    default 30
% options.absoluteTolerance default 1e-10
% options.relativeTolerance default 1e-9
% options.stepTolerance    default 1e-11
% options.minRcond         default 1e-14 (conditioning diagnostic)
% options.linearOptions    options passed to solve_linear_robust
% options.maxBacktracks    default 18
% options.verbose          default false
% options.checkJacobian    default false (Section 3 numerical check)

    % STEP 1: Validate model, initial conditions and solver settings.
    if nargin < 2
        error('Provide the Section 1 dae and Section 2 initial structures.');
    end
    if nargin < 3
        options = struct();
    end
    assert(isstruct(dae) && isscalar(dae), 'dae must be a scalar structure.');
    assert(isstruct(initial) && isscalar(initial), ...
        'initial must be a scalar structure.');
    assert(isstruct(options) && isscalar(options), ...
        'options must be a scalar structure.');

    required = {'n','N','h','t0','p','mode'};
    for i = 1:numel(required)
        assert(isfield(dae,required{i}), ...
            'Missing dae field: %s',required{i});
    end
    assert(isfield(initial,'x0'), 'Section 2 initial.x0 is missing.');
    assert(isnumeric(initial.x0) && isreal(initial.x0) && ...
        isequal(size(initial.x0),[dae.n,1]) && ...
        all(isfinite(initial.x0(:))), 'Invalid initial.x0.');
    assert(isfield(initial,'t0') && ...
        abs(initial.t0-dae.t0) <= 1e-12*max(1,abs(dae.t0)), ...
        'Initial time does not match the DAE.');
    if isfield(initial,'p')
        assert(isequal(initial.p(:),dae.p(:)), ...
            'Initial parameters do not match the DAE.');
    end

    maxIterations = setting(options,'maxIterations',30);
    absTol = setting(options,'absoluteTolerance',1e-10);
    relTol = setting(options,'relativeTolerance',1e-9);
    stepTol = setting(options,'stepTolerance',1e-11);
    minRcond = setting(options,'minRcond',1e-14);
    linearOptions = setting(options,'linearOptions',struct());
    assert(isstruct(linearOptions) && isscalar(linearOptions), ...
        'linearOptions must be a scalar structure.');
    if ~isfield(linearOptions,'minScaledRcond')
        linearOptions.minScaledRcond=minRcond;
    end
    maxBacktracks = setting(options,'maxBacktracks',18);
    verbose = setting(options,'verbose',false);
    checkJacobian = setting(options,'checkJacobian',false);

    validateattributes(maxIterations,{'numeric'}, ...
        {'scalar','integer','positive','finite'});
    validateattributes(maxBacktracks,{'numeric'}, ...
        {'scalar','integer','nonnegative','finite'});
    for value = [absTol,relTol,stepTol,minRcond]
        validateattributes(value,{'numeric'}, ...
            {'scalar','real','positive','finite'});
    end
    assert(islogical(verbose) && isscalar(verbose), ...
        'verbose must be true or false.');
    assert(islogical(checkJacobian) && isscalar(checkJacobian), ...
        'checkJacobian must be true or false.');
    assert(minRcond < 1, 'minRcond must be less than 1.');

    % STEP 2: Allocate storage for the complete nominal transient.
    N = dae.N;
    X = zeros(dae.n,N+1);
    X(:,1) = initial.x0;
    times = dae.t0+(0:N)*dae.h;
    iterations = zeros(1,N);
    residualNorm = zeros(1,N);
    stepOptions.checkJacobian = checkJacobian;

    % STEP 3: Advance through every timestep.
    for k = 1:N
        xPrevious = X(:,k);
        xTrial = xPrevious;  % initial guess: previous state
        first = construct_backward_euler( ...
            dae,xPrevious,xTrial,k,stepOptions);

        % Scale convergence threshold to the initial residual.
        % A floor of 1 avoids division by zero for zero-source circuits.
        residualScale = max(1,norm(first.F,inf));
        target = absTol + relTol*residualScale;
        current = first;
        % Always take at least one step: in a circuit with tiny currents the
        % previous state can already look converged and never move.
        converged = false;
        usedIterations = 0;

        % STEP 4: For matrix-mode circuits, the residual is affine in x.
        % One exact Newton step is enough (subject to roundoff).
        % Function mode may be nonlinear and uses repeated Newton steps.
        if strcmp(dae.mode,'matrices')
            allowedIterations = 1;
        else
            allowedIterations = maxIterations;
        end

        while ~converged && usedIterations < allowedIterations
            usedIterations = usedIterations + 1;

            % STEP 5: Use reusable robust linear solver (also for Eq. 6).
            % It scales sparse/dense matrices, solves with backslash,
            % verifies the original residual and reports conditioning.
            % Never invent a solution for a singular circuit.
            try
                [dx, linearInfo] = solve_linear_robust( ...
                    current.J, -current.F, linearOptions);
            catch ME
                error('Section 4: linear solve failed at step %d (t=%.9g): %s', ...
                    k,times(k+1),ME.message);
            end
            if linearInfo.poorConditioning
                warning('Section4:PoorConditioning', ...
                    'Step %d: scaled Jacobian is poorly conditioned (rcond estimate %.3e).', ...
                    k,linearInfo.scaledReciprocalCondition);
            end

            % STEP 6: Damped Newton line search for nonlinear circuits.
            % Accept a step that reduces residual, or is already within
            % the requested convergence tolerance.
            alpha = 1;
            accepted = false;
            for backtrack = 0:maxBacktracks
                candidateX = xTrial+alpha*dx;
                candidate = construct_backward_euler( ...
                    dae,xPrevious,candidateX,k,stepOptions);
                oldNorm = norm(current.F,inf);
                newNorm = norm(candidate.F,inf);
                if newNorm <= target || ...
                        newNorm < oldNorm*(1-1e-4*alpha)
                    accepted = true;
                    break;
                end
                alpha = alpha/2;
            end
            if ~accepted
                error(['Section 4: Newton line search failed at ', ...
                    'timestep %d (t=%.9g s). Residual=%.3e.'], ...
                    k,times(k+1),oldNorm);
            end

            xTrial = candidateX;
            current = candidate;
            converged = norm(current.F,inf) <= target;

            % A small update is not by itself sufficient: we must also
            % satisfy the residual tolerance.
            if ~converged && ...
                    norm(alpha*dx,inf) <= stepTol*(1+norm(xTrial,inf))
                error(['Section 4: Newton stagnated at timestep %d ', ...
                    '(t=%.9g s), residual=%.3e.'], ...
                    k,times(k+1),norm(current.F,inf));
            end
        end

        % STEP 7: Reject failed timesteps rather than returning bad data.
        if ~converged
            error(['Section 4: no convergence at timestep %d ', ...
                '(t=%.9g s) after %d iterations; residual=%.3e.'], ...
                k,times(k+1),usedIterations,norm(current.F,inf));
        end
        X(:,k+1) = xTrial;
        iterations(k) = usedIterations;
        residualNorm(k) = norm(current.F,inf);
        if verbose
            fprintf('Step %d/%d, t=%.6g s, Newton=%d, |F|inf=%.3e\n', ...
                k,N,times(k+1),usedIterations,residualNorm(k));
        end
    end

    % STEP 8: Return all nominal states for sensitivity calculations.
    result.t = times;
    result.X = X;
    result.iterations = iterations;
    result.residualNorm = residualNorm;
    result.converged = true;
    result.xFinal = X(:,end);
    result.maxResidual = max(residualNorm);
    result.options = options;
    fprintf('Section 4 solved: n=%d, steps=%d, max residual=%.3e.\n', ...
        dae.n,N,result.maxResidual);
end

function value = setting(options,name,defaultValue)
    if isfield(options,name)
        value = options.(name);
    else
        value = defaultValue;
    end
end
