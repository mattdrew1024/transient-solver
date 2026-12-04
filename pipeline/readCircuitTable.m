function [T, source] = readCircuitTable(circuit)
%READCIRCUITTABLE  A circuit CSV file or table in, a table of text out.
%
%   T = readCircuitTable('my_circuit.csv')
%   T = readCircuitTable(T)      % e.g. the GUI's Netlist tab
%
%   Every column becomes a string column, with blank cells as "". This is
%   the table that solver.build_mna(T) takes, so runCircuit, the GUI and the
%   tests all hand the stamper the same thing.

if istable(circuit)
    T = circuit;
    source = 'table';
elseif ischar(circuit) || isstring(circuit)
    file = char(circuit);
    if ~isfile(file)
        error('runCircuit:noFile', 'Circuit file not found: %s', file);
    end
    opts = detectImportOptions(file, 'FileType', 'text', 'Delimiter', ',');
    opts = setvartype(opts, 'string');   % read everything as text: no type guessing
    T = readtable(file, opts);
    source = file;
else
    error('runCircuit:badInput', 'Give a circuit CSV file name or a circuit table.');
end
% The GUI's table holds char cells; edited cells may hold numbers or []. Make
% every column a string column, with empty cells as "".
for v = string(T.Properties.VariableNames)
    T.(v) = toText(T.(v));
end
end

function s = toText(col)
if iscell(col)
    s = strings(size(col));
    for k = 1:numel(col)
        c = col{k};
        if isempty(c) || (isnumeric(c) && all(isnan(c)))
            s(k) = "";
        elseif isnumeric(c) || islogical(c)
            s(k) = string(sprintf('%.15g', double(c)));
        else
            s(k) = string(c);
        end
    end
elseif isnumeric(col) || islogical(col)
    s = strings(size(col));
    ok = ~isnan(double(col));
    s(ok) = compose('%.15g', double(col(ok)));
else
    s = string(col);
    s(ismissing(s)) = "";
end
s = strtrim(s);
end
