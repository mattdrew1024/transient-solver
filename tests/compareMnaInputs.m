function problems = compareMnaInputs(mna, ref, tol)
%COMPAREMNAINPUTS  Compare solver.build_mna output with hand-stamped solver inputs.
%
%   problems = compareMnaInputs(mna, ref, tol)
%
%   Returns a cell array of messages, empty when everything matches.
%   Matrices are compared entry by entry; source values and nonlinear
%   functions are compared by evaluating them. ref may use the shortcuts
%   testRun.mlx uses: 0 for an unused C, dCxdp, F or dFdx. If ref has no
%   x0 (or it is empty), x0 must be all zeros.

if nargin < 3, tol = 1e-9; end
problems = {};
n = ref.lnth(1);

    function check(ok, msg)
        if ~ok, problems{end + 1} = msg; end
    end

check(isequal(mna.lnth, ref.lnth), sprintf('lnth is [%s], expected [%s]', ...
    num2str(mna.lnth), num2str(ref.lnth)));
% path is optional: runCircuit works it out when the stamper does not set it.
if isfield(mna, 'path')
    check(mna.path == ref.path, sprintf('path is %d, expected %d', mna.path, ref.path));
end
if ~isequal(mna.lnth, ref.lnth), return, end

check(max(abs(mna.G(:) - ref.G(:))) < tol, 'G differs');
check(max(abs(mna.C(:) - refMatrix(ref.C, n))) < tol, 'C differs');
x0 = zeros(n, 1);
if isfield(ref, 'x0') && ~isempty(ref.x0), x0 = ref.x0(:); end
check(max(abs(mna.x0(:) - x0)) < tol, sprintf('x0 is [%s], expected [%s]', ...
    num2str(mna.x0(:).'), num2str(x0.')));
if isfield(ref, 'names') && ~isempty(ref.names)
    check(isequal(mna.names(:), ref.names(:)), sprintf('names are {%s}, expected {%s}', ...
        strjoin(mna.names(:)', ', '), strjoin(ref.names(:)', ', ')));
end

% B: stamps, flags, and values at a few times
check(size(mna.B, 1) == size(ref.B, 1), 'B has the wrong number of rows');
if size(mna.B, 1) == size(ref.B, 1)
    for r = 1:size(ref.B, 1)
        check(isequal(mna.B{r, 1}, ref.B{r, 1}), sprintf('B row %d stamp differs', r));
        check(logical(mna.B{r, 3}) == logical(ref.B{r, 3}), sprintf('B row %d flag differs', r));
        for t = [0, 0.37, 2.1, 9.9]
            check(abs(sourceAt(mna.B(r, :), t) - sourceAt(ref.B(r, :), t)) < tol, ...
                sprintf('B row %d value differs at t = %g', r, t));
        end
    end
end

% Sensitivity rows: stamps and node pairs
for name = ["dGxdp", "dCxdp"]
    ours = refRows(mna.(name), n, mna.lnth(2));
    theirs = refRows(ref.(name), n, ref.lnth(2));
    check(isequal(size(ours), size(theirs)), sprintf('%s has the wrong size', name));
    if isequal(size(ours), size(theirs))
        for r = 1:size(theirs, 1)
            same = isequal(ours{r, 1}, theirs{r, 1}) && isequal(ours{r, 2}, theirs{r, 2});
            zeroBoth = ~any(ours{r, 1}) && ~any(theirs{r, 1});
            check(same || zeroBoth, sprintf('%s row %d differs', name, r));
        end
    end
end

% Nonlinear rows: stamps, node pairs, and function values (relative
% tolerance, so exponentials with huge values compare fairly)
for name = ["F", "dFdx"]
    ours = mna.(name);
    theirs = ref.(name);
    if ~iscell(ours), ours = cell(0, 3); end      % 0 means "no nonlinear parts"
    if ~iscell(theirs), theirs = cell(0, 3); end
    check(size(ours, 1) == size(theirs, 1), sprintf('%s has the wrong number of rows', name));
    if size(ours, 1) == size(theirs, 1)
        for r = 1:size(theirs, 1)
            check(isequal(ours{r, 1}, theirs{r, 1}), sprintf('%s row %d stamp differs', name, r));
            check(isequal(ours{r, 3}, theirs{r, 3}), sprintf('%s row %d nodes differ', name, r));
            for vv = [-1.3 0 0.4 0.7; 2 0.5 -0.7 0]
                a = ours{r, 2}(vv(1), vv(2));
                b = theirs{r, 2}(vv(1), vv(2));
                check(abs(a - b) <= tol*max(1, abs(b)), ...
                    sprintf('%s row %d function differs at (%g, %g)', name, r, vv(1), vv(2)));
            end
        end
    end
end
end


function v = sourceAt(row, t)
if row{3}
    v = row{2}(t);
else
    v = row{2};
end
end

function M = refMatrix(A, n)
% testRun passes 0 for an unused C; treat that as an n-by-n zero matrix.
if isscalar(A) && A == 0 && n > 1
    M = zeros(n);
else
    M = A;
end
M = M(:);
end

function rows = refRows(A, n, p)
% testRun (and a stamper) may pass 0 for an unused dCxdp; treat that as p zero rows.
if iscell(A)
    rows = A;
else
    rows = repmat({zeros(n, 1), [0, 0]}, p, 1);
end
end
