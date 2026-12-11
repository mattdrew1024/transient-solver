function results = test_known_circuits(which)
%TEST_KNOWN_CIRCUITS  Stamp and solve the textbook circuits, check the answers.
%
%   results = test_known_circuits()        % all circuits
%   results = test_known_circuits([1 4])   % only some, by id
%
%   For every circuit in knownCircuits():
%     1. Stamp:       solver.build_mna(T) must give the same q, f, b, C, G,
%                     Sq, Sf and starting state as the matrices stamped by
%                     hand (compareModelInputs).
%     2. Response:    Evan's solver, through runCircuit, must give the known
%                     circuit response x(t).
%     3. Sensitivity: and the known dx/dp. The known answers are written for
%                     p = 1/R; paramScale converts them when build_mna uses
%                     p = R, so the test works with either choice.
%
%   Needs solver.build_mna and Evan's solver (+solver/TADsens_Full_Direct_
%   Solver_Explained) on the path: open transient-solver.prj. The hand
%   stamps in knownCircuits use p = L for inductors and put voltage-source
%   currents before inductor currents, the same as build_mna.

circuits = knownCircuits();
if nargin >= 1 && ~isempty(which)
    circuits = circuits(ismember([circuits.id], which));
end
here = fileparts(mfilename('fullpath'));
rows = cell(0, 6);

for c = circuits
    file = fullfile(here, 'circuits', 'known', c.file);
    label = sprintf('%02d %s', c.id, c.title);

    % ---- 1. stamping
    try
        T = readCircuitTable(file);
        model = solver.build_mna(T);
        scale = paramScale(model, T);
        problems = compareModelInputs(model, c.ref, 1e-9, scale);
    catch ME
        model = [];
        scale = [];
        problems = {['solver.build_mna failed: ' ME.message]};
    end
    stampStatus = passFail(problems);
    stampNote = strjoin(problems, '; ');

    % ---- 2 and 3. solve and compare with the known response
    respStatus = "SKIP";  respNote = "";
    sensStatus = "SKIP";  sensNote = "";
    if isempty(model)
        respNote = "not stamped";
    else
        [x, M, t, err] = solve(file, c);
        if strlength(err) > 0
            respStatus = "FAIL";
            respNote = "solver: " + err;
        else
            [respStatus, respNote] = checkResponse(x, t, c);
            if ~isempty(c.sens)
                [sensStatus, sensNote] = checkSensitivity(M, t, c, scale);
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

function [x, M, t, err] = solve(file, c)
% Solve through runCircuit, the same pipeline main and the GUI's Run panel use.
% runCircuit picks Evan's solver because build_mna returns his model format.
r = runCircuit(file, 'h', c.h, 'time', c.time);
close all
x = r.x; M = r.M; t = r.t; err = "";
if ~r.ok
    err = string(r.error.message);
end
end

function [status, note] = checkResponse(x, t, c)
bad = {};
worst = {};
for k = 1:numel(c.checks)
    ck = c.checks(k);
    cols = pickColumns(t, ck.window);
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

function [status, note] = checkSensitivity(M, t, c, scale)
% The known answers are d/dg for resistors; scale(j) turns them into d/dp
% for build_mna's parameter (paramScale).
bad = {};
worst = {};
for k = 1:numel(c.sens)
    s = c.sens(k);
    cols = pickColumns(t, s.window);
    expected = scale(s.param)*s.fun(t(cols));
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

function cols = pickColumns(t, window)
% Every computed step after t = 0 (t = 0 is the given starting state).
cols = false(size(t));
cols(2:end) = true;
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
