function results = runSimulationLogicTests()
%RUNSIMULATIONLOGICTESTS  Tests for suggestSolverPath, solveCircuit and plotSimulation.
%
%   results = runSimulationLogicTests()
%
%   Category A  GUI/solver contract and input rules (mock backend, no solver needed)
%   Category B  GUI logic against a MOCK backend (runs anywhere, no solver needed)
%   Category C  the real backend (solver.build_mna + runSolver). Each test is
%               SKIPPED, not passed, when the backend is not available (for
%               example while +solver/build_mna.m is still the placeholder on main).
%
%   The mock exists only in this file. It is passed to solveCircuit as an
%   explicit argument, is flagged isMock, and is never used by the app.
%   A PASS in categories A and B says nothing about the solver's numbers.

guiFolder = fileparts(fileparts(mfilename('fullpath')));
root = fileparts(guiFolder);
addpath(guiFolder);
if isempty(which('runSolver')) && isfolder(fullfile(root, '+solver', 'solver_LashaVersion'))
    addpath(fullfile(root, '+solver', 'solver_LashaVersion'));
end
if isempty(which('solver.build_mna')) && isfolder(fullfile(root, '+solver'))
    addpath(root);
end

cases = {
    'A', 'path recommendation',                  @testPaths
    'A', 'old column names are rejected',        @testOldColumns
    'A', 'bad time step / stop time',            @testBadTimes
    'A', 'non-integer step ratio',               @testBadRatio
    'A', 'too many samples',                     @testTooMany
    'A', 'unconnected node',                     @testUnconnected
    'A', 'invalid Sensitivity values',           @testBadSensitivity
    'A', 'nonlinear parts refused',              @testNonlinearRefused
    'A', 'not a table / empty table',            @testNotTable
    'B', 'valid run and dimensions',             @testMockValid
    'B', 'cells are passed on as text',          @testMockText
    'B', 'unavailable backend',                  @testMockUnavailable
    'B', 'build failure keeps the cause',        @testMockBuildFails
    'B', 'run failure keeps the cause',          @testMockRunFails
    'B', 'wrong nominal size',                   @testMockWrongX
    'B', 'wrong sensitivity size / count',       @testMockWrongM
    'B', 'NaN output',                           @testMockNaN
    'B', 'labels, units, no selection',          @testMockLabels
    'B', 'zero source rule',                     @testMockZeroSource
    'B', 'initial-condition note',               @testMockIcNote
    'B', 'inputs are not changed',               @testMockInputsKept
    'B', 'repeated runs are independent',        @testMockRepeated
    'B', 'constant data plots with a y range',   @testPlotConstant
    'B', 'mock results are marked in the plot',  @testPlotMockTitle
    'C', 'backend check',                        @testRealCheck
    'C', 'spec example',                         @testRealSpec
    'C', 'divider and dv/dg2 = -250',            @testRealDivider
    'C', 'current source +100 V',                @testRealCurrent
    'C', 'RC step vs 1-exp(-t/RC)',              @testRealRc
    'C', 'numeric table cells',                  @testRealNumeric
    'C', 'initial condition note',               @testRealIc
    'C', 'step/stop rounding keeps inputs',      @testRealRounding
    'C', 'zero source refused',                  @testRealZeroSource
    };

n = size(cases, 1);
cat = cases(:, 1);
name = cases(:, 2);
status = cell(n, 1);
detail = cell(n, 1);
for k = 1:n
    try
        cases{k, 3}();
        status{k} = 'PASS';
        detail{k} = '';
    catch ME
        if strcmp(ME.identifier, 'simtest:skip')
            status{k} = 'SKIP';
        else
            status{k} = 'FAIL';
        end
        detail{k} = strtrim(ME.message);
    end
end

results = table(cat, name, status, detail, 'VariableNames', {'Category', 'Test', 'Status', 'Detail'});
for k = 1:n
    fprintf('[%s] %-4s %-42s %s\n', cat{k}, status{k}, name{k}, strrep(detail{k}, newline, ' | '));
end
for c = {'A', 'B', 'C'}
    sel = strcmp(cat, c{1});
    fprintf('Category %s: %d passed, %d failed, %d skipped (of %d)\n', c{1}, ...
        sum(sel & strcmp(status, 'PASS')), sum(sel & strcmp(status, 'FAIL')), ...
        sum(sel & strcmp(status, 'SKIP')), sum(sel));
end
if any(strcmp(status, 'SKIP'))
    fprintf('SKIP means the real solver backend was not available, so those tests did not run.\n');
end
end

% ---------------------------------------------------------------------
% helpers
% ---------------------------------------------------------------------

function T = circuitTable(rows)
% rows: Designator, Type, NodePos, NodeNeg, Value, Waveform, Sensitivity, IC
% (the other circuit CSV columns are left blank)
n = size(rows, 1);
blank = repmat({''}, n, 1);
T = cell2table([rows(:, 1:5), rows(:, 6), blank, blank, blank, rows(:, 8), rows(:, 7), blank, blank], ...
    'VariableNames', {'Designator', 'Type', 'NodePos', 'NodeNeg', 'Value', 'Waveform', ...
    'Amplitude', 'Frequency', 'Phase', 'IC', 'Sensitivity', 'Expression', 'Derivative'});
end

function T = rcTable()
% V1 = 1 V DC, R1 = 1 kOhm, C1 = 1 uF (tau = 1 ms).
T = circuitTable({
    'V1', 'V', 'n1', '0',  '1',    'DC', '', ''
    'R1', 'R', 'n1', 'n2', '1000', '',   '', ''
    'C1', 'C', 'n2', '0',  '1e-6', '',   '', ''});
end

function T = dividerTable(flagR1, flagR2)
T = circuitTable({
    'V1', 'V', 'n1', '0',  '1',    'DC', '',     ''
    'R1', 'R', 'n1', 'n2', '1000', '',   flagR1, ''
    'R2', 'R', 'n2', '0',  '1000', '',   flagR2, ''});
end

function expectError(fn, id)
try
    fn();
catch ME
    if ~strcmp(ME.identifier, id)
        error('Expected error %s but got %s: %s', id, ME.identifier, ME.message);
    end
    return
end
error('Expected error %s but nothing was thrown.', id);
end

function b = mockBackend(opts)
% A fake backend for tests only. Always flagged isMock.
% opts fields (all optional): available, failBuild, failRun, wrongX, wrongM,
%   extraM, nan, x0, needsLiveSource, constant
if nargin < 1
    opts = struct();
end
d = struct('available', true, 'failBuild', false, 'failRun', false, 'wrongX', false, ...
    'wrongM', false, 'extraM', false, 'nan', false, 'x0', [], 'needsLiveSource', false, ...
    'constant', false);
f = fieldnames(opts);
for k = 1:numel(f)
    d.(f{k}) = opts.(f{k});
end
b = struct('name', 'MOCK (tests only)', 'isMock', true, 'needsLiveSource', d.needsLiveSource, ...
    'check', @() deal(d.available, 'mock is switched off'), ...
    'buildMna', @(T) mockBuild(T, d), ...
    'run', @(mna, h, stopTime, path) mockRun(mna, h, stopTime, d));
end

function mna = mockBuild(T, d)
if d.failBuild
    error('mock:build', 'mock build exploded');
end
for k = 1:width(T)
    if ~iscellstr(T.(k)) %#ok<ISCLSTR>
        error('mock:text', 'column %s was not passed on as text', T.Properties.VariableNames{k});
    end
end
params = T.Designator(strcmp(T.Sensitivity, '1'))';
nx = 2;
x0 = d.x0;
if isempty(x0)
    x0 = zeros(nx, 1);
end
mna = struct('C', zeros(nx), 'G', eye(nx), 'lnth', [nx numel(params)], ...
    'names', {{'v(n1)', 'i(V1)'}}, 'params', {params}, 'x0', x0);
end

function out = mockRun(mna, h, stopTime, d)
if d.failRun
    error('mock:run', 'mock run exploded');
end
nt = round(stopTime / h) + 1;
t = (0:nt - 1) * h;
nx = mna.lnth(1);
np = mna.lnth(2);
if d.constant
    x = repmat([5; 0.5], 1, nt);
else
    x = [sin(t); cos(t)];
end
if d.wrongX
    x = x(1, :);
end
if d.nan
    x(1, 1) = NaN;
end
M = cell(1, np);
for m = 1:np
    M{m} = repmat((1:nx)', 1, nt) * m;
end
if d.wrongM
    M{1} = M{1}(:, 1:end - 1);
end
if d.extraM
    M{end + 1} = zeros(nx, nt);
end
out = struct('x', x, 'M', {M}, 't', t, 'notes', {{}});
end

function skipUnlessRealBackend()
b = solverBackend();
[ok, msg] = b.check();
if ~ok
    error('simtest:skip', 'real backend not available: %s', msg);
end
end

% ---------------------------------------------------------------------
% category A: contract and input rules
% ---------------------------------------------------------------------

function testPaths()
mk = @(types) table((1:numel(types))', types(:), 'VariableNames', {'Designator', 'Type'});
assert(suggestSolverPath(mk({'V', 'R'})) == 0, 'V,R should be path 0.');
assert(suggestSolverPath(mk({'V', 'R', 'NL'})) == 1, 'V,R,NL should be path 1.');
assert(suggestSolverPath(mk({'V', 'R', 'C'})) == 2, 'V,R,C should be path 2.');
assert(suggestSolverPath(mk({'V', 'R', 'L'})) == 2, 'V,R,L should be path 2.');
assert(suggestSolverPath(mk({'V', 'R', 'C', 'NL'})) == 3, 'V,R,C,NL should be path 3.');
end

function testOldColumns()
T = rcTable();
T = renamevars(T, {'NodePos', 'NodeNeg'}, {'PositiveNode', 'NegativeNode'});
expectError(@() solveCircuit(T, 1e-5, 1e-3, mockBackend()), 'solveCircuit:columns');
end

function testBadTimes()
T = rcTable();
b = mockBackend();
for bad = {0, -1, NaN, Inf, [], 'abc', [1 2], 1i}
    expectError(@() solveCircuit(T, bad{1}, 1, b), 'solveCircuit:step');
    expectError(@() solveCircuit(T, 1, bad{1}, b), 'solveCircuit:stop');
end
end

function testBadRatio()
expectError(@() solveCircuit(rcTable(), 1, 1e-12, mockBackend()), 'solveCircuit:ratio');
expectError(@() solveCircuit(rcTable(), 1, 1+1e-10, mockBackend()), 'solveCircuit:ratio');
expectError(@() solveCircuit(rcTable(), 3e-4, 1e-3, mockBackend()), 'solveCircuit:ratio');
end

function testTooMany()
expectError(@() solveCircuit(rcTable(), 1e-9, 1, mockBackend()), 'solveCircuit:size');
end

function testUnconnected()
T = rcTable();
T.NodePos{strcmp(T.Designator, 'R1')} = '?';
expectError(@() solveCircuit(T, 1e-5, 1e-3, mockBackend()), 'solveCircuit:node');
end

function testBadSensitivity()
b = mockBackend();
T = rcTable();
T.Sensitivity{strcmp(T.Designator, 'R1')} = '2';
expectError(@() solveCircuit(T, 1e-5, 1e-3, b), 'solveCircuit:sensitivity');
T = rcTable();
T.Sensitivity{strcmp(T.Designator, 'V1')} = '1';
expectError(@() solveCircuit(T, 1e-5, 1e-3, b), 'solveCircuit:sensitivity');
end

function testNonlinearRefused()
T = rcTable();
T.Type{strcmp(T.Designator, 'R1')} = 'NL';
expectError(@() solveCircuit(T, 1e-5, 1e-3, mockBackend()), 'solveCircuit:unsupported');
end

function testNotTable()
expectError(@() solveCircuit({}, 1, 1, mockBackend()), 'solveCircuit:notTable');
T = rcTable();
expectError(@() solveCircuit(T(1:0, :), 1, 1, mockBackend()), 'solveCircuit:empty');
end

% ---------------------------------------------------------------------
% category B: GUI logic against the mock backend
% ---------------------------------------------------------------------

function testMockValid()
res = solveCircuit(dividerTable('1', '1'), 0.5, 2, mockBackend());
assert(isequal(size(res.x), [2 5]) && numel(res.t) == 5, 'x should be 2 x 5.');
assert(numel(res.M) == 2 && isequal(size(res.M{1}), [2 5]), 'Two 2 x 5 sensitivities expected.');
assert(res.isMock && contains(res.backend, 'MOCK'), 'The result must say it came from a mock.');
assert(res.path == 0, 'Divider is path 0.');
end

function testMockText()
T = dividerTable('', '');
T.Value = {1; 1000; 1000};            % numbers, not text
T.Sensitivity = {[]; []; 1};
res = solveCircuit(T, 1, 2, mockBackend());
assert(isequal(res.params, {'R2'}), 'Numeric Sensitivity = 1 should select R2.');
end

function testMockUnavailable()
b = mockBackend(struct('available', false));
expectError(@() solveCircuit(rcTable(), 1e-5, 1e-3, b), 'solveCircuit:backend');
end

function testMockBuildFails()
b = mockBackend(struct('failBuild', true));
try
    solveCircuit(rcTable(), 1e-5, 1e-3, b);
catch ME
    assert(strcmp(ME.identifier, 'solveCircuit:backendFailed'), 'Wrong identifier %s.', ME.identifier);
    assert(contains(ME.message, 'Building'), 'Message should say which step failed.');
    assert(~isempty(ME.cause) && strcmp(ME.cause{1}.identifier, 'mock:build'), 'The cause was lost.');
    return
end
error('Expected an error.');
end

function testMockRunFails()
b = mockBackend(struct('failRun', true));
try
    solveCircuit(rcTable(), 1e-5, 1e-3, b);
catch ME
    assert(strcmp(ME.identifier, 'solveCircuit:backendFailed'), 'Wrong identifier %s.', ME.identifier);
    assert(~isempty(ME.cause) && strcmp(ME.cause{1}.identifier, 'mock:run'), 'The cause was lost.');
    return
end
error('Expected an error.');
end

function testMockWrongX()
b = mockBackend(struct('wrongX', true));
expectError(@() solveCircuit(rcTable(), 1e-3, 1e-2, b), 'solveCircuit:dimensions');
end

function testMockWrongM()
T = dividerTable('1', '');
expectError(@() solveCircuit(T, 1, 2, mockBackend(struct('wrongM', true))), 'solveCircuit:dimensions');
expectError(@() solveCircuit(T, 1, 2, mockBackend(struct('extraM', true))), 'solveCircuit:dimensions');
end

function testMockNaN()
b = mockBackend(struct('nan', true));
expectError(@() solveCircuit(rcTable(), 1e-3, 1e-2, b), 'solveCircuit:nonfinite');
end

function testMockLabels()
T = circuitTable({
    'V1', 'V', 'n1', '0',  '1',    'DC', '',  ''
    'R1', 'R', 'n1', 'n2', '1000', '',   '1', ''
    'C1', 'C', 'n2', '0',  '1e-6', '',   '1', ''
    'L1', 'L', 'n2', '0',  '1e-3', '',   '1', ''});
res = solveCircuit(T, 1, 2, mockBackend());
assert(isequal(res.labels, {'dx/dp: p = 1/R1 (S)', 'dx/dp: p = C1 (F)', 'dx/dp: p = 1/L1 (1/H)'}), ...
    'Unexpected sensitivity labels.');
assert(isequal(res.units, {'V', 'A'}), 'v(...) is volts and i(...) is amps.');
res = solveCircuit(rcTable(), 1, 2, mockBackend());
assert(isempty(res.params) && isempty(res.M) && isempty(res.labels), 'No Sensitivity = 1 means no sensitivities.');
end

function testMockZeroSource()
T = rcTable();
T.Value{strcmp(T.Designator, 'V1')} = '0';
expectError(@() solveCircuit(T, 1e-3, 1e-2, mockBackend(struct('needsLiveSource', true))), 'solveCircuit:noSource');
res = solveCircuit(T, 1e-3, 1e-2, mockBackend(struct('needsLiveSource', false)));
assert(~isempty(res.t), 'A backend that does not need a live source should run.');
end

function testMockIcNote()
b = mockBackend(struct('x0', [0.5; 0]));
res = solveCircuit(rcTable(), 1e-3, 1e-2, b);
assert(any(contains(res.notes, 'initial conditions')), 'A nonzero x0 should produce a note.');
end

function testMockInputsKept()
T = rcTable();
T0 = T;
res = solveCircuit(T, 3e-3, 9e-3, mockBackend());
assert(isequal(T, T0), 'The table must not be changed.');
assert(res.h == 3e-3 && res.stop == 9e-3, 'The user''s step and stop time must be reported unchanged.');
end

function testMockRepeated()
b = mockBackend();
r1 = solveCircuit(rcTable(), 1, 4, b);
expectError(@() solveCircuit(rcTable(), 3, 4, b), 'solveCircuit:ratio');
r2 = solveCircuit(rcTable(), 1, 2, b);
assert(numel(r1.t) == 5 && numel(r2.t) == 3, 'Each run must return its own data.');
end

function testPlotConstant()
res = solveCircuit(rcTable(), 1, 4, mockBackend(struct('constant', true)));
fig = figure('Visible', 'off');
cleaner = onCleanup(@() delete(fig));
ax = axes(fig);
plotSimulation(ax, res, 'x(t)', {'v(n1)'});
yl = ylim(ax);
assert(yl(2) > yl(1) && yl(1) < 5 && yl(2) > 5, 'A constant 5 V signal needs a padded y range around 5.');
plotSimulation(ax, res, 'x(t)', {'v(n1)', 'i(V1)'});
yl = ylim(ax);
assert(yl(1) <= 0.5 && yl(2) >= 5, 'Both signals should fit.');
delete(cleaner);
end

function testPlotMockTitle()
res = solveCircuit(dividerTable('1', ''), 1, 2, mockBackend());
fig = figure('Visible', 'off');
cleaner = onCleanup(@() delete(fig));
ax = axes(fig);
plotSimulation(ax, res, 'x(t)', res.names);
assert(startsWith(ax.Title.String, 'MOCK DATA'), 'Mock data must be marked in the plot title.');
plotSimulation(ax, res, res.labels{1}, res.names);
assert(startsWith(ax.Title.String, 'MOCK DATA'), 'Sensitivity plots must be marked too.');
delete(cleaner);
end

% ---------------------------------------------------------------------
% category C: the real backend (skipped when it is not available)
% ---------------------------------------------------------------------

function testRealCheck()
skipUnlessRealBackend();
b = solverBackend();
assert(~b.isMock, 'The real backend must not be flagged as a mock.');
end

function testRealSpec()
skipUnlessRealBackend();
% "Circuit CSV input format" example: 6 V source, R1 = 0.2, R2 = 0.3333, both sensitivities.
T = circuitTable({
    'V1', 'V', 'n1', '0',  '6',      'DC', '',  ''
    'R1', 'R', 'n1', 'n2', '0.2',    '',   '1', ''
    'R2', 'R', 'n2', '0',  '0.3333', '',   '1', ''});
res = solveCircuit(T, 1, 2);
g1 = 1 / 0.2;
g2 = 1 / 0.3333;
v2 = 6 * g1 / (g1 + g2);
d1 = 6 * g2 / (g1 + g2)^2;
d2 = -6 * g1 / (g1 + g2)^2;
assert(~res.isMock, 'Result must come from the real backend.');
assert(abs(res.x(2, 1) - v2) < 1e-6 * v2, sprintf('v(n2) should be %g, got %g.', v2, res.x(2, 1)));
assert(abs(res.M{1}(2, 1) - d1) < 1e-6 * abs(d1), sprintf('dv/dg1 should be %g, got %g.', d1, res.M{1}(2, 1)));
assert(abs(res.M{2}(2, 1) - d2) < 1e-6 * abs(d2), sprintf('dv/dg2 should be %g, got %g.', d2, res.M{2}(2, 1)));
end

function testRealDivider()
skipUnlessRealBackend();
res = solveCircuit(dividerTable('', '1'), 1, 2);
assert(abs(res.x(2, 1) - 0.5) < 1e-9, sprintf('v(n2) should be 0.5, got %g.', res.x(2, 1)));
assert(abs(res.x(1, 1) - 1) < 1e-9, sprintf('v(n1) should be 1, got %g.', res.x(1, 1)));
assert(isequal(res.params, {'R2'}), 'The only sensitivity parameter should be R2.');
assert(abs(res.M{1}(2, 1) + 250) < 1e-6, sprintf('dv(n2)/dg2 should be -250, got %g.', res.M{1}(2, 1)));
end

function testRealCurrent()
skipUnlessRealBackend();
% Circuit CSV format: current flows through an I source from NodeNeg to
% NodePos, so 1 A into n1 and 100 Ohm to ground gives +100 V.
T = circuitTable({
    'I1', 'I', 'n1', '0', '1',   'DC', '', ''
    'R1', 'R', 'n1', '0', '100', '',   '', ''});
res = solveCircuit(T, 1, 2);
assert(abs(res.x(1, 1) - 100) < 1e-6, sprintf('v(n1) should be 100, got %g.', res.x(1, 1)));
end

function testRealRc()
skipUnlessRealBackend();
res = solveCircuit(rcTable(), 1e-5, 5e-3);
expected = 1 - exp(-res.t / 1e-3);
err = max(abs(res.x(2, :) - expected));
assert(err < 5e-3, sprintf('v(n2) differs from 1-exp(-t/RC) by %g (limit 5e-3).', err));
end

function testRealNumeric()
skipUnlessRealBackend();
T = dividerTable('', '');
T.Value = {1; 1000; 1000};
T.Sensitivity = {[]; []; 1};
res = solveCircuit(T, 1, 2);
assert(isequal(res.params, {'R2'}), 'Numeric Sensitivity = 1 should select R2.');
assert(abs(res.x(2, 1) - 0.5) < 1e-9, 'Numeric values should give v(n2) = 0.5.');
end

function testRealIc()
skipUnlessRealBackend();
T = rcTable();
T.IC{strcmp(T.Designator, 'C1')} = '0.5';
res = solveCircuit(T, 1e-5, 1e-3);
assert(any(contains(res.notes, 'initial conditions')), 'A nonzero IC should produce a note that it is ignored.');
end

function testRealRounding()
skipUnlessRealBackend();
% 0.3/0.1 is 2.9999999999999996 in floating point
T = dividerTable('', '');
pairs = [0.1 0.3; 0.01 0.07; 1e-5 1e-3; 0.1 0.7];
for k = 1:size(pairs, 1)
    res = solveCircuit(T, pairs(k, 1), pairs(k, 2));
    assert(res.h == pairs(k, 1) && res.stop == pairs(k, 2), 'The result must report the user''s own step and stop time.');
    assert(numel(res.t) == round(pairs(k, 2) / pairs(k, 1)) + 1, 'Wrong number of time points.');
end
end

function testRealZeroSource()
skipUnlessRealBackend();
T = rcTable();
T.Value{strcmp(T.Designator, 'V1')} = '0';
expectError(@() solveCircuit(T, 1e-5, 1e-3), 'solveCircuit:noSource');
end
