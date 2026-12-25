function results = runCircuit(circuit, varargin)
%RUNCIRCUIT  Circuit -> solver.build_mna -> Evan's solver -> results.
%
%   results = runCircuit('my_circuit.csv')
%   results = runCircuit(T)                  % a circuit table, e.g. the GUI's Netlist tab
%   results = runCircuit(..., 'h', 1e-4, 'time', 5e-3)
%
%   This is the one pipeline that main, the GUI's Run panel and the tests all
%   call, so they can never disagree about how a circuit is solved.
%
%   Options (name-value):
%     h        time step in s. Default: chosen from the circuit's time constants.
%     time     end time in s (the start is always 0). Default: chosen the same way.
%
%   results fields:
%     ok        true if every step worked
%     stage     the step that failed: 'read', 'stamp' or 'solve' ('' if ok)
%     t         1-by-N times
%     x         n-by-N solution, one row per unknown
%     M         1-by-p cell, M{k} is n-by-N: dx/dp for parameter k
%     names     label of each row of x: v(n1), i(V1), i(L1), ...
%     params    the part each M{k} is for: R1, C1, L1, ... The parameter p is
%               the part's own value (R, C or L), as in the TADsens paper.
%     isDC      true if the circuit has no capacitor or inductor
%     circuit   the circuit table that was solved
%     model     the stamped model from solver.build_mna
%     options   the h and time actually used, and the source of the circuit
%     messages  notes and warnings from every step
%     error     the MException if a step failed, else []

p = inputParser;
p.FunctionName = 'runCircuit';
addParameter(p, 'h', [], @(v) isempty(v) || (isscalar(v) && v > 0));
addParameter(p, 'time', [], @(v) isempty(v) || (isscalar(v) && v > 0));
parse(p, varargin{:});
opt = p.Results;

results = struct('ok', false, 'stage', 'read', 't', [], 'x', [], 'M', {{}}, ...
    'names', {{}}, 'params', {{}}, 'isDC', [], 'circuit', [], 'model', [], ...
    'options', struct('h', [], 'time', [], 'source', ''), ...
    'messages', {{}}, 'error', []);

try
    [T, results.options.source] = readCircuitTable(circuit);
    results.circuit = T;

    results.stage = 'stamp';
    model = solver.build_mna(T);
    results.model = model;
    results.names = reshape(model.names, 1, []);
    results.params = reshape(model.params, 1, []);
    results.isDC = ~model.hasStorage;

    results.stage = 'solve';
    [h, time, results.messages] = chooseTimeStep(model, T, opt.h, opt.time);
    if isempty(results.params)
        results.messages{end + 1} = 'No part has Sensitivity = 1, so there is no dx/dp to show.';
    end
    results.options.h = h;
    results.options.time = time;
    [results.t, results.x, results.M] = solve(model, h, time);
    results.ok = true;
    results.stage = '';
catch ME
    results.error = ME;
    results.messages{end + 1} = sprintf('%s step failed: %s', results.stage, ME.message);
end
end


% ======================================================================

function [t, x, M] = solve(model, h, time)
% build_mna already makes x0 and M0 consistent, so the solver's Section 2
% runs in 'supplied' mode. The solver's printout is captured, not shown.
if exist('run_tadsens_direct', 'file') ~= 2
    root = fileparts(fileparts(mfilename('fullpath')));
    addpath(fullfile(root, '+solver', 'TADsens_Full_Direct_Solver_Explained'));
end
np = numel(model.p);
if np == 0
    model = addDummyParameter(model);   % the solver needs at least one
end
model.h = h;
model.T = time;
opts = struct('section2', struct('initialMode', 'supplied')); %#ok<NASGU>
[~, r] = evalc('run_tadsens_direct(model, opts)');
t = r.t;
x = r.X;
M = cell(1, np);
for k = 1:np
    M{k} = reshape(r.M(:, k, :), size(x));
end
end

function model = addDummyParameter(model)
% Add a parameter that is in no matrix, so its sensitivity is zero.
% The caller leaves it out of the results.
n = model.n;
model.p = 1;
model.M0 = zeros(n, 1);
none = zeros(0, 1);
if strcmp(model.mode, 'matrices')
    C = model.Cmat;  G = model.Gmat;
    model.Cmat = @(p, t) C(none, t);
    model.Gmat = @(p, t) G(none, t);
    model.dCdp = @(p, t) zeros(n);
    model.dGdp = @(p, t) zeros(n);
else
    q = model.q;  f = model.f;  Cx = model.Cx;  G = model.G;
    model.q  = @(x, p, t) q(x, none, t);
    model.f  = @(x, p, t) f(x, none, t);
    model.Cx = @(x, p, t) Cx(x, none, t);
    model.G  = @(x, p, t) G(x, none, t);
    model.Sq = @(x, p, t) zeros(n, 1);
    model.Sf = @(x, p, t) zeros(n, 1);
end
end

function [h, time, notes] = chooseTimeStep(model, T, h, time)
% Defaults: end at 5 of the slowest time constant (or 3 periods of the
% slowest oscillation or SIN source), with about 50 steps per fastest one.
notes = {};
if ~isempty(h) && ~isempty(time)
    return
end
if ~model.hasStorage
    % No capacitors or inductors: the answer is the same at every time.
    if isempty(h) && isempty(time)
        time = 1;
    elseif isempty(time)
        time = 4*h;
    end
    if isempty(h), h = time/4; end
    notes{end + 1} = 'No capacitors or inductors: DC solution, time axis is not meaningful.';
    return
end

[slow, fast] = timeScales(model, T);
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
    h = 2^floor(log2(hRaw));
end
time = ceil(time/h*(1 - eps))*h;   % the solver needs a whole number of steps
notes{end + 1} = sprintf('Automatic step: h = %.4g s, end time = %.4g s.', h, time);
end

function [slow, fast] = timeScales(model, T)
% Natural time scales from G*x + C*dx/dt = 0 (nonlinear parts linearised at
% the starting point), plus the periods of any SIN sources.
if strcmp(model.mode, 'matrices')
    C = model.Cmat(model.p, 0);
    G = model.Gmat(model.p, 0);
else
    C = model.Cx(model.x0, model.p, 0);
    G = model.G(model.x0, model.p, 0);
end
lam = eig(-G, C);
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
