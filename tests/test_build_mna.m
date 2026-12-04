function results = test_build_mna()
%TEST_BUILD_MNA  Check solver.build_mna against Lasha's hand-built testRun.mlx inputs.
%
%   All four circuits use a constant 6 V source (testRun.mlx uses sin(t) in
%   Paths 0 and 1; the references below swap in the constant source).
%
%   results = test_build_mna()
%
%   For each of the four testRun circuits (Paths 0-3) this
%     1. builds the solver inputs from tests/circuits/lasha/lasha_pathK.csv,
%     2. compares them, entry by entry, with the matrices Lasha typed by
%        hand in testRun.mlx (functions are compared by evaluating them),
%     3. runs runSolver on both sets of inputs and compares x(t) and M(t).
%   Needs runSolver on the path (open transient-solver.prj).

here = fileparts(mfilename('fullpath'));
tol = 1e-9;
h = 0.1;
time = 10;
rows = cell(0, 4);

for k = 0:3
    file = fullfile(here, 'circuits', 'lasha', sprintf('lasha_path%d.csv', k));
    ref = lashaReference(k);
    try
        mna = solver.build_mna(readCircuitTable(file));
    catch ME
        rows(end + 1, :) = {k, "FAIL", NaN, ['solver.build_mna failed: ' ME.message]}; %#ok<AGROW>
        continue
    end
    problems = compareMnaInputs(mna, ref, tol);

    % Run Lasha's solver on his inputs and on ours. evalc hides the
    % debugging output numaricalDerivitive prints.
    before = findall(0, 'Type', 'figure');
    try
        evalc(['[~, ~, xRef, MRef] = runSolver(ref.C, ref.dCxdp, ref.G, ref.dGxdp, ', ...
               'ref.F, ref.dFdx, ref.B, ref.lnth, h, time, ref.path);']);
        evalc(['[~, ~, xOur, MOur] = runSolver(mna.C, mna.dCxdp, mna.G, mna.dGxdp, ', ...
               'mna.F, mna.dFdx, mna.B, mna.lnth, h, time, ref.path);']);
        dx = max(abs(xRef(:) - xOur(:)));
        dM = 0;
        for m = 1:numel(MRef)
            dM = max(dM, max(abs(MRef{m}(:) - MOur{m}(:))));
        end
        if dx > tol, problems{end + 1} = sprintf('x(t) differs by %.3g', dx); end %#ok<AGROW>
        if dM > tol, problems{end + 1} = sprintf('M(t) differs by %.3g', dM); end %#ok<AGROW>
        solved = sprintf('x and M match (max diff %.1e)', max(dx, dM));
    catch ME
        problems{end + 1} = ['runSolver failed: ' ME.message]; %#ok<AGROW>
        solved = 'runSolver failed';
    end
    figsNow = findall(0, 'Type', 'figure');
    close(figsNow(~arrayfun(@(f) any(f == before), figsNow)));

    if isempty(problems)
        status = "PASS";
        detail = solved;
    else
        status = "FAIL";
        detail = strjoin(problems, '; ');
    end
    rows(end + 1, :) = {k, status, pathOf(mna), detail}; %#ok<AGROW>
end

% Same circuits with parts wired backwards (NodePos = ground). This checks
% the node swap build_mna does so assemble() never sees ground first.
flips = {0, 'R2', '', ''; 3, 'NL1', '-(v.^2)', '-2*v'; 3, 'C1', '', ''};
for f = 1:size(flips, 1)
    k = flips{f, 1};
    T = readtable(fullfile(here, 'circuits', 'lasha', sprintf('lasha_path%d.csv', k)), ...
        setvartype(detectImportOptions(fullfile(here, 'circuits', 'lasha', ...
        sprintf('lasha_path%d.csv', k)), 'FileType', 'text'), 'string'));
    r = find(T.Designator == flips{f, 2});
    [T.NodePos(r), T.NodeNeg(r)] = deal(T.NodeNeg(r), T.NodePos(r));
    if ~isempty(flips{f, 3})
        T.Expression(r) = flips{f, 3};   % current now flows the other way
        T.Derivative(r) = flips{f, 4};
    end
    ref = lashaReference(k);
    try
        mna = solver.build_mna(readCircuitTable(T));
    catch ME
        rows(end + 1, :) = {k, "FAIL", NaN, sprintf('%s wired backwards: solver.build_mna failed: %s', ...
            flips{f, 2}, ME.message)}; %#ok<AGROW>
        continue
    end
    problems = compareMnaInputs(mna, ref, tol);
    status = "PASS";
    if ~isempty(problems), status = "FAIL"; end
    rows(end + 1, :) = {k, status, pathOf(mna), ...
        sprintf('%s wired backwards: %s', flips{f, 2}, ...
        strjoin([{'inputs match'}, problems], '; '))}; %#ok<AGROW>
end

results = cell2table(rows, 'VariableNames', {'Path', 'Status', 'PathChosen', 'Detail'});
disp(results)
end


function p = pathOf(mna)
p = NaN;
if isfield(mna, 'path'), p = mna.path; end
end


function ref = lashaReference(k)
% Copied from +solver/solver_LashaVersion/testRun.mlx (active lines only),
% with the source in Paths 0 and 1 changed from sin(t) to a constant 6 V.
switch k
    case 0
        g1 = 5; g2 = 3;
        ref.C = 0; ref.dCxdp = 0; ref.F = 0; ref.dFdx = 0;
        ref.G = [g1, -g1, 1; -g1, g1 + g2, 0; 1, 0, 0];
        ref.dGxdp = {[1; -1; 0], [1, 2]; [0; 1; 0], [2, 0]};
        ref.B = {[0; 0; 1], 6, 0};
        ref.lnth = [3, 2];
        ref.path = 0;
    case 1
        nonLinR_I = @(vH, vL) (vH - vL).^2;
        nonLinR_dIdx = @(vH, vL) 2 .* (vH - vL);
        g = 5;
        ref.C = 0; ref.dCxdp = 0;
        ref.G = [0, 0, 1; 0, g, 0; 1, 0, 0];
        ref.dGxdp = {[0; 1; 0], [2, 0]};
        ref.F = {[1; -1; 0], nonLinR_I, [1, 2]};
        ref.dFdx = {[1, -1, 0; -1, 1, 0; 0, 0, 0], nonLinR_dIdx, [1, 2]};
        ref.B = {[0; 0; 1], 6, 0};
        ref.lnth = [3, 1];
        ref.path = 1;
    case 2
        g = 5; c = 3;
        ref.F = 0; ref.dFdx = 0;
        ref.G = [0, 0, 1; 0, g, 0; 1, 0, 0];
        ref.dGxdp = {[0; 1; 0], [2, 0]; [0; 0; 0], [0, 0]};
        ref.C = [c, -c, 0; -c, c, 0; 0, 0, 0];
        ref.dCxdp = {[0; 0; 0], [0, 0]; [1; -1; 0], [1, 2]};
        ref.B = {[0; 0; 1], 6, 0};
        ref.lnth = [3, 2];
        ref.path = 2;
    case 3
        nonLinR_I = @(vH, vL) (vH - vL).^2;
        nonLinR_dIdx = @(vH, vL) 2 .* (vH - vL);
        g = 5; c = 3;
        ref.C = [0, 0, 0; 0, c, 0; 0, 0, 0];
        ref.dCxdp = {[0; 0; 0], [0, 0]; [0; 1; 0], [2, 0]};
        ref.G = [g, -g, 1; -g, g, 0; 1, 0, 0];
        ref.dGxdp = {[1; -1; 0], [1, 2]; [0; 0; 0], [0, 0]};
        ref.F = {[0; 1; 0], nonLinR_I, [2, 0]};
        ref.dFdx = {[0, 0, 0; 0, 1, 0; 0, 0, 0], nonLinR_dIdx, [2, 0]};
        ref.B = {[0; 0; 1], 6, 0};
        ref.lnth = [3, 2];
        ref.path = 3;
end
end
