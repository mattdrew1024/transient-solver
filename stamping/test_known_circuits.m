function results = test_known_circuits(which)
%TEST_KNOWN_CIRCUITS  Stamp and solve the textbook circuits, check the answers.
%
%   results = test_known_circuits()        % all circuits
%   results = test_known_circuits([1 4])   % only some, by id
%
%   For every circuit in knownCircuits():
%     1. Stamp:     build_mna(csv) must equal the matrices stamped by hand.
%     2. Response:  runSolver's x(t) must match the known circuit response.
%     3. Sensitivity: runSolver's M(t) must match the known dx/dp.
%   A circuit that needs an initial state (IC) is only solved once
%   runSolver accepts x0 as a 12th input; until then step 2 is skipped.
%
%   Needs build_mna and runSolver on the path (open transient-solver.prj).

circuits = knownCircuits();
if nargin >= 1 && ~isempty(which)
    circuits = circuits(ismember([circuits.id], which));
end
here = fileparts(mfilename('fullpath'));
solverTakesX0 = nargin('runSolver') >= 12;
rows = cell(0, 6);

for c = circuits
    file = fullfile(here, 'test_circuits', 'known', c.file);
    label = sprintf('%02d %s', c.id, c.title);

    % ---- 1. stamping
    try
        mna = build_mna(file);
        problems = compareMnaInputs(mna, c.ref, 1e-9);
    catch ME
        mna = [];
        problems = {['build_mna failed: ' ME.message]};
    end
    stampStatus = passFail(problems);
    stampNote = strjoin(problems, '; ');

    % ---- 2 and 3. solve and compare with the known response
    respStatus = "SKIP";  respNote = "";
    sensStatus = "SKIP";  sensNote = "";
    if isempty(mna)
        respNote = "not stamped";
    elseif c.needsX0 && ~solverTakesX0
        respNote = "runSolver has no x0 input yet; this circuit starts from an IC";
    else
        [x, M, t, err] = solve(mna, c, solverTakesX0);
        if strlength(err) > 0
            respStatus = "FAIL";
            respNote = "runSolver: " + err;
        else
            [respStatus, respNote] = checkResponse(x, t, c);
            if ~isempty(c.sens)
                [sensStatus, sensNote] = checkSensitivity(M, t, c);
            else
                sensNote = "no sensitivity parameters";
            end
        end
    end

    note = strjoin(nonEmpty([stampNote, respNote, sensNote]), ' | ');
    rows(end + 1, :) = {label, c.level, stampStatus, respStatus, sensStatus, note}; %#ok<AGROW>
end

results = cell2table(rows, 'VariableNames', ...
    {'Circuit', 'Level', 'Stamp', 'Response', 'Sensitivity', 'Notes'});
disp(results)
end


% ======================================================================

function [x, M, t, err] = solve(mna, c, takesX0)
x = []; M = {}; t = []; err = "";
before = findall(0, 'Type', 'figure');
try
    if takesX0
        evalc(['[~, ~, x, M, t] = runSolver(mna.C, mna.dCxdp, mna.G, mna.dGxdp, ', ...
               'mna.F, mna.dFdx, mna.B, mna.lnth, c.h, c.time, mna.path, mna.x0);']);
    else
        % evalc hides the debugging output numaricalDerivitive prints
        evalc(['[~, ~, x, M, t] = runSolver(mna.C, mna.dCxdp, mna.G, mna.dGxdp, ', ...
               'mna.F, mna.dFdx, mna.B, mna.lnth, c.h, c.time, mna.path);']);
    end
catch ME
    err = string(ME.message);
end
figsNow = findall(0, 'Type', 'figure');
close(figsNow(~arrayfun(@(f) any(f == before), figsNow)));
end

function [status, note] = checkResponse(x, t, c)
bad = {};
worst = {};
for k = 1:numel(c.checks)
    ck = c.checks(k);
    cols = pickColumns(t, ck.window, 1);
    expected = ck.fun(t(cols));
    got = x(ck.row, cols);
    e = max(abs(got - expected));
    if e > ck.tol
        bad{end + 1} = sprintf('%s: off by %.3g (allowed %.3g)', ck.label, e, ck.tol); %#ok<AGROW>
    else
        worst{end + 1} = sprintf('%.2g', e); %#ok<AGROW>
    end
end
status = passFail(bad);
if isempty(bad)
    note = "x(t) matches (max error " + strjoin(string(worst), ", ") + ")";
else
    note = strjoin(bad, '; ');
end
end

function [status, note] = checkSensitivity(M, t, c)
bad = {};
worst = {};
for k = 1:numel(c.sens)
    s = c.sens(k);
    % The last two columns of M depend on runSolver's unset last x column.
    cols = pickColumns(t, s.window, 2);
    expected = s.fun(t(cols));
    got = M{s.param}(s.row, cols);
    scale = max(abs(expected));
    rel = max(abs(got - expected)) / max(scale, eps);
    if rel > s.relTol
        bad{end + 1} = sprintf('%s: off by %.2g%% (allowed %.2g%%)', ...
            s.label, 100*rel, 100*s.relTol); %#ok<AGROW>
    else
        worst{end + 1} = sprintf('%.2g%%', 100*rel); %#ok<AGROW>
    end
end
status = passFail(bad);
if isempty(bad)
    note = "M(t) matches (max error " + strjoin(string(worst), ", ") + ")";
else
    note = strjoin(bad, '; ');
end
end

function cols = pickColumns(t, window, dropAtEnd)
% Skip t = 0 (the solver's starting value) and the last column(s), which
% runSolver leaves unset.
cols = false(size(t));
cols(2:end - dropAtEnd) = true;
if ~isempty(window)
    cols = cols & window(t);
end
end

function s = passFail(problems)
if isempty(problems)
    s = "PASS";
else
    s = "FAIL";
end
end

function out = nonEmpty(parts)
parts = string(parts);
out = parts(strlength(parts) > 0);
if isempty(out), out = ""; end
end
