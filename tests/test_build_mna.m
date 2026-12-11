function results = test_build_mna()
%TEST_BUILD_MNA  Check solver.build_mna against Lasha's hand-built testRun.mlx inputs.
%
%   results = test_build_mna()
%
%   Stamping only, no solving. For each of the four testRun circuits
%   (tests/circuits/lasha/lasha_path0-3.csv), solver.build_mna's model for
%   Evan's solver must match the matrices Lasha typed by hand in testRun.mlx
%   (compareModelInputs checks q, f, b, C, G, Sq, Sf and x0). Then the same
%   circuits with parts wired backwards (NodePos = ground) must give the
%   same model. All four circuits use a constant 6 V source. The hand
%   stamps take p = 1/R for resistors; paramScale converts them when
%   build_mna uses p = R.

here = fileparts(mfilename('fullpath'));
tol = 1e-9;
rows = cell(0, 3);

for k = 0:3
    file = fullfile(here, 'circuits', 'lasha', sprintf('lasha_path%d.csv', k));
    ref = lashaReference(k);
    try
        T = readCircuitTable(file);
        model = solver.build_mna(T);
        problems = compareModelInputs(model, ref, tol, paramScale(model, T));
    catch ME
        problems = {['solver.build_mna failed: ' ME.message]};
    end
    if isempty(problems)
        rows(end + 1, :) = {k, "PASS", 'inputs match the hand stamps'}; %#ok<AGROW>
    else
        rows(end + 1, :) = {k, "FAIL", strjoin(problems, '; ')}; %#ok<AGROW>
    end
end

% Same circuits with parts wired backwards (NodePos = ground). The model
% must not change (for NL1 the Expression is flipped to match).
flips = {0, 'R2', '', ''; 3, 'NL1', '-(v.^2)', '-2*v'; 3, 'C1', '', ''};
for f = 1:size(flips, 1)
    k = flips{f, 1};
    csv = fullfile(here, 'circuits', 'lasha', sprintf('lasha_path%d.csv', k));
    T = readtable(csv, setvartype(detectImportOptions(csv, 'FileType', 'text'), 'string'));
    r = find(T.Designator == flips{f, 2});
    [T.NodePos(r), T.NodeNeg(r)] = deal(T.NodeNeg(r), T.NodePos(r));
    if ~isempty(flips{f, 3})
        T.Expression(r) = flips{f, 3};   % current now flows the other way
        T.Derivative(r) = flips{f, 4};
    end
    ref = lashaReference(k);
    try
        T = readCircuitTable(T);
        model = solver.build_mna(T);
    catch ME
        rows(end + 1, :) = {k, "FAIL", sprintf('%s wired backwards: solver.build_mna failed: %s', ...
            flips{f, 2}, ME.message)}; %#ok<AGROW>
        continue
    end
    problems = compareModelInputs(model, ref, tol, paramScale(model, T));
    status = "PASS";
    if ~isempty(problems), status = "FAIL"; end
    rows(end + 1, :) = {k, status, ...
        sprintf('%s wired backwards: %s', flips{f, 2}, ...
        strjoin([{'inputs match'}, problems], '; '))}; %#ok<AGROW>
end

results = cell2table(rows, 'VariableNames', {'Path', 'Status', 'Detail'});
disp(results)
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
