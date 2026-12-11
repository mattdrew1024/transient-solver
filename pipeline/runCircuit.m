function results = runCircuit(circuit, varargin)
%RUNCIRCUIT  Circuit -> solver.build_mna -> solver -> results.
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
%     stamper  function that turns a circuit table into the solver inputs.
%              Default @solver.build_mna (the Integration team's function).
%
%   Which solver runs depends on what the stamper returns:
%     - Evan's model struct (has a 'mode' field, what solver.build_mna returns
%       now): Evan's direct-sensitivity solver, run_tadsens_direct.
%     - Lasha's mna struct (has an 'lnth' field): Lasha's runSolver, called
%       directly with no workarounds.
%
%   results fields (workflow doc, section 4.4):
%     ok        true if every step worked
%     stage     the step that failed: 'read', 'stamp' or 'solve' ('' if ok)
%     solver    'evan' or 'lasha'
%     t         1-by-N times
%     x         n-by-N solution, one row per unknown
%     M         1-by-p cell, M{k} is n-by-N: dx/dp for parameter k
%     names     label of each row of x: v(n1), i(V1), i(L1), ...
%     params    label of each sensitivity parameter: 1/R1, C1, L1, ...
%     circuit   the circuit table that was solved
%     mna       the stamped solver inputs (Evan's model or Lasha's mna)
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

results = struct('ok', false, 'stage', 'read', 'solver', '', 't', [], 'x', [], 'M', {{}}, ...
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
    isEvan = isfield(mna, 'mode');
    if isEvan
        results.solver = 'evan';
    else
        results.solver = 'lasha';
        if ~isfield(mna, 'path')
            mna.path = solverPath(mna);
        end
    end
    results.mna = mna;
    results.names = reshape(cellstr(string(mna.names)), 1, []);
    results.params = paramLabels(mna, T);

    % ---- 3. choose h and time if not given, then solve
    results.stage = 'solve';
    [h, time, notes] = chooseTimeStep(mna, T, opt.h, opt.time);
    results.messages = [results.messages, notes];
    if isEvan
        [t, x, M, notes] = callEvanSolver(mna, h, time);
    else
        [t, x, M, notes] = callRunSolver(mna, h, time);
    end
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
% The parameter each M{k} is taken with respect to, for showResults' "per 1%
% change": "1/R1" when the solver's parameter is 1/R, "R1" when it is R
% itself, "C1" for a capacitor, and "1/L1" or "L1" for an inductor.
%   Lasha's mna: R is 1/R; L is 1/L unless mna.inductorParam = "L".
%   Evan's model (solver.build_mna): read from model.p. A resistor whose
%   parameter equals its CSV value is p = R (Jordan's stamper since Dec 11),
%   otherwise p = 1/R. Inductors are p = L (build_mna's header).
isEvan = isfield(mna, 'mode');
if isfield(mna, 'inductorParam')
    inductorReciprocal = ~strcmp(mna.inductorParam, 'L');
else
    inductorReciprocal = ~isEvan;
end
labels = cell(1, numel(mna.params));
for k = 1:numel(mna.params)
    d = string(mna.params{k});
    row = find(T.Designator == d, 1);
    type = "";
    if ~isempty(row), type = upper(T.Type(row)); end
    reciprocal = false;
    if type == "R"
        reciprocal = true;
        if isEvan && ~isempty(row)
            value = str2double(T.Value(row));
            reciprocal = ~(abs(mna.p(k) - value) <= 1e-9*abs(value));
        end
    elseif type == "L"
        reciprocal = inductorReciprocal;
    end
    if reciprocal
        labels{k} = char("1/" + d);
    else
        labels{k} = char(d);
    end
end
end

function [t, x, M, notes] = callEvanSolver(model, h, time)
% Evan's direct-sensitivity solver (+solver/TADsens_Full_Direct_Solver_Explained):
% construct_dae -> validate_initial_conditions -> Backward Euler for x and M.
% build_mna already makes x0 and M0 consistent, so Section 2 runs in
% 'supplied' mode. Evan's printout is captured, not shown.
notes = {};
if exist('run_tadsens_direct', 'file') ~= 2
    root = fileparts(fileparts(mfilename('fullpath')));
    addpath(fullfile(root, '+solver', 'TADsens_Full_Direct_Solver_Explained'));
end
np = numel(model.p);
if np == 0
    % Evan's solver needs at least one parameter. Add a dummy one that is in
    % no matrix (its sensitivity is zero) and drop it from the results.
    model = addDummyParameter(model);
    notes{end + 1} = 'No part has Sensitivity = 1, so there is no dx/dp to show.';
end
model.h = h;
model.T = time;
opts = struct('section2', struct('initialMode', 'supplied'));
r = [];
evalc('r = run_tadsens_direct(model, opts);');
t = r.t;
x = r.X;
M = cell(1, np);
for k = 1:np
    M{k} = reshape(r.M(:, k, :), size(x, 1), []);
end
end

function model = addDummyParameter(model)
n = model.n;
model.p = 1;
model.M0 = zeros(n, 1);
none = zeros(0, 1);
if strcmp(model.mode, 'matrices')
    C = model.Cmat;  G = model.Gmat;
    model.Cmat = @(p, t) C(none, t);
    model.Gmat = @(p, t) G(none, t);
    model.dCdp = @(p, t) zeros(n, n, 1);
    model.dGdp = @(p, t) zeros(n, n, 1);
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
[C, G] = linearised(mna);
isDynamic = any(C(:) ~= 0);
if ~isDynamic
    % No capacitors or inductors: the answer is the same at every time.
    if isempty(time), time = 1; end
    if isempty(h), h = time/4; end
    notes{end + 1} = 'No capacitors or inductors: DC solution, time axis is not meaningful.';
    return
end

[slow, fast] = timeScales(C, G, T);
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

function [C, G] = linearised(s)
% C and G at the starting point, for either solver's inputs. Nonlinear
% parts are linearised at x0.
if isfield(s, 'mode')                        % Evan's model
    p = s.p;
    if isempty(p), p = zeros(0, 1); end
    if strcmp(s.mode, 'matrices')
        C = s.Cmat(p, 0);  G = s.Gmat(p, 0);
    else
        C = s.Cx(s.x0, p, 0);  G = s.G(s.x0, p, 0);
    end
    C = full(C);  G = full(G);
    return
end
n = s.lnth(1);                               % Lasha's mna
G = s.G;
if iscell(s.dFdx) && ~isempty(s.dFdx)
    for r = 1:size(s.dFdx, 1)
        nodes = s.dFdx{r, 3};
        vH = s.x0(nodes(1));
        vL = 0;
        if nodes(2) > 0, vL = s.x0(nodes(2)); end
        G = G + s.dFdx{r, 1}*s.dFdx{r, 2}(vH, vL);
    end
end
C = s.C;
if isscalar(C), C = C*eye(n); end
C = full(C);  G = full(G);
end

function [slow, fast] = timeScales(C, G, T)
% Natural time scales from G*x + C*dx/dt = 0, plus the periods of any SIN sources.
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
