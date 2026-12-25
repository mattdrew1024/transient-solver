function result = solveCircuit(T, h, stopTime, backend)
%SOLVECIRCUIT  Validate the circuit and run the selected backend.
%   T uses the standard circuit CSV columns. h and stopTime are in seconds.
%   An optional backend struct allows independent testing.
%   The result contains t, x, M, state and parameter labels, requested
%   settings, solver path and notes about backend limitations.

if nargin < 4
    backend = solverBackend();
end

checkTime(h, 'time step', 'solveCircuit:step');
checkTime(stopTime, 'stop time', 'solveCircuit:stop');
ratio = stopTime / h;
nSteps = round(ratio);
if ~isfinite(ratio) || nSteps < 1 || abs(ratio - nSteps) > 8 * eps(max(1, ratio))
    error('solveCircuit:ratio', ...
        'Stop time / time step must be a whole number, but %g / %g = %.9g.', stopTime, h, ratio);
end
if nSteps + 1 > 2e6
    error('solveCircuit:size', '%d time points is too many. Use a larger step.', nSteps + 1);
end

if ~istable(T)
    error('solveCircuit:notTable', 'The circuit must be a table in the standard circuit CSV format.');
end
T = asText(T);
checkColumns(T);
checkNodes(T);
checkSensitivity(T);

[path, reason] = suggestSolverPath(T);
if any(path == [1 3])
    error('solveCircuit:unsupported', ...
        '%s\nNonlinear (NL) parts are not supported by the solver backend yet, so this circuit cannot be run.', reason);
end
if backend.needsLiveSource && ~hasActiveSource(T)
    error('solveCircuit:noSource', ...
        ['Every source is zero, so every unknown would be zero and runSolver cannot plot it. ' ...
        'Set a nonzero source in the model and inspect it again.']);
end

[ok, msg] = backend.check();
if ~ok
    error('solveCircuit:backend', 'The solver backend is not available: %s', msg);
end

mna = callBackend(@() backend.buildMna(T), 'Building the matrices');
checkMna(mna, path);
out = callBackend(@() backend.run(mna, h, stopTime, path), 'Running the solver');
checkOutput(out, mna);
if isempty(out.t)
    error('solveCircuit:dimensions', 'The solver returned no time samples.');
end

notes = out.notes(:)';
if isfield(mna, 'x0') && any(mna.x0(:) ~= 0)
    notes{end + 1} = ['The table has initial conditions, but runSolver starts every unknown ' ...
        'from zero, so they are ignored.'];
end

result = struct('t', out.t(:)', 'x', out.x, 'M', {out.M}, 'names', {mna.names(:)'}, ...
    'units', {stateUnits(mna.names)}, 'params', {mna.params(:)'}, ...
    'labels', {sensitivityLabels(T, mna.params)}, 'path', path, 'reason', reason, ...
    'h', h, 'stop', stopTime, 'notes', {notes}, ...
    'backend', backend.name, 'isMock', backend.isMock);
end

% ---------------------------------------------------------------------
% input checks
% ---------------------------------------------------------------------

function checkTime(value, name, id)
if ~(isnumeric(value) && isscalar(value) && isreal(value) && isfinite(value) && value > 0)
    error(id, 'The %s must be a positive, finite number (seconds).', name);
end
end

function T = asText(T)
% Cells edited in the app may be text, numbers or empty; make every column
% a cell array of text, with '' for blanks.
for k = 1:width(T)
    col = T.(k);
    if iscell(col)
        out = cellfun(@cellText, col, 'UniformOutput', false);
    else
        v = string(col);
        v(ismissing(v)) = "";
        out = cellstr(v);
    end
    T.(k) = strtrim(out);
end
end

function s = cellText(c)
if isempty(c)
    s = '';
elseif isnumeric(c) || islogical(c)
    s = sprintf('%.15g', c(1));
else
    s = char(string(c));
end
end

function checkColumns(T)
% The standard circuit CSV columns (same list as inspectCircuit and writeCircuitCsv).
expected = {'Designator', 'Type', 'NodePos', 'NodeNeg', 'Value', 'Waveform', 'Amplitude', ...
    'Frequency', 'Phase', 'IC', 'Sensitivity', 'Expression', 'Derivative'};
missing = setdiff(expected, T.Properties.VariableNames);
if ~isempty(missing)
    error('solveCircuit:columns', ['The circuit table must use the standard circuit CSV columns.\n' ...
        'Missing: %s\nFound: %s'], strjoin(missing, ', '), strjoin(T.Properties.VariableNames, ', '));
end
if height(T) == 0
    error('solveCircuit:empty', 'The circuit table has no rows.');
end
end

function checkNodes(T)
% The inspector writes "?" for a terminal that is not connected; build_mna
% would treat it as a node name, so stop here instead.
bad = strcmp(T.NodePos, '?') | strcmp(T.NodeNeg, '?');
if any(bad)
    error('solveCircuit:node', 'These parts have an unconnected terminal ("?"): %s.', ...
        strjoin(T.Designator(bad)', ', '));
end
end

function checkSensitivity(T)
flag = T.Sensitivity;
bad = ~(strcmp(flag, '') | strcmp(flag, '0') | strcmp(flag, '1'));
if any(bad)
    error('solveCircuit:sensitivity', 'Sensitivity must be 0, 1 or blank (check %s).', ...
        strjoin(T.Designator(bad)', ', '));
end
wrongType = strcmp(flag, '1') & ~ismember(upper(T.Type), {'R', 'C', 'L'});
if any(wrongType)
    error('solveCircuit:sensitivity', 'Sensitivity = 1 is only for R, C or L parts (check %s).', ...
        strjoin(T.Designator(wrongType)', ', '));
end
end

function tf = hasActiveSource(T)
% True if a V or I source is SIN or has a nonzero value.
tf = false;
for k = 1:height(T)
    isSource = any(strcmp(upper(T.Type{k}), {'V', 'I'}));
    if isSource && (strcmp(T.Waveform{k}, 'SIN') || str2double(T.Value{k}) ~= 0)
        tf = true;
        return
    end
end
end

% ---------------------------------------------------------------------
% backend calls and result checks
% ---------------------------------------------------------------------

function out = callBackend(fn, what)
% Keep the backend's own message and identifier as the cause.
try
    out = fn();
catch ME
    wrapped = MException('solveCircuit:backendFailed', '%s failed: %s', what, ME.message);
    throw(addCause(wrapped, ME));
end
end

function checkMna(mna, path)
need = {'G', 'lnth', 'names', 'params'};
for k = 1:numel(need)
    if ~isstruct(mna) || ~isfield(mna, need{k})
        error('solveCircuit:dimensions', 'The backend result has no field "%s".', need{k});
    end
end
nx = mna.lnth(1);
if ~isequal(size(mna.G), [nx nx]) || numel(mna.names) ~= nx ...
        || numel(mna.params) ~= mna.lnth(2) ...
        || (path >= 2 && ~isequal(size(mna.C), [nx nx]))
    error('solveCircuit:dimensions', ...
        'The backend matrices do not match lnth = [%d %d] (G, C, names or params has the wrong size).', mna.lnth);
end
end

function checkOutput(out, mna)
nx = mna.lnth(1);
np = mna.lnth(2);
need = {'x', 'M', 't', 'notes'};
for k = 1:numel(need)
    if ~isstruct(out) || ~isfield(out, need{k})
        error('solveCircuit:dimensions', 'The solver output has no field "%s".', need{k});
    end
end
nt = numel(out.t);
if size(out.x, 1) ~= nx || size(out.x, 2) ~= nt
    error('solveCircuit:dimensions', ['The nominal result is %d x %d but %d unknowns and ' ...
        '%d time points were expected.'], size(out.x, 1), size(out.x, 2), nx, nt);
end
if numel(out.M) ~= np
    error('solveCircuit:dimensions', 'The solver returned %d sensitivity matrices but %d were expected.', ...
        numel(out.M), np);
end
for m = 1:np
    if ~isequal(size(out.M{m}), [nx nt])
        error('solveCircuit:dimensions', 'Sensitivity %d (%s) is %d x %d but %d x %d was expected.', ...
            m, mna.params{m}, size(out.M{m}, 1), size(out.M{m}, 2), nx, nt);
    end
end
if any(~isfinite(out.x(:))) || any(~isfinite(out.t(:)))
    error('solveCircuit:nonfinite', 'The solver returned NaN or Inf. The circuit may be singular.');
end
for m = 1:np
    if any(~isfinite(out.M{m}(:)))
        error('solveCircuit:nonfinite', 'The sensitivity for %s contains NaN or Inf.', mna.params{m});
    end
end
if nt > 1 && any(diff(out.t(:)) <= 0)
    error('solveCircuit:dimensions', 'The time vector is not increasing.');
end
end

% ---------------------------------------------------------------------
% labels
% ---------------------------------------------------------------------

function units = stateUnits(names)
% build_mna names unknowns v(node) and i(part).
units = cell(1, numel(names));
for k = 1:numel(names)
    if startsWith(names{k}, 'i(')
        units{k} = 'A';
    else
        units{k} = 'V';
    end
end
end

function labels = sensitivityLabels(T, params)
% The parameter is what build_mna differentiates by: conductance for a
% resistor, capacitance for a capacitor, inverse inductance for an inductor.
labels = cell(1, numel(params));
for j = 1:numel(params)
    kind = upper(T.Type{strcmp(T.Designator, params{j})});
    switch kind
        case 'R'
            p = sprintf('1/%s (S)', params{j});
        case 'C'
            p = sprintf('%s (F)', params{j});
        otherwise
            p = sprintf('1/%s (1/H)', params{j});
    end
    labels{j} = sprintf('dx/dp: p = %s', p);
end
end
