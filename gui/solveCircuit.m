function result = solveCircuit(T, h, stopTime)
%SOLVECIRCUIT  Check the Simulate tab's inputs, run runCircuit, label the result.
%
%   result = solveCircuit(T, h, stopTime)
%
%   T is a table with the circuit CSV columns; h and stopTime are in seconds.
%   The solving itself is done by pipeline/runCircuit, as in main and the
%   tests. result has t, x, M, names, units (V or A for each name), params,
%   labels (the text for each sensitivity), h, stop and notes.

checkTime(h, 'time step', 'solveCircuit:step');
checkTime(stopTime, 'stop time', 'solveCircuit:stop');
ratio = stopTime / h;
nSteps = round(ratio);
if ~isfinite(ratio) || nSteps < 1 || abs(ratio - nSteps) > 1e-9*nSteps
    error('solveCircuit:ratio', ...
        'Stop time / time step must be a whole number, but %g / %g = %.9g.', stopTime, h, ratio);
end
if nSteps + 1 > 2e6
    error('solveCircuit:size', '%d time points is too many. Use a larger step.', nSteps + 1);
end
if ~istable(T)
    error('solveCircuit:notTable', 'The circuit must be a table in the standard circuit CSV format.');
end
T = readCircuitTable(T);
checkTable(T);

r = runCircuit(T, 'h', h, 'time', stopTime);
if ~r.ok
    ME = MException('solveCircuit:failed', 'The %s step failed: %s', r.stage, r.error.message);
    throw(addCause(ME, r.error));
end

units = repmat({'V'}, 1, numel(r.names));
units(startsWith(r.names, 'i(')) = {'A'};
result = struct('t', r.t, 'x', r.x, 'M', {r.M}, 'names', {r.names}, 'units', {units}, ...
    'params', {r.params}, 'labels', {strcat('dx/d', r.params)}, ...
    'h', h, 'stop', stopTime, 'notes', {r.messages});
end

function checkTime(value, name, id)
if ~(isnumeric(value) && isscalar(value) && isreal(value) && isfinite(value) && value > 0)
    error(id, 'The %s must be a positive, finite number (seconds).', name);
end
end

function checkTable(T)
expected = {'Designator', 'Type', 'NodePos', 'NodeNeg', 'Value', 'Waveform', 'Amplitude', ...
    'Frequency', 'Phase', 'IC', 'Sensitivity', 'Expression', 'Derivative'};
missingCols = setdiff(expected, T.Properties.VariableNames);
if ~isempty(missingCols)
    error('solveCircuit:columns', 'The circuit table has no column %s.', strjoin(missingCols, ', '));
end
if height(T) == 0
    error('solveCircuit:empty', 'The circuit table has no rows.');
end
% The inspector writes "?" for a terminal that is not connected.
bad = T.NodePos == "?" | T.NodeNeg == "?";
if any(bad)
    error('solveCircuit:node', 'These parts have an unconnected terminal ("?"): %s.', ...
        strjoin(T.Designator(bad), ', '));
end
bad = ~ismember(T.Sensitivity, ["", "0", "1"]);
if any(bad)
    error('solveCircuit:sensitivity', 'Sensitivity must be 0, 1 or blank (check %s).', ...
        strjoin(T.Designator(bad), ', '));
end
end
