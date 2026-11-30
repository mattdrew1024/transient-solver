function results = runCircuit(circuit, varargin)
%RUNCIRCUIT  Circuit -> build_mna -> solver -> results. Never opens a window.
%
%   results = runCircuit('my_circuit.csv')
%   results = runCircuit(T)                  % a circuit table, e.g. the GUI's Netlist tab
%   results = runCircuit(..., 'h', 1e-4, 'time', 5e-3)
%
%   This is the one pipeline that main, the GUI and the tests all call, so
%   they can never disagree about how a circuit is solved.
%
%   Options (name-value):
%     h        time step in s. Default: chosen from the circuit's time constants.
%     time     end time in s (the start is always 0). Default: chosen the same way.
%     stamper  function that turns a circuit table into the mna struct.
%              Default @build_mna (the integration team's function).
%
%   results fields (workflow doc, section 4.4):
%     ok        true if every step worked
%     stage     the step that failed: 'read', 'stamp' or 'solve' ('' if ok)
%     t         1-by-N times
%     x         n-by-N solution, one row per unknown
%     M         1-by-p cell, M{k} is n-by-N: dx/dp for parameter k
%     names     label of each row of x: v(n1), i(V1), i(L1), ...
%     params    label of each sensitivity parameter: 1/R1, C1, 1/L1, ...
%     circuit   the circuit table that was solved
%     mna       the stamped solver inputs
%     options   the h and time actually used, and the source of the circuit
%     messages  notes and warnings from every step
%     error     the MException if a step failed, else []

p = inputParser;
p.FunctionName = 'runCircuit';
addParameter(p, 'h', [], @(v) isempty(v) || (isscalar(v) && v > 0));
addParameter(p, 'time', [], @(v) isempty(v) || (isscalar(v) && v > 0));
addParameter(p, 'stamper', @build_mna, @(f) isa(f, 'function_handle'));
parse(p, varargin{:});
opt = p.Results;

results = struct('ok', false, 'stage', 'read', 't', [], 'x', [], 'M', {{}}, ...
    'names', {{}}, 'params', {{}}, 'circuit', [], 'mna', [], ...
    'options', struct('h', [], 'time', [], 'source', ''), ...
    'messages', {{}}, 'error', []);

try
    % ---- 1. read the circuit into a table of text
    [T, source] = readCircuitTable(circuit);
    results.circuit = T;
    results.options.source = source;

    % ---- 2. stamp
    results.stage = 'stamp';
    mna = opt.stamper(T);
    results.mna = mna;
    results.names = mna.names;
    results.params = paramLabels(mna, T);

    % ---- 3. choose h and time if not given, then solve
    results.stage = 'solve';
    [h, time, notes] = chooseTimeStep(mna, T, opt.h, opt.time);
    results.messages = [results.messages, notes];
    [t, x, M, info] = solveCircuit(mna, struct('h', h, 'time', time));
    results.messages = [results.messages, info.messages];
    results.options.h = info.h;
    results.options.time = info.time;
    results.t = t;
    results.x = x;
    results.M = M;
    results.ok = true;
    results.stage = '';
catch ME
    results.error = ME;
    results.messages{end + 1} = sprintf('%s step failed: %s', results.stage, ME.message);
end
end


% ======================================================================

function [T, source] = readCircuitTable(circuit)
% A CSV file or a table in, a table with every column as text out.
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

function labels = paramLabels(mna, T)
% The parameter each M{k} is taken with respect to: "1/R1" for a resistor
% (p = g = 1/R), "C1" for a capacitor (p = C). For an inductor it depends
% on the stamper: stamping/build_mna still uses p = L ("L1"); the workflow
% doc's p = 1/L is used when the stamper sets mna.inductorParam = "1/L".
% showResults relies on these labels to convert to "per 1% change".
inductorReciprocal = isfield(mna, 'inductorParam') && strcmp(mna.inductorParam, '1/L');
labels = cell(1, numel(mna.params));
for k = 1:numel(mna.params)
    d = string(mna.params{k});
    type = upper(T.Type(T.Designator == d));
    if isempty(type), type = ""; end
    if type(1) == "R" || (type(1) == "L" && inductorReciprocal)
        labels{k} = char("1/" + d);
    else
        labels{k} = char(d);
    end
end
end

function [h, time, notes] = chooseTimeStep(mna, T, h, time)
% Defaults: end at 5 of the slowest time constant (or 3 periods of the
% slowest oscillation or SIN source), with about 50 steps per fastest one.
notes = {};
if ~isempty(h) && ~isempty(time)
    return
end
isDynamic = mna.path >= 2;
if ~isDynamic
    % No capacitors or inductors: the answer is the same at every time.
    if isempty(time), time = 1; end
    if isempty(h), h = time/4; end
    notes{end + 1} = 'No capacitors or inductors: DC solution, time axis is not meaningful.';
    return
end

[slow, fast] = timeScales(mna, T);
if isempty(time)
    time = 5*slow;
end
if isempty(h)
    hRaw = fast/50;
    maxSteps = 20000;
    if time/hRaw > maxSteps
        hRaw = time/maxSteps;
        notes{end + 1} = sprintf(['The circuit is stiff (time scales %.3g s to %.3g s); ' ...
            'h was limited to %d steps.'], fast, slow, maxSteps);
    end
    % A power of two times 2^k keeps time/h an exact whole number.
    h = 2^floor(log2(hRaw));
    time = ceil(time/h)*h;
end
notes{end + 1} = sprintf('Automatic step: h = %.4g s, end time = %.4g s.', h, time);
end

function [slow, fast] = timeScales(mna, T)
% Natural time scales from G*x + C*dx/dt = 0 (nonlinear parts linearised
% at x0), plus the periods of any SIN sources.
n = mna.lnth(1);
G = mna.G;
if iscell(mna.dFdx) && ~isempty(mna.dFdx)
    for r = 1:size(mna.dFdx, 1)
        nodes = mna.dFdx{r, 3};
        vH = mna.x0(nodes(1));
        vL = 0;
        if nodes(2) > 0, vL = mna.x0(nodes(2)); end
        G = G + mna.dFdx{r, 1}*mna.dFdx{r, 2}(vH, vL);
    end
end
C = mna.C;
if isscalar(C), C = C*eye(n); end
lam = eig(-full(G), full(C));
lam = lam(isfinite(lam) & abs(lam) > 0);
scales = [];
if ~isempty(lam)
    scales = [1./abs(real(lam(real(lam) ~= 0))); 2*pi./abs(imag(lam(imag(lam) ~= 0)))];
end
freq = str2double(T.Frequency(upper(T.Waveform) == "SIN"));
freq = freq(isfinite(freq) & freq > 0);
scales = [scales(:); 1./freq(:)];
if isempty(scales)
    scales = 1;
end
slow = max(scales);
fast = min(scales);
if any(freq)
    slow = max(slow, 3/min(freq));   % show at least three source periods
end
end
