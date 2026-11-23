function mna = build_mna(circuit)
%BUILD_MNA  Stamp a circuit netlist into the inputs of runSolver.
%
%   mna = build_mna('circuit.csv')   % file in the circuit CSV format
%   mna = build_mna(T)               % or a table with the same columns
%
%   Reads one circuit (the one-CSV format in README.md), numbers the
%   unknowns, and stamps every part into the matrices and cell arrays that
%   Lasha's runSolver takes, in exactly the layout testRun.mlx uses:
%
%     [xPlot, MPlot, x, M, t] = runSolver(mna.C, mna.dCxdp, mna.G, mna.dGxdp, ...
%         mna.F, mna.dFdx, mna.B, mna.lnth, h, time, mna.path);
%
%   mna fields:
%     G, C          n-by-n MNA matrices
%     B             one row per independent source: {stamp, value or @(t), isFunction}
%     F, dFdx       one row per nonlinear part: {stamp, @(vH,vL), [H L]}
%     dGxdp, dCxdp  one row per sensitivity parameter: {stamp, [H L]}
%     lnth          [n, number of parameters]
%     path          0..3, which runSolver path this circuit needs
%     x0            n-by-1 initial state (zeros unless IC values are given)
%     names         1-by-n labels for the rows of x: v(n1), ..., i(V1), i(L1)
%     nodes         node names in the order they are numbered
%     params        designators of the sensitivity parameters, in order
%                   (resistor parameters are the conductance g = 1/R)
%
%   Conventions (all agree with testRun.mlx):
%     x = [node voltages; voltage-source currents; inductor currents]
%     Node indices in [H L] pairs are rows of x; 0 means ground. The first
%     index is never 0, because assemble() returns zero for such rows.

T = readCircuit(circuit);
n0 = height(T);
type = upper(strtrim(T.Type));

% ------------------------------------------------------------ numbering
isIC = type == "IC";
nodeLabels = [T.NodePos(~isIC); T.NodeNeg(~isIC); T.NodePos(isIC)];
nodeLabels = nodeLabels(nodeLabels ~= "" & ~isGround(nodeLabels));
nodes = naturalSort(unique(nodeLabels));
nNodes = numel(nodes);

hasBranch = type == "V" | type == "L";
branchRows = find(hasBranch);
n = nNodes + numel(branchRows);
branchIndex = zeros(n0, 1);
branchIndex(branchRows) = nNodes + (1:numel(branchRows));

names = cell(1, n);
for k = 1:nNodes
    names{k} = sprintf('v(%s)', nodes(k));
end
for k = 1:numel(branchRows)
    names{nNodes + k} = sprintf('i(%s)', T.Designator(branchRows(k)));
end

% ------------------------------------------------------------ stamping
G = zeros(n);
C = zeros(n);
B = cell(0, 3);
F = cell(0, 3);
dFdx = cell(0, 3);
dGxdp = cell(0, 2);
dCxdp = cell(0, 2);
params = strings(1, 0);
x0 = zeros(n, 1);
icRows = [];

for r = 1:n0
    name = T.Designator(r);
    switch type(r)
        case "R"
            [h, l] = twoNodes(r);
            R = needPositive(r, 'Value', 'resistance');
            G = stamp2(G, h, l, 1 / R);
            if wantsSensitivity(r)
                [a, b] = orient(h, l);
                [dGxdp, dCxdp, params] = addParam(dGxdp, dCxdp, params, name, ...
                    'G', pairStamp(a, b), [a, b]);
            end

        case "C"
            [h, l] = twoNodes(r);
            c = needPositive(r, 'Value', 'capacitance');
            C = stamp2(C, h, l, c);
            if wantsSensitivity(r)
                [a, b] = orient(h, l);
                [dGxdp, dCxdp, params] = addParam(dGxdp, dCxdp, params, name, ...
                    'C', pairStamp(a, b), [a, b]);
            end
            if ~isnan(num(r, 'IC')), icRows(end + 1) = r; end %#ok<AGROW>

        case "L"
            % Inductor current is an extra unknown m (MNA notes, section 1.9):
            %   row m:  v(H) - v(L) - L di/dt = 0
            [h, l] = twoNodes(r);
            Lval = needPositive(r, 'Value', 'inductance');
            m = branchIndex(r);
            G = stampBranch(G, h, l, m);
            C(m, m) = C(m, m) - Lval;
            if wantsSensitivity(r)
                s = zeros(n, 1);  s(m) = -1;
                [dGxdp, dCxdp, params] = addParam(dGxdp, dCxdp, params, name, ...
                    'C', s, [m, 0]);
            end
            if ~isnan(num(r, 'IC')), icRows(end + 1) = r; end %#ok<AGROW>

        case "V"
            [h, l] = twoNodes(r);
            m = branchIndex(r);
            G = stampBranch(G, h, l, m);
            s = zeros(n, 1);  s(m) = 1;
            [val, isFun] = sourceValue(r);
            B(end + 1, :) = {s, val, isFun};
            noSensitivity(r);

        case "I"
            % Current flows through the source from NodeNeg to NodePos,
            % so it is injected into NodePos.
            [h, l] = twoNodes(r);
            [val, isFun] = sourceValue(r);
            B(end + 1, :) = {pairStamp(h, l), val, isFun};
            noSensitivity(r);

        case "NL"
            % Nonlinear two-terminal part: current I = f(v) flows from
            % NodePos to NodeNeg through the part, v = v(NodePos) - v(NodeNeg).
            [h, l] = twoNodes(r);
            [f, df] = nonlinearFunctions(r);
            if h ~= 0
                s = pairStamp(h, l);
                I  = @(vH, vL) f(vH - vL);
                dI = @(vH, vL) df(vH - vL);
                nodePair = [h, l];
            else
                % NodePos is ground, and assemble() needs a non-ground node
                % first. Describe the same part turned around: from NodeNeg
                % to ground it carries I'(v) = -f(-v), with dI'/dv = f'(-v).
                s = pairStamp(l, 0);
                I  = @(vH, vL) -f(vL - vH);
                dI = @(vH, vL) df(vL - vH);
                nodePair = [l, 0];
            end
            F(end + 1, :) = {s, I, nodePair};
            dFdx(end + 1, :) = {s * s.', dI, nodePair};
            noSensitivity(r);

        case "IC"
            icRows(end + 1) = r; %#ok<AGROW>

        case ""
            % blank row: ignore

        otherwise
            error('build_mna:unknownType', ...
                'Row %d (%s): unknown Type "%s". Use R, C, L, V, I, NL or IC.', ...
                r, name, type(r));
    end
end

% ------------------------------------------------------------ initial state
% Part ICs first, then IC rows, so a node voltage given directly wins.
icRows = [icRows(type(icRows) ~= "IC"), icRows(type(icRows) == "IC")];
for r = icRows
    v = num(r, ternary(type(r) == "IC", 'Value', 'IC'));
    switch type(r)
        case "IC"
            k = nodeIndex(T.NodePos(r), r);
            if k == 0
                error('build_mna:icGround', 'Row %d (%s): ground is always 0 V.', r, T.Designator(r));
            end
            x0(k) = v;
        case "C"
            [h, l] = twoNodes(r);
            if l == 0
                x0(h) = v;
            elseif h == 0
                x0(l) = -v;
            else
                error('build_mna:icFloating', ...
                    ['Row %d (%s): an initial voltage on a capacitor between two ', ...
                     'non-ground nodes is ambiguous. Give the node voltages with IC rows instead.'], ...
                    r, T.Designator(r));
            end
        case "L"
            x0(branchIndex(r)) = v;
    end
end

% ------------------------------------------------------------ output
mna.G = G;
mna.C = C;
mna.B = B;
mna.F = F;
mna.dFdx = dFdx;
mna.dGxdp = dGxdp;
mna.dCxdp = dCxdp;
mna.lnth = [n, numel(params)];
mna.path = 2 * any(C(:) ~= 0) + ~isempty(F);
mna.x0 = x0;
mna.names = names;
mna.nodes = cellstr(nodes(:).');
mna.params = cellstr(params);

% ================================================================ helpers
% (nested so they can see T, n and the node list)

    function [h, l] = twoNodes(r)
        if T.NodePos(r) == "" || T.NodeNeg(r) == ""
            error('build_mna:missingNode', 'Row %d (%s): NodePos and NodeNeg are both required.', ...
                r, T.Designator(r));
        end
        h = nodeIndex(T.NodePos(r), r);
        l = nodeIndex(T.NodeNeg(r), r);
        if h == l
            error('build_mna:shorted', 'Row %d (%s): both terminals are on the same node.', ...
                r, T.Designator(r));
        end
    end

    function k = nodeIndex(label, r)
        if isGround(label)
            k = 0;
            return
        end
        k = find(nodes == label, 1);
        if isempty(k)
            error('build_mna:unknownNode', 'Row %d: node "%s" is not connected to any part.', r, label);
        end
    end

    function s = pairStamp(h, l)
        s = zeros(n, 1);
        if h, s(h) = s(h) + 1; end
        if l, s(l) = s(l) - 1; end
    end

    function v = num(r, column)
        v = str2double(T.(column)(r));
    end

    function v = needPositive(r, column, what)
        v = num(r, column);
        if ~(isfinite(v) && v > 0)
            error('build_mna:badValue', 'Row %d (%s): %s must be a positive number, got "%s".', ...
                r, T.Designator(r), what, T.(column)(r));
        end
    end

    function tf = wantsSensitivity(r)
        sv = num(r, 'Sensitivity');
        tf = ~isnan(sv) && sv ~= 0;
    end

    function noSensitivity(r)
        if wantsSensitivity(r)
            error('build_mna:sensitivity', ...
                'Row %d (%s): sensitivity is only supported for R, C and L.', r, T.Designator(r));
        end
    end

    function [val, isFun] = sourceValue(r)
        wave = upper(strtrim(T.Waveform(r)));
        dc = num(r, 'Value');       if isnan(dc), dc = 0; end
        amp = num(r, 'Amplitude');  if isnan(amp), amp = 0; end
        if wave == ""
            wave = ternary(amp ~= 0, "SIN", "DC");
        end
        switch wave
            case "DC"
                val = dc;
                isFun = 0;
            case "SIN"
                freq = num(r, 'Frequency');
                ph = num(r, 'Phase');  if isnan(ph), ph = 0; end
                if ~(isfinite(freq) && freq >= 0)
                    error('build_mna:badValue', 'Row %d (%s): SIN needs a Frequency in Hz.', ...
                        r, T.Designator(r));
                end
                val = @(t) dc + amp * sin(2 * pi * freq * t + ph);
                isFun = 1;
            otherwise
                error('build_mna:badWaveform', 'Row %d (%s): Waveform must be DC or SIN, got "%s".', ...
                    r, T.Designator(r), wave);
        end
    end

    function [f, df] = nonlinearFunctions(r)
        expr = strtrim(T.Expression(r));
        if expr == ""
            error('build_mna:missingExpression', ...
                'Row %d (%s): NL parts need an Expression for I in terms of v, e.g. v.^2.', ...
                r, T.Designator(r));
        end
        f = str2func(char("@(v) " + expr));
        dexpr = strtrim(T.Derivative(r));
        if dexpr == ""
            warning('build_mna:numericDerivative', ...
                'Row %d (%s): no Derivative given, using a central difference.', r, T.Designator(r));
            df = @(v) (f(v + 1e-6) - f(v - 1e-6)) / 2e-6;
        else
            df = str2func(char("@(v) " + dexpr));
        end
    end

end

% ==================================================================== local

function T = readCircuit(circuit)
if istable(circuit)
    T = circuit;
elseif ischar(circuit) || isstring(circuit)
    file = char(circuit);
    if ~isfile(file)
        error('build_mna:noFile', 'Circuit file not found: %s', file);
    end
    opts = detectImportOptions(file, 'FileType', 'text', 'Delimiter', ',');
    opts = setvartype(opts, 'string');   % read everything as text: no type guessing
    T = readtable(file, opts);
else
    error('build_mna:badInput', 'Give a CSV file name or a table.');
end

required = ["Designator", "Type", "NodePos", "NodeNeg", "Value"];
optional = ["Waveform", "Amplitude", "Frequency", "Phase", "IC", "Sensitivity", ...
            "Expression", "Derivative"];
missing = required(~ismember(required, string(T.Properties.VariableNames)));
if ~isempty(missing)
    error('build_mna:missingColumn', 'Circuit is missing column(s): %s', strjoin(missing, ', '));
end
for v = [required, optional]
    if ~ismember(v, string(T.Properties.VariableNames))
        T.(v) = repmat("", height(T), 1);
    end
    col = string(T.(v));
    col(ismissing(col)) = "";
    T.(v) = strtrim(col);
end
T = T(~all(T{:, cellstr([required, optional])} == "", 2), :);   % drop blank lines

d = T.Designator(T.Designator ~= "");
[u, ~, j] = unique(d);
dup = u(accumarray(j, 1) > 1);
if ~isempty(dup)
    error('build_mna:duplicate', 'Designator(s) used twice: %s', strjoin(dup, ', '));
end
end

function tf = isGround(label)
tf = ismember(lower(strtrim(string(label))), ["0", "gnd", "ground"]);
end

function A = stamp2(A, h, l, v)
if h, A(h, h) = A(h, h) + v; end
if l, A(l, l) = A(l, l) + v; end
if h && l
    A(h, l) = A(h, l) - v;
    A(l, h) = A(l, h) - v;
end
end

function A = stampBranch(A, h, l, m)
% Branch-current stamp (voltage source or inductor) between nodes h and l.
if h, A(h, m) = A(h, m) + 1;  A(m, h) = A(m, h) + 1; end
if l, A(l, m) = A(l, m) - 1;  A(m, l) = A(m, l) - 1; end
end

function [a, b] = orient(h, l)
% Node order for a dGxdp/dCxdp row. assemble() returns zero when the first
% node is ground, so put the non-ground node first. R and C stamps are
% symmetric, so swapping both the stamp and the pair changes nothing else.
if h ~= 0
    a = h;  b = l;
else
    a = l;  b = 0;
end
end

function [dG, dC, params] = addParam(dG, dC, params, name, which, s, nodePair)
z = {zeros(size(s)), [0, 0]};
if which == 'G'
    dG(end + 1, :) = {s, nodePair};
    dC(end + 1, :) = z;
else
    dG(end + 1, :) = z;
    dC(end + 1, :) = {s, nodePair};
end
params(end + 1) = name;
end

function out = naturalSort(labels)
% n1, n2, n10 rather than n1, n10, n2.
labels = string(labels(:));
key = strings(size(labels));
for k = 1:numel(labels)
    tok = regexp(labels(k), '^(.*?)(\d+)$', 'tokens', 'once');
    if isempty(tok)
        key(k) = labels(k) + "|" + sprintf('%015d', 0);
    else
        key(k) = tok(1) + "|" + sprintf('%015d', str2double(tok(2)));
    end
end
[~, idx] = sort(key);
out = labels(idx);
end

function out = ternary(cond, a, b)
if cond
    out = a;
else
    out = b;
end
end
