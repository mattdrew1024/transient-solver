function problems = compareModelInputs(model, ref, tol, scale)
%COMPAREMODELINPUTS  Compare solver.build_mna's model with a hand-stamped circuit.
%
%   problems = compareModelInputs(model, ref, tol, scale)
%
%   The hand stamps (ref) are written as   C*dx/dt + G*x + F(x) = B(t),
%   the solver's model as                  d/dt q(x,p) + f(x,p) + b(t) = 0.
%   Both are evaluated at a few states and times, and must agree on
%   q = C*x, f = G*x + F(x), b = -B, their derivatives and the initial state.
%   scale comes from paramScale. problems is empty when everything matches.

problems = {};
n = ref.lnth(1);
np = ref.lnth(2);
if model.n ~= n || numel(model.p) ~= np
    problems = {sprintf('%d unknowns and %d parameters, expected %d and %d', ...
        model.n, numel(model.p), n, np)};
    return
end
if isfield(ref, 'names') && ~isempty(ref.names) && ~isequal(model.names(:), ref.names(:))
    problems{end + 1} = ['names are ' strjoin(model.names(:)', ', ')];
end

C = ref.C .* ones(n);                       % ref may use 0 for "no C"
p = model.p;
for x = [zeros(n, 1), 0.3*(1:n)', 0.5*cos(1:n)']
    [F, dF] = nonlinearPart(ref, x);
    [Sq, Sf] = parameterPart(ref, x, scale);
    if strcmp(model.mode, 'matrices')
        ours = {model.Cmat(p, 0)*x, model.Gmat(p, 0)*x, model.Cmat(p, 0), model.Gmat(p, 0), ...
            timesEach(model.dCdp(p, 0), x, np), timesEach(model.dGdp(p, 0), x, np)};
    else
        ours = {model.q(x, p, 0), model.f(x, p, 0), model.Cx(x, p, 0), model.G(x, p, 0), ...
            model.Sq(x, p, 0), model.Sf(x, p, 0)};
    end
    theirs = {C*x, ref.G*x + F, C, ref.G + dF, Sq, Sf};
    what = {'q', 'f', 'C = dq/dx', 'G = df/dx', 'dq/dp', 'df/dp'};
    for k = 1:numel(what)
        check(ours{k}, theirs{k}, what{k});
    end
end
for t = [0, 0.37, 2.1, 9.9]
    check(model.b(t), -sourceVector(ref, t), 'source vector b');
end

% The stamper completes x0 so the algebraic equations hold at t = 0. The
% part the hand reference fixes is the stored charge and flux, C*x0.
x0 = zeros(n, 1);
if isfield(ref, 'x0') && ~isempty(ref.x0), x0 = ref.x0; end
check(C*model.x0, C*x0, 'initial state');
problems = unique(problems, 'stable');

    function check(a, b, name)
        if ~isequal(size(a), size(b)) || any(abs(a(:) - b(:)) > tol*max(1, abs(b(:))))
            problems{end + 1} = [name ' differs'];
        end
    end
end


function [F, dF] = nonlinearPart(ref, x)
F = zeros(numel(x), 1);
dF = zeros(numel(x));
if ~iscell(ref.F), return, end
for r = 1:size(ref.F, 1)
    [vH, vL] = nodeVoltages(x, ref.F{r, 3});
    F = F + ref.F{r, 1}*ref.F{r, 2}(vH, vL);
    dF = dF + ref.dFdx{r, 1}*ref.dFdx{r, 2}(vH, vL);
end
end

function [Sq, Sf] = parameterPart(ref, x, scale)
Sq = zeros(numel(x), numel(scale));
Sf = Sq;
for k = 1:numel(scale)
    Sq(:, k) = scale(k)*stampTimes(ref.dCxdp, k, x);
    Sf(:, k) = scale(k)*stampTimes(ref.dGxdp, k, x);
end
end

function s = stampTimes(rows, k, x)
s = zeros(numel(x), 1);
if ~iscell(rows), return, end               % 0 means "no parameter in here"
[vH, vL] = nodeVoltages(x, rows{k, 2});
s = rows{k, 1}*(vH - vL);
end

function [vH, vL] = nodeVoltages(x, nodes)
v = [0; x];                                 % node 0 is ground
vH = v(nodes(1) + 1);
vL = v(nodes(2) + 1);
end

function B = sourceVector(ref, t)
B = zeros(ref.lnth(1), 1);
for r = 1:size(ref.B, 1)
    value = ref.B{r, 2};
    if ref.B{r, 3}, value = value(t); end
    B = B + ref.B{r, 1}*value;
end
end

function S = timesEach(D, x, np)
S = zeros(numel(x), np);
for k = 1:np
    S(:, k) = D(:, :, k)*x;
end
end
