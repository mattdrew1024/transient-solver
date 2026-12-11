function model = build_mna(circuit)
%BUILD_MNA  Circuit CSV -> model struct for Evan's solver (run_tadsens_direct).
%
%   model = solver.build_mna('tests/circuits/known/04_rc_charging.csv');
%   model.h = 1e-5;  model.T = 1e-3;          % set by the caller
%   result = run_tadsens_direct(model, opts);
%
%   Paper form (TADsens eq. 1):  d/dt q(x,p) + f(x,p) + b(t) = 0
%     q = C(p)*x,  f = G(p)*x + F(x),  b(t) = -(source vector)
%   x = [node voltages; V-source currents; L currents]
%   Parameters (rows with Sensitivity = 1, CSV order):
%     R: p = R    C: p = C    L: p = L
%   Linear circuits use mode 'matrices', circuits with NL parts use 'functions'.
%   x0 and M0 are made consistent, so run with section2.initialMode =
%   'supplied'.

    T = readCircuitTable(circuit);
    if ismember('Type', T.Properties.VariableNames)
        T = T(strip(string(T.Type)) ~= "", :);
    end

    n    = height(T);
    des  = col(T, 'Designator', n, true);
    typ  = upper(col(T, 'Type', n, true));
    pos  = nodeName(col(T, 'NodePos', n, true));
    neg  = nodeName(col(T, 'NodeNeg', n, false));
    val  = col(T, 'Value', n, false);
    wave = upper(col(T, 'Waveform', n, false));
    amps = col(T, 'Amplitude', n, false);
    freq = col(T, 'Frequency', n, false);
    phs  = col(T, 'Phase', n, false);
    ic   = col(T, 'IC', n, false);
    sens = col(T, 'Sensitivity', n, false);
    expr = col(T, 'Expression', n, false);
    dexp = col(T, 'Derivative', n, false);

    [u, ~, j] = unique(des);
    dup = u(accumarray(j, 1) > 1);
    if ~isempty(dup)
        error('build_mna:duplicate', 'Designator(s) used twice: %s', strjoin(dup, ', '));
    end
    isIC = (typ == "IC");

    % ---- number the unknowns (ground "0" is not one) ----
    for i = find(~isIC & neg == "")'
        error('build_mna:node', '%s has no NodeNeg.', des(i));
    end
    for i = find(~isIC & pos == neg)'
        error('build_mna:shorted', '%s: both terminals are on node "%s".', des(i), pos(i));
    end
    allNodes = [pos(~isIC); neg(~isIC)];
    nodeNames = naturalSort(unique(allNodes(allNodes ~= "0"), 'stable'));
    nNode = numel(nodeNames);

    curRows = [find(typ == "V"); find(typ == "L")];
    curIdx  = zeros(n, 1);
    curIdx(curRows) = nNode + (1:numel(curRows))';
    nx = nNode + numel(curRows);

    names = cell(nx, 1);
    for k = 1:nNode, names{k} = sprintf('v(%s)', nodeNames(k)); end
    for i = curRows', names{curIdx(i)} = sprintf('i(%s)', des(i)); end

    H = zeros(n, 1);  L = zeros(n, 1);        % row of each terminal, 0 = ground
    for i = 1:n
        H(i) = idxOf(pos(i), nodeNames, des(i));
        if ~isIC(i), L(i) = idxOf(neg(i), nodeNames, des(i)); end
    end

    % ---- sensitivity parameters ----
    par = zeros(n, 1);                         % par(i) = parameter number of part i
    for i = 1:n
        if sens(i) ~= "" && numReq(sens(i), des(i), 'Sensitivity') == 1
            if ~ismember(typ(i), ["R" "C" "L"])
                error('build_mna:param', '%s: Sensitivity = 1 is only for R, C or L parts.', des(i));
            end
            par(i) = max(par) + 1;
        end
    end
    np = max([par; 0]);
    if np == 0
        error('build_mna:noParams', ...
            'Evan''s solver needs at least one part with Sensitivity = 1.');
    end

    % ---- stamp ----
    % Parts that are parameters go into dG/dC as unit stamps (value 1), so
    % G(p) = G0 + sum_j p(j)*dG(:,:,j); the rest go straight into G0/C0.
    G0 = zeros(nx);  C0 = zeros(nx);
    dG = zeros(nx, nx, np);  dC = zeros(nx, nx, np);
    pv = zeros(np, 1);
    isR = false(np, 1);                        % R parameters enter G as 1/R
    Bc = zeros(nx, 1);                         % constant sources
    tvS = zeros(nx, 0);  tvF = {};             % time-varying sources
    nlS = zeros(nx, 0);  nlF = {};  nlD = {};  % NL parts
    hasC = false;
    for i = 1:n
        sv = zeros(nx, 1);                     % +1 at H, -1 at L
        if H(i) > 0, sv(H(i)) = 1; end
        if ~isIC(i) && L(i) > 0, sv(L(i)) = -1; end
        switch typ(i)
            case "R"
                R = numReq(val(i), des(i), 'Value');
                if R == 0, error('build_mna:zeroR', '%s has R = 0.', des(i)); end
                [G0, dG, pv] = place(G0, dG, pv, par(i), sv*sv.', 1/R);
                if par(i), pv(par(i)) = R;  isR(par(i)) = true; end
            case "C"
                [C0, dC, pv] = place(C0, dC, pv, par(i), sv*sv.', numReq(val(i), des(i), 'Value'));
                hasC = true;
            case "L"
                % row k: v(H) - v(L) - L*di/dt = 0  (MNA notes eq. 1.37)
                Lh = numReq(val(i), des(i), 'Value');
                if Lh == 0, error('build_mna:zeroL', '%s has L = 0.', des(i)); end
                k = curIdx(i);
                G0(:, k) = G0(:, k) + sv;
                G0(k, :) = G0(k, :) + sv.';
                E = zeros(nx);  E(k, k) = -1;
                [C0, dC, pv] = place(C0, dC, pv, par(i), E, Lh);
                hasC = true;
            case "V"
                k = curIdx(i);
                G0(:, k) = G0(:, k) + sv;
                G0(k, :) = G0(k, :) + sv.';
                e = zeros(nx, 1);  e(k) = 1;
                [Bc, tvS, tvF] = addSource(Bc, tvS, tvF, e, sourceValue(i, des, val, wave, amps, freq, phs));
            case "I"
                % current flows NodeNeg -> NodePos through the source
                [Bc, tvS, tvF] = addSource(Bc, tvS, tvF, sv, sourceValue(i, des, val, wave, amps, freq, phs));
            case "NL"
                % I = f(v) from NodePos to NodeNeg, v = v(H) - v(L) = sv'*x
                [f, df] = nonlinearFunctions(i, des, expr, dexp);
                nlS(:, end+1) = sv;  nlF{end+1} = f;  nlD{end+1} = df; %#ok<AGROW>
            case "IC"
            otherwise
                error('build_mna:type', '%s: unknown Type "%s". Use R, C, L, V, I, NL or IC.', ...
                    des(i), typ(i));
        end
    end

    % ---- initial values (IC rows override part ICs) ----..
    x0 = zeros(nx, 1);
    for i = 1:n
        if ic(i) == "", continue, end
        switch typ(i)
            case "C"
                v0 = numReq(ic(i), des(i), 'IC');
                if L(i) == 0 && H(i) > 0
                    x0(H(i)) = v0;
                elseif H(i) == 0 && L(i) > 0
                    x0(L(i)) = -v0;
                else
                    error('build_mna:ic', ...
                        '%s: IC on a capacitor needs one terminal on ground (use IC rows instead).', des(i));
                end
            case "L"
                x0(curIdx(i)) = numReq(ic(i), des(i), 'IC');
        end
    end
    for i = find(isIC)'
        if H(i) == 0, error('build_mna:ic', '%s: IC row on ground makes no sense.', des(i)); end
        x0(H(i)) = numReq(val(i), des(i), 'Value');
    end

    % ---- pack for construct_dae ----
    Gmat = @(p, t) G0 + stackSum(dG, gWeights(p, isR));
    dGdp = @(p, t) dG .* reshape(gSlopes(p, isR), 1, 1, []);   % d(1/R)/dR = -1/R^2
    Cmat = @(p, t) C0 + stackSum(dC, p);
    model.n  = nx;
    model.p  = pv;
    model.x0 = x0;
    model.b  = @(t) -(Bc + srcSum(tvS, tvF, t));
    if isempty(nlF)
        model.mode = 'matrices';
        model.Cmat = Cmat;
        model.Gmat = Gmat;
        model.dCdp = @(p, t) dC;
        model.dGdp = dGdp;
    else
        model.mode = 'functions';
        model.q  = @(x, p, t) Cmat(p, t)*x;
        model.f  = @(x, p, t) Gmat(p, t)*x + nlCurrent(nlS, nlF, x);
        model.Cx = @(x, p, t) Cmat(p, t);
        model.G  = @(x, p, t) Gmat(p, t) + nlJacobian(nlS, nlD, x);
        model.Sq = @(x, p, t) stackTimes(dC, x);
        model.Sf = @(x, p, t) stackTimes(dGdp(p, t), x);
    end
    % Evan's Section 2 needs a consistent start: keep the storage part of x0
    % and solve the algebraic rows for the rest (and for M0 = dx0/dp).
    fx = @(x) Gmat(pv, 0)*x + nlCurrent(nlS, nlF, x) + model.b(0);
    Jx = @(x) Gmat(pv, 0) + nlJacobian(nlS, nlD, x);
    [model.x0, model.M0] = consistentStart(Cmat(pv, 0), fx, Jx, ...
        @(x) stackTimes(dGdp(pv, 0), x), x0, np);
    model.hasStorage = hasC;
    model.names  = names;
    model.nodes  = cellstr(nodeNames(:));
    model.params = cellstr(des(par > 0));
end

% ======================= local helpers =======================

function [A, D, pv] = place(A, D, pv, j, stamp, value)
%PLACE  Fixed part: add value*stamp to A. Parameter j: unit stamp in D(:,:,j).
    if j > 0
        D(:, :, j) = D(:, :, j) + stamp;
        pv(j) = value;
    else
        A = A + value*stamp;
    end
end

function [x, M0] = consistentStart(C, fx, Jx, Sf, x, np)
%CONSISTENTSTART  Newton on the rows with no d/dt (W'*f = 0), moving x only
%   in null(C), so capacitor voltages and inductor currents keep their ICs.
    Z = null(C);  W = null(C.');
    M0 = zeros(numel(x), np);
    if isempty(Z), return, end
    for it = 1:100
        r = W.'*fx(x);
        if norm(r, inf) <= 1e-12*max(1, norm(x, inf)), break, end
        x = x - Z*((W.'*Jx(x)*Z) \ r);
    end
    if norm(W.'*fx(x), inf) > 1e-9*max(1, norm(x, inf))
        error('build_mna:start', 'Could not find a consistent starting point at t = 0.');
    end
    M0 = -Z*((W.'*Jx(x)*Z) \ (W.'*Sf(x)));
end

function w = gWeights(p, isR)
%GWEIGHTS  Multiplier of each unit stamp in G: 1/R for resistors, p otherwise.
    w = p(:);  w(isR) = 1 ./ w(isR);
end

function s = gSlopes(p, isR)
    s = ones(numel(p), 1);  s(isR) = -1 ./ p(isR).^2;
end

function A = stackSum(D, p)
    A = reshape(reshape(D, [], size(D, 3))*p(:), size(D, 1), size(D, 2));
end

function S = stackTimes(D, x)
%STACKTIMES  S(:,j) = D(:,:,j)*x.
    S = zeros(size(D, 1), size(D, 3));
    for j = 1:size(D, 3), S(:, j) = D(:, :, j)*x; end
end

function [Bc, tvS, tvF] = addSource(Bc, tvS, tvF, sv, v)
    if isa(v, 'function_handle')
        tvS(:, end+1) = sv;  tvF{end+1} = v;
    else
        Bc = Bc + v*sv;
    end
end

function s = srcSum(tvS, tvF, t)
    s = zeros(size(tvS, 1), 1);
    for k = 1:numel(tvF), s = s + tvF{k}(t)*tvS(:, k); end
end

function F = nlCurrent(S, fs, x)
    F = zeros(size(S, 1), 1);
    for k = 1:numel(fs), F = F + fs{k}(S(:, k).'*x)*S(:, k); end
end

function J = nlJacobian(S, ds, x)
    J = zeros(size(S, 1));
    for k = 1:numel(ds), J = J + ds{k}(S(:, k).'*x)*(S(:, k)*S(:, k).'); end
end

function s = col(T, name, n, required)
%COL  Column of T as strings; blank or missing cells become "".
    if ~ismember(name, T.Properties.VariableNames)
        if required
            error('build_mna:columns', 'Circuit table has no column "%s".', name);
        end
        s = strings(n, 1);
        return
    end
    s = string(T.(name));
    s(ismissing(s)) = "";
    s = strip(s);
end

function s = nodeName(s)
%NODENAME  0, gnd and ground all mean ground ("0").
    s(lower(s) == "gnd" | lower(s) == "ground") = "0";
end

function i = idxOf(name, nodeNames, des)
    if name == "0", i = 0; return, end
    i = find(nodeNames == name, 1);
    if isempty(i), error('build_mna:node', '%s: unknown node "%s".', des, name); end
end

function v = numReq(s, des, what)
%NUMREQ  Number from text; also accepts fractions like 1/3.
    v = str2double(s);
    if isnan(v)
        t = regexp(char(s), '^\s*([-+0-9.eE]+)\s*/\s*([-+0-9.eE]+)\s*$', 'tokens', 'once');
        if ~isempty(t), v = str2double(t{1}) / str2double(t{2}); end
    end
    if isnan(v)
        error('build_mna:notNumber', '%s: %s ("%s") is not a number.', des, what, s);
    end
end

function v = numOr(s, des, what, default)
    if s == "", v = default; else, v = numReq(s, des, what); end
end

function v = sourceValue(i, des, val, wave, amps, freq, phs)
%SOURCEVALUE  DC number, or @(t) for a SIN source.
    dc = numOr(val(i), des(i), 'Value', 0);
    if wave(i) == "" || wave(i) == "DC"
        v = dc;
    elseif wave(i) == "SIN" || wave(i) == "SINE"
        amp = numReq(amps(i), des(i), 'Amplitude');
        f   = numReq(freq(i), des(i), 'Frequency');
        ph  = numOr(phs(i), des(i), 'Phase', 0);
        v = @(t) dc + amp*sin(2*pi*f*t + ph);
    else
        error('build_mna:waveform', '%s: unknown Waveform "%s".', des(i), wave(i));
    end
end

function [f, df] = nonlinearFunctions(i, des, expr, dexp)
%NONLINEARFUNCTIONS  I(v) and dI/dv from the Expression/Derivative columns.
    if expr(i) == ""
        error('build_mna:expression', ...
            '%s: NL parts need an Expression for I in terms of v, e.g. v.^2.', des(i));
    end
    f = str2func(char("@(v) " + expr(i)));
    if dexp(i) == ""
        warning('build_mna:numericDerivative', ...
            '%s: no Derivative given, using a central difference.', des(i));
        df = @(v) (f(v + 1e-6) - f(v - 1e-6)) / 2e-6;
    else
        df = str2func(char("@(v) " + dexp(i)));
    end
end

function s = naturalSort(s)
%NATURALSORT  n1, n2, ..., n10 (not n1, n10, n2).
    if isempty(s), return, end
    tok = regexp(cellstr(s), '^(\D*)(\d+)$', 'tokens', 'once');
    if all(~cellfun(@isempty, tok))
        pre = cellfun(@(t) t{1}, tok, 'UniformOutput', false);
        num = cellfun(@(t) str2double(t{2}), tok);
        [~, order] = sortrows(table(pre(:), num(:)));
        s = s(order);
    else
        s = sort(s);
    end
end