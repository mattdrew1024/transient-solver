function b = solverBackend()
%SOLVERBACKEND  The GUI's only connection to the solver team's functions.
%
%   b = solverBackend()
%
%   Returns a struct with these fields (a test can build the same struct
%   with fake functions and pass it to solveCircuit):
%     name             text shown in the GUI
%     isMock           false here; true only for test doubles
%     needsLiveSource  true: runSolver cannot plot an all-zero solution
%     check()          [ok, message]  ok only if both functions can be called
%     buildMna(T)      mna struct (the fields of solver.build_mna)
%     run(mna,h,stop,path)
%                      struct with x, M, t, notes. x(:,k) is the state at
%                      t(k); M{m} is dx/dp for the m-th parameter.
%
%   If the solver team changes a function signature, only this file changes.
%   runSolver quirks that are worked around here (the solver is not edited):
%     - it opens figures: they are created hidden and closed again
%     - it sizes arrays with time/h + 1, which must be exactly whole
%     - paths 2 and 3 never fill the last time point: it is dropped, and a
%       note says so

b = struct('name', 'solver.build_mna + runSolver', 'isMock', false, ...
    'needsLiveSource', true, 'check', @checkBackend, ...
    'buildMna', @buildMna, 'run', @runBackend);
end

function [ok, msg] = checkBackend()
% Being on the path is not enough: on main, build_mna.m is a placeholder
% script, which exists but cannot be called.
ok = false;
if isempty(which('solver.build_mna'))
    msg = 'solver.build_mna is not on the MATLAB path. Open transient-solver.prj.';
    return
end
try
    nIn = nargin('solver.build_mna');
catch
    msg = ['solver.build_mna is on the path but is not a function yet (on main it is ' ...
        'still the Integration team''s placeholder script).'];
    return
end
if nIn ~= 1
    msg = sprintf('solver.build_mna takes %d inputs, but the GUI passes 1 (the circuit table).', nIn);
    return
end
if isempty(which('runSolver'))
    msg = ['runSolver is not on the MATLAB path. Open transient-solver.prj ' ...
        '(it lives in +solver/solver_LashaVersion).'];
    return
end
try
    nRun = nargin('runSolver');
catch
    msg = 'runSolver is on the path but is not a function.';
    return
end
if nRun ~= 11
    msg = sprintf('runSolver takes %d inputs, but the GUI passes 11.', nRun);
    return
end
ok = true;
msg = '';
end

function mna = buildMna(T)
mna = solver.build_mna(T);
end

function out = runBackend(mna, h, stopTime, path)
notes = {};
nSteps = round(stopTime / h);
[hRun, stopRun] = exactSteps(h, nSteps);
if hRun ~= h || stopRun ~= stopTime
    notes{end + 1} = sprintf(['runSolver needs stop time / step to be exactly %d in floating ' ...
        'point, so the step and stop time were adjusted by %.1e and %.1e (relative).'], ...
        nSteps, abs(hRun - h) / h, abs(stopRun - stopTime) / stopTime);
    notes{end + 1} = sprintf('Requested h=%.17g, stop=%.17g; actual h=%.17g, stop=%.17g s.', h, stopTime, hRun, stopRun);
end

[x, M, t] = runHidden(mna, hRun, stopRun, path);

if path >= 2
    x = x(:, 1:end - 1);
    t = t(1:end - 1);
    for m = 1:numel(M)
        M{m} = M{m}(:, 1:end - 1);
    end
    notes{end + 1} = sprintf(['Incomplete time coverage: unfilled endpoint omitted; actual last sample %.17g s, requested stop %.17g s. ' ...
        'Dynamic sensitivity results are provisional and have not been validated.'], t(end), stopTime);
end
out = struct('x', x, 'M', {M}, 't', t, 'notes', {notes});
end

function [h, stopTime] = exactSteps(h, nSteps)
% Nudge h and the stop time by a few ulps until time/h is exactly nSteps
% (5e-3/1e-5 is not). The caller reports any change to the user.
offsets = [0 1 -1 2 -2 3 -3 4 -4 5 -5 6 -6 7 -7 8 -8];
for i = offsets
    h2 = h + i * eps(h);
    for j = offsets
        t2 = nSteps * h2 + j * eps(nSteps * h2);
        if t2 / h2 == nSteps
            h = h2;
            stopTime = t2;
            return
        end
    end
end
error('solverBackend:ratio', 'Could not make stop time / step exactly %d. Try a different time step.', nSteps);
end

function [x, M, t] = runHidden(mna, h, stopTime, path)
% runSolver opens its own figures; keep them hidden and close them afterwards.
oldVisible = get(groot, 'DefaultFigureVisible');
before = findall(groot, 'Type', 'figure');
set(groot, 'DefaultFigureVisible', 'off');
cleanup = onCleanup(@() closeNewFigures(oldVisible, before)); %#ok<NASGU>
[~, ~, x, M, t] = runSolver(mna.C, mna.dCxdp, mna.G, mna.dGxdp, mna.F, mna.dFdx, ...
    mna.B, mna.lnth, h, stopTime, path);
end

function closeNewFigures(oldVisible, before)
set(groot, 'DefaultFigureVisible', oldVisible);
figs = findall(groot, 'Type', 'figure');
for k = 1:numel(figs)
    if isempty(before) || ~any(figs(k) == before)
        delete(figs(k));
    end
end
end
