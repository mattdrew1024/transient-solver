function results = runCircuit(circuit, varargin)
%RUNCIRCUIT  Circuit -> solver.build_mna -> runSolver -> results.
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
%              Default @solver.build_mna (the Integration team's function).
%
%   The solve step calls Lasha's runSolver directly, with no workarounds:
%   whatever runSolver does (figures, printout, unset last time point, no
%   x0) shows up here and in main('test'), so the tests track the math
%   team's progress. x0 is passed once runSolver takes it as a 12th input.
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
addParameter(p, 'stamper', @solver.build_mna, @(f) isa(f, 'function_handle'));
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
    if ~isfield(mna, 'path')
        mna.path = solverPath(mna);
    end
    results.mna = mna;
    results.names = reshape(cellstr(string(mna.names)), 1, []);
    results.params = paramLabels(mna, T);

    % ---- 3. choose h and time if not given, then solve
    results.stage = 'solve';
    [h, time, notes] = chooseTimeStep(mna, T, opt.h, opt.time);
    results.messages = [results.messages, notes];
    [t, x, M, notes] = callRunSolver(mna, h, time);
    results.messages = [results.messages, notes];
    results.options.h = h;
    results.options.time = time;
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

function labels = paramLabels(mna, T)
% The parameter each M{k} is taken with respect to: "1/R1" for a resistor
% (p = g = 1/R), "C1" for a capacitor (p = C) and "1/L1" for an inductor
% (p = Y = 1/L, the team's rule). A stamper that uses p = L instead can set
% mna.inductorParam = "L". showResults relies on these labels to convert
% to "per 1% change".
inductorReciprocal = ~(isfield(mna, 'inductorParam') && strcmp(mna.inductorParam, 'L'));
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

function [t, x, M, notes] = callRunSolver(mna, h, time)
% Straight call to Lasha's runSolver. x0 is passed once it takes a 12th input.
notes = {};
if nargin('runSolver') >= 12
    [~, ~, x, M, t] = runSolver(mna.C, mna.dCxdp, mna.G, mna.dGxdp, mna.F, ...
        mna.dFdx, mna.B, mna.lnth, h, time, mna.path, mna.x0);
else
    if isfield(mna, 'x0') && any(mna.x0(:) ~= 0)
        notes{end + 1} = ['The circuit has initial conditions, but runSolver has no x0 ' ...
            'input yet, so it starts from x = 0.'];
    end
    [~, ~, x, M, t] = runSolver(mna.C, mna.dCxdp, mna.G, mna.dGxdp, mna.F, ...
        mna.dFdx, mna.B, mna.lnth, h, time, mna.path);
end
end

function path = solverPath(mna)
% runSolver path when the stamper does not set one:
% 0 linear DC, 1 nonlinear DC, 2 linear with C/L, 3 nonlinear with C/L.
hasC = ~(isscalar(mna.C) && mna.C == 0) && any(mna.C(:) ~= 0);
hasNL = iscell(mna.F) && ~isempty(mna.F);
path = 2*hasC + hasNL;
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
