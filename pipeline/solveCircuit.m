function [t, x, M, info] = solveCircuit(mna, options)
%SOLVECIRCUIT  The one place the rest of the project calls the math team's solver.
%
%   [t, x, M, info] = solveCircuit(mna, struct('h', h, 'time', time))
%
%   Owned by the math team (workflow doc, section 3). When Lasha's and
%   Evan's solvers are merged or swapped, only this file changes; main,
%   runCircuit and the tests keep calling it the same way.
%
%   Right now it calls Lasha's runSolver and smooths over its known gaps:
%     - runSolver needs time/h to be an exact whole number, so h is nudged
%       (by far less than a percent) until it is.
%     - runSolver has no x0 input yet. A circuit with an initial condition
%       is still solved from x = 0, with a warning in info.messages.
%       Once runSolver takes x0 as a 12th input, it is passed automatically.
%     - On Paths 2 and 3, runSolver leaves the last column of x unset, and
%       that also spoils the last column of M, so the last two time points
%       are dropped.
%     - runSolver's own figures are closed and its debugging printout is
%       hidden; showResults draws labelled plots instead.
%
%   Outputs:
%     t     1-by-N times (s)
%     x     n-by-N solution, rows in the order of mna.names
%     M     1-by-p cell; M{k} is n-by-N, dx/dp for parameter k
%     info  struct: h, time (as actually used), messages (cell of char)

h = options.h;
time = options.time;
messages = {};

[h, nudged] = exactStep(h, time);
if nudged
    messages{end + 1} = sprintf('h adjusted to %.6g s so the end time is a whole number of steps.', h);
end

takesX0 = nargin('runSolver') >= 12;
if any(mna.x0(:) ~= 0) && ~takesX0
    messages{end + 1} = ['The circuit has initial conditions, but runSolver has no x0 ' ...
        'input yet, so it starts from x = 0.'];
end

before = findall(0, 'Type', 'figure');
cleaner = onCleanup(@() closeNewFigures(before));
x = []; M = {}; t = [];
try
    % evalc hides the matrices that runSolver's numaricalDerivitive prints
    if takesX0
        evalc(['[~, ~, x, M, t] = runSolver(mna.C, mna.dCxdp, mna.G, mna.dGxdp, ', ...
               'mna.F, mna.dFdx, mna.B, mna.lnth, h, time, mna.path, mna.x0);']);
    else
        evalc(['[~, ~, x, M, t] = runSolver(mna.C, mna.dCxdp, mna.G, mna.dGxdp, ', ...
               'mna.F, mna.dFdx, mna.B, mna.lnth, h, time, mna.path);']);
    end
catch ME
    if isempty(x)
        if contains(ME.message, 'Limits') || contains(ME.identifier, 'lim', 'IgnoreCase', true)
            error('solveCircuit:solverPlot', ['runSolver solved the circuit but then failed ' ...
                'while drawing its own plots (every curve is flat): %s'], ME.message);
        end
        rethrow(ME);
    end
end

if mna.path >= 2 && numel(t) > 3
    keep = 1:numel(t) - 2;
    t = t(keep);
    x = x(:, keep);
    M = cellfun(@(m) m(:, keep), M, 'UniformOutput', false);
end

info = struct('h', h, 'time', time, 'messages', {messages});
end


% ======================================================================

function [h, nudged] = exactStep(h, time)
% runSolver allocates time/h + 1 columns, which errors unless time/h is an
% exact whole number in floating point. Try nearby step counts until it is.
nudged = false;
N = round(time/h);
if N < 1
    error('solveCircuit:badStep', 'h (%g s) is longer than the end time (%g s).', h, time);
end
if time/h == N
    return
end
for k = [N, N + 1, N - 1, N + 2, N - 2, N + 3, N - 3]
    if k >= 1 && time/(time/k) == k
        nudged = abs(time/k - h) > 1e-12*h;
        h = time/k;
        return
    end
end
error('solveCircuit:badStep', ['Could not find a step near h = %g s that divides ' ...
    'time = %g s exactly. Choose h so that time/h is a whole number.'], h, time);
end

function closeNewFigures(before)
now = findall(0, 'Type', 'figure');
close(now(~ismember(now, before)));
end
