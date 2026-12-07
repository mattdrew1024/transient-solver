function [x, info] = solve_linear_robust(A, b, options)
% SOLVE_LINEAR_ROBUST  Scaled sparse/dense linear solve for Sections 4 and 8.
% Solves A*x=b without changing the circuit equations.
% Handles multiple right-hand sides (e.g., the sensitivity matrix).
% Uses diagonal equilibration, MATLAB backslash (pivoted sparse/dense
% factorization), residual checking and iterative refinement.
% Does NOT use a pseudoinverse or silently regularize singular circuits.
%
% options.backwardTolerance   default 1e-10 (normwise backward error)
% options.maxRefinements      default 3
% options.minScaledRcond     default 1e-14 (diagnostic only)
% options.requireWellConditioned default false (reject if estimate low)
% options.useScaling         default true

    if nargin < 3, options=struct(); end
    assert(isstruct(options) && isscalar(options),'options must be a structure.');
    assert(isnumeric(A) && isreal(A) && ismatrix(A) && ...
        size(A,1)==size(A,2) && size(A,1)>0 && all(isfinite(nonzeros(A))), ...
        'A must be a finite real square matrix.');
    n=size(A,1);
    assert(isnumeric(b) && isreal(b) && size(b,1)==n && ...
        all(isfinite(b(:))), 'b must be finite and have n rows.');
    tol=option(options,'backwardTolerance',1e-10);
    maxRef=option(options,'maxRefinements',3);
    minCond=option(options,'minScaledRcond',1e-14);
    strict=option(options,'requireWellConditioned',false);
    scale=option(options,'useScaling',true);
    validateattributes(tol,{'numeric'},{'scalar','real','positive','finite'});
    validateattributes(maxRef,{'numeric'},{'scalar','integer','nonnegative','finite'});
    validateattributes(minCond,{'numeric'},{'scalar','real','positive','finite','<',1});
    assert(islogical(strict) && isscalar(strict),'requireWellConditioned must be logical.');
    assert(islogical(scale) && isscalar(scale),'useScaling must be logical.');

    % STEP 1: Identify structurally empty equations and unknowns.
    rowMax=full(max(abs(A),[],2));
    colMax=full(max(abs(A),[],1)).';
    if any(rowMax==0) || any(colMax==0)
        error('Robust solve: structurally singular matrix (zero row or column).');
    end

    % STEP 2: Equilibrate rows and columns with nonzero diagonal scalings.
    if scale
        rowScale=1./rowMax;
        Dr=spdiags(rowScale,0,n,n);
        Arow=Dr*A;
        colMaxScaled=full(max(abs(Arow),[],1)).';
        colScale=1./colMaxScaled;
        Dc=spdiags(colScale,0,n,n);
        As= Arow*Dc;
        bs=Dr*b;
    else
        rowScale=ones(n,1); colScale=ones(n,1);
        As=A; bs=b;
    end
    if any(~isfinite(nonzeros(As))) || any(~isfinite(bs(:)))
        error('Robust solve: scaling overflow; model requires rescaling.');
    end

    % STEP 3: Estimate conditioning on the SCALED system.
    % The estimate is diagnostic, not proof of exact singularity.
    try
        if issparse(As)
            condNumber=condest(As);
            reciprocalCondition=1/condNumber;
        else
            reciprocalCondition=rcond(As);
        end
    catch
        reciprocalCondition=NaN;
    end
    if reciprocalCondition==0
        error('Robust solve: scaled matrix is numerically singular (condition estimate infinite).');
    end
    if strict && (~isfinite(reciprocalCondition) || ...
            reciprocalCondition<minCond)
        error('Robust solve: scaled matrix is singular or poorly conditioned (rcond estimate %.3e).', ...
            reciprocalCondition);
    end

    % STEP 4: Solve scaled system. Backslash selects MATLAB's appropriate
    % sparse/dense factorization and pivoting; no explicit inverse.
    warningState=warning('query','MATLAB:singularMatrix');
    warningState2=warning('query','MATLAB:nearlySingularMatrix');
    warning('off','MATLAB:singularMatrix');
    warning('off','MATLAB:nearlySingularMatrix');
    cleanup=onCleanup(@() restoreWarnings(warningState,warningState2));
    y=As\bs;
    x=bsxfun(@times,colScale,y);
    if any(~isfinite(x(:)))
        error('Robust solve: singular or unstable system (nonfinite solution).');
    end

    % STEP 5: Verify residual in ORIGINAL unscaled equations.
    % Normwise backward error is dimensionless and works for large/small
    % physical units. Each RHS is checked separately.
    refinements=0;
    err=backwardError(A,x,b);
    while any(err>tol) && refinements<maxRef
        residual=b-A*x;
        dy=As\bsxfun(@times,rowScale,residual);
        correction=bsxfun(@times,colScale,dy);
        x=x+correction;
        if any(~isfinite(x(:)))
            error('Robust solve: iterative refinement produced nonfinite values.');
        end
        refinements=refinements+1;
        err=backwardError(A,x,b);
    end
    if any(err>tol)
        error('Robust solve: unscaled residual check failed (max backward error %.3e).',max(err));
    end
    info.backwardError=err;
    info.maxBackwardError=max(err);
    info.scaledReciprocalCondition=reciprocalCondition;
    info.poorConditioning=~isfinite(reciprocalCondition) || reciprocalCondition<minCond;
    info.refinements=refinements;
    info.usedScaling=scale;
    info.wasSparse=issparse(A);
end

function err=backwardError(A,x,b)
    residual=b-A*x;
    normA=norm(A,inf);
    err=zeros(1,size(b,2));
    for j=1:size(b,2)
        numerator=norm(residual(:,j),inf);
        denominator=normA*norm(x(:,j),inf)+norm(b(:,j),inf);
        if denominator==0
            err(j)=numerator;
        else
            err(j)=numerator/denominator;
        end
    end
end
function value=option(s,name,defaultValue)
    if isfield(s,name),value=s.(name);else,value=defaultValue;end
end
function restoreWarnings(w1,w2)
    warning(w1.state,'MATLAB:singularMatrix');
    warning(w2.state,'MATLAB:nearlySingularMatrix');
end
