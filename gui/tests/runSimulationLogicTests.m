function results = runSimulationLogicTests()
%RUNSIMULATIONLOGICTESTS  Tests for solveCircuit and plotSimulation (no Simulink needed).
%
%   results = runSimulationLogicTests()     % also run by main('test')

cases = {
    'bad inputs are refused',             @testBadInputs
    'divider, and its sensitivities',     @testDivider
    'current source direction',           @testCurrentSource
    'RC step vs 1 - exp(-t/RC)',          @testRc
    'initial condition is used',          @testInitialCondition
    'nonlinear part',                     @testNonlinear
    'numbers instead of text in cells',   @testNumericCells
    'time/h that is not exact in binary', @testRounding
    'labels and units',                   @testLabels
    'a constant signal gets a y range',   @testPlotConstant
    };

n = size(cases, 1);
status = repmat("PASS", n, 1);
detail = strings(n, 1);
for k = 1:n
    try
        cases{k, 2}();
    catch ME
        status(k) = "FAIL";
        detail(k) = ME.message;
    end
end
results = table(string(cases(:, 1)), status, detail, 'VariableNames', {'Test', 'Status', 'Detail'});
disp(results)
end


% ---------------------------------------------------------------- circuits

function T = circuitTable(rows)
% rows: Designator, Type, NodePos, NodeNeg, Value, Sensitivity
names = {'Designator', 'Type', 'NodePos', 'NodeNeg', 'Value', 'Waveform', 'Amplitude', ...
    'Frequency', 'Phase', 'IC', 'Sensitivity', 'Expression', 'Derivative'};
C = repmat({''}, size(rows, 1), numel(names));
C(:, 1:5) = rows(:, 1:5);
C(:, 11) = rows(:, 6);
T = cell2table(C, 'VariableNames', names);
end

function T = divider()
T = circuitTable({
    'V1', 'V', 'n1', '0',  '1',    ''
    'R1', 'R', 'n1', 'n2', '1000', '1'
    'R2', 'R', 'n2', '0',  '1000', '1'});
end

function T = rc()
T = circuitTable({
    'V1', 'V', 'n1', '0',  '1',    ''
    'R1', 'R', 'n1', 'n2', '1000', '1'
    'C1', 'C', 'n2', '0',  '1e-6', ''});
end

% ---------------------------------------------------------------- tests

function testBadInputs()
for bad = {0, -1, NaN, Inf, [], 'abc', [1 2], 1i}
    expectError(@() solveCircuit(rc(), bad{1}, 1), 'solveCircuit:step');
    expectError(@() solveCircuit(rc(), 1, bad{1}), 'solveCircuit:stop');
end
expectError(@() solveCircuit(rc(), 3e-4, 1e-3), 'solveCircuit:ratio');
expectError(@() solveCircuit(rc(), 1e-9, 1), 'solveCircuit:size');
expectError(@() solveCircuit({}, 1, 1), 'solveCircuit:notTable');
T = rc();
expectError(@() solveCircuit(T([], :), 1, 1), 'solveCircuit:empty');
expectError(@() solveCircuit(removevars(T, 'IC'), 1, 1), 'solveCircuit:columns');
T.NodePos{2} = '?';
expectError(@() solveCircuit(T, 1e-5, 1e-3), 'solveCircuit:node');
T = rc();
T.Sensitivity{2} = '2';
expectError(@() solveCircuit(T, 1e-5, 1e-3), 'solveCircuit:sensitivity');
T = rc();
T.Sensitivity{1} = '1';                     % only R, C and L can be parameters
expectError(@() solveCircuit(T, 1e-5, 1e-3), 'solveCircuit:failed');
end

function testDivider()
res = solveCircuit(divider(), 1, 2);
near(res.x(:, end), [1; 0.5; -0.5e-3], 1e-9);
near(res.M{1}(2, end), -0.25e-3, 1e-9);     % dv2/dR1 = -V*R2/(R1 + R2)^2
near(res.M{2}(2, end), 0.25e-3, 1e-9);      % dv2/dR2 =  V*R1/(R1 + R2)^2
end

function testCurrentSource()
% Current flows through the source from NodeNeg to NodePos: +100 V.
res = solveCircuit(circuitTable({
    'I1', 'I', 'n1', '0', '1',   ''
    'R1', 'R', 'n1', '0', '100', '1'}), 1, 2);
near(res.x(1, end), 100, 1e-6);
end

function testRc()
res = solveCircuit(rc(), 1e-5, 5e-3);
near(res.x(2, :), 1 - exp(-res.t/1e-3), 5e-3);
end

function testInitialCondition()
T = rc();
T.IC{3} = '0.5';
res = solveCircuit(T, 1e-5, 5e-3);
near(res.x(2, :), 1 - 0.5*exp(-res.t/1e-3), 5e-3);
end

function testNonlinear()
T = circuitTable({
    'V1',  'V',  'n1', '0',  '10',   ''
    'NL1', 'NL', 'n1', 'n2', '',     ''
    'R1',  'R',  'n2', '0',  '1000', '1'});
T.Expression{2} = '1e-3*v.^2';
T.Derivative{2} = '2e-3*v';
res = solveCircuit(T, 1, 2);
near(res.x(2, end), (21 - sqrt(41))/2, 1e-6);
end

function testNumericCells()
T = divider();
T.Value = {1; 1000; 1000};
T.Sensitivity = {[]; []; 1};
res = solveCircuit(T, 1, 2);
assert(isequal(res.params, {'R2'}), 'Only R2 should be a parameter.');
near(res.x(2, end), 0.5, 1e-9);
end

function testRounding()
for pair = [0.1 0.01 1e-5; 0.3 0.07 1e-3]   % 0.3/0.1 is 2.9999999999999996
    res = solveCircuit(divider(), pair(1), pair(2));
    assert(numel(res.t) == round(pair(2)/pair(1)) + 1, 'Wrong number of time points.');
end
end

function testLabels()
res = solveCircuit(rc(), 1e-5, 1e-4);
assert(isequal(res.labels, {'dx/dR1'}), 'Unexpected sensitivity label.');
assert(isequal(res.names, {'v(n1)', 'v(n2)', 'i(V1)'}), 'Unexpected names.');
assert(isequal(res.units, {'V', 'V', 'A'}), 'v(...) is volts and i(...) is amps.');
end

function testPlotConstant()
res = solveCircuit(divider(), 1, 4);
fig = figure('Visible', 'off');
cleaner = onCleanup(@() delete(fig));
ax = axes(fig);
plotSimulation(ax, res, 'x(t)', {'v(n1)'});
yl = ylim(ax);
assert(yl(1) < 1 && yl(2) > 1, 'A constant 1 V signal needs a y range around 1.');
plotSimulation(ax, res, 'dx/dR1', res.names);
end

% ---------------------------------------------------------------- helpers

function near(got, expected, tol)
err = max(abs(got(:) - expected(:)));
assert(err <= tol, 'Off by %.3g (allowed %.3g).', err, tol);
end

function expectError(fn, id)
try
    fn();
catch ME
    assert(strcmp(ME.identifier, id), 'Expected %s but got %s: %s', id, ME.identifier, ME.message);
    return
end
error('Expected error %s but nothing was thrown.', id);
end
