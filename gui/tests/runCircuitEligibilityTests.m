function runCircuitEligibilityTests(backendFolder)
%RUNCIRCUITELIGIBILITYTESTS Exercise inspector, export and both Run callbacks.
% Pass the root of a compatible backend checkout to also run numerical controls.
here = fileparts(mfilename('fullpath'));
gui = fileparts(here);
root = fileparts(gui);
oldPath = path;
oldFolder = pwd;
oldResults = {};
if evalin('base', 'exist(''results'', ''var'')')
    oldResults = {evalin('base', 'results')};
end
folder = tempname;
mkdir(folder);
cleanup = onCleanup(@() restoreSession(oldPath, oldFolder, folder, oldResults));
copyfile(fullfile(here, 'validationFixtures', '*.slx'), folder);
cd(folder);
% Supply the default export destination without opening a file picker.
writelines(["function [file, folder] = uiputfile(varargin)", ...
    "[folder, name, ext] = fileparts(varargin{end});", ...
    "file = [name ext];", "end"], 'uiputfile.m');
addpath(gui, fullfile(gui, 'app_source'), fullfile(root, 'pipeline'), root);
if nargin > 0
    addpath(backendFolder, fullfile(backendFolder, '+solver', 'solver_LashaVersion'), '-begin');
end
[ready, reason] = solverBackend().check();
if nargin > 0
    assert(ready, '%s', reason);
elseif ~ready
    fprintf('SKIP  numerical controls: %s\n', reason);
end
h = 1e-5;
steps = 512;
stopTime = steps * h;
app = main('h', h, 'time', stopTime);
closeApp = onCleanup(@() delete(app));

cases = {
    'Transformer', 'NOT_IN_CSV', 'T'
    'Controlled', 'NOT_IN_CSV', 'X'
    'CapParasitic', 'UNSUPPORTED_PARASITIC', 'C'
    'IndParasitic', 'UNSUPPORTED_PARASITIC', 'L'
    'OpenTerminal', 'UNCONNECTED_TERMINAL', 'C'
    'BrokenLink', 'UNRESOLVED_LIBRARY_LINK', 'LinkedLoad'
    'Measurement', '', ''
    'ValidRC', '', ''
    'ValidRL', '', ''
    'ValidRLC', '', ''
    'ValidAC', '', ''
    };
for k = 1:size(cases, 1)
    model = ['Validation' cases{k, 1}];
    app.ModelFile = fullfile(folder, [model '.slx']);
    circuitInspectorActions('inspect', app);
    assert(~isempty(app.Report), '%s inspection failed.', model);
    ui = app.ResultsTabGroup.UserData;
    eligible = isempty(cases{k, 2});
    assert((eligible && ready) == strcmp(ui.RunButton.Enable, 'on'));
    assert(eligible == strcmp(ui.PanelRunButton.Enable, 'on'));
    assert(eligible == strcmp(app.ExportButton.Enable, 'on'));
    if eligible
        assert(strcmp(app.Report.Summary.Classification{1}, 'LINEAR_CANDIDATE'));
        expected = app.Report.Netlist;
        app.ExportButton.ButtonPushedFcn(app.ExportButton, []);
        csv = readtable(fullfile(folder, [model '.csv']), 'TextType', 'string', ...
            'Format', repmat('%q', 1, width(expected)));
        values = table2array(csv);
        values(ismissing(values)) = "";
        assert(isequal(csv.Properties.VariableNames, expected.Properties.VariableNames));
        assert(isequal(values, string(table2cell(expected))), '%s export differs from the netlist.', model);
        if ready
            ui.StepField.Value = sprintf('%.17g', h);
            ui.StopField.Value = sprintf('%.17g', stopTime);
            evalc('ui.RunButton.ButtonPushedFcn([], []);');
            ui = app.ResultsTabGroup.UserData;
            integrated = ui.Result;
            assert(~isempty(integrated) && integrated.path == 2, '%s integrated Run failed.', model);
            assert(isequal(size(integrated.x), [numel(integrated.names), steps]));
            assert(isequal(integrated.t, h*(0:steps-1)));
            assert(all(isfinite(integrated.x(:))) && any(integrated.x(:) ~= 0));

            figures = findall(groot, 'Type', 'figure');
            evalin('base', 'clear results');
            evalc('ui.PanelRunButton.ButtonPushedFcn([], []);');
            delete(setdiff(findall(groot, 'Type', 'figure'), figures));
            panel = evalin('base', 'results');
            assert(panel.ok && panel.mna.path == 2, '%s Run panel failed.', model);
            assert(isequal(panel.circuit, app.NetlistTable.Data));
            assert(isequal(panel.names, integrated.names));
            % The shared pipeline returns one extra endpoint column on the storage path.
            assert(isequal(size(panel.x), [numel(panel.names), steps+1]));
            assert(isequal(panel.t(1:steps), integrated.t));
            assert(all(isfinite(panel.x(:))));
            difference = panel.x(:, 1:steps) - integrated.x;
            assert(max(abs(difference(:))) <= 1e-12, '%s Run routes disagree.', model);
        end
    else
        W = app.Report.Warnings;
        match = strcmp(W.Code, cases{k, 2}) & strcmp(W.Severity, 'ERROR');
        assert(any(contains(W.Message(match), [model '/' cases{k, 3}])));
        assertBlocked(app);
        assert(~isfile(fullfile(folder, [model '.csv'])));
    end
    close_system(model, 0);
    fprintf('PASS  %s\n', cases{k, 1});
end

model = 'ValidationValidRC';
app.ModelFile = fullfile(folder, [model '.slx']);
circuitInspectorActions('inspect', app);
netlist = app.NetlistTable.Data;
edited = netlist;
edited.NodeNeg{1} = '?';
app.NetlistTable.Data = edited;
assertBlocked(app);
app.NetlistTable.Data = netlist;
assert(circuitEligibility(app));
fprintf('PASS  manually edited unconnected node\n');
set_param([model '/C'], 'r', 'MissingParasiticValue');
assertBlocked(app);
save_system(model);
close_system(model, 0);
assertBlocked(app);
circuitInspectorActions('inspect', app);
assert(any(strcmp(app.Report.Warnings.Code, 'UNSUPPORTED_PARASITIC') & ...
    contains(app.Report.Warnings.Message, 'Cannot verify')));
assertBlocked(app);
close_system(model, 0);
fprintf('PASS  unsaved and saved model changes, unevaluable parasitic\n');

model = 'ValidationValidRL';
load_system(fullfile(folder, [model '.slx']));
[~, suffix] = fileparts(folder);
parameter = matlab.lang.makeValidName(['EligibilityR_' suffix]);
assignin('base', parameter, 1000);
clearResistance = onCleanup(@() evalin('base', ['clear ' parameter]));
set_param([model '/R'], 'R', parameter);
save_system(model);
app.ModelFile = fullfile(folder, [model '.slx']);
circuitInspectorActions('inspect', app);
assert(circuitEligibility(app, true));
assignin('base', parameter, 2000);
assertBlocked(app);
close_system(model, 0);
fprintf('PASS  external parameter change\n');

library = 'ValidationMissingLib';
libraryFile = fullfile(folder, [library '.slx']);
copyfile(fullfile(here, 'validationFixtures', [library '.slx.disabled']), libraryFile);
model = 'ValidationBrokenLink';
app.ModelFile = fullfile(folder, [model '.slx']);
circuitInspectorActions('inspect', app);
assert(circuitEligibility(app, true));
set_param(library, 'Lock', 'off');
set_param([library '/Unavailable/Load'], 'R', '2000');
assertBlocked(app);
save_system(library);
assertBlocked(app);
close_system(model, 0);
close_system(library, 0);
fprintf('PASS  unsaved and saved linked library changes\n');

fixture = inspectCircuit(fullfile(root, 'tests', 'test_linear_RC.slx'), '', 'CloseModel', true);
csv = readtable(fullfile(root, 'tests', 'test_linear_RC.csv'), 'TextType', 'string', ...
    'Format', repmat('%q', 1, 13));
values = table2array(csv);
values(ismissing(values)) = "";
assert(isequal(fixture.Netlist.Properties.VariableNames, csv.Properties.VariableNames));
assert(isequal(string(table2cell(fixture.Netlist)), values));
fprintf('PASS  all 13 original RC fixture columns\n');
end

function assertBlocked(app)
[ok, reason] = circuitEligibility(app, true);
assert(~ok && ~isempty(reason));
ui = app.ResultsTabGroup.UserData;
ui.StepField.Value = '1e-5';
ui.StopField.Value = '0.005';
ui.RunButton.ButtonPushedFcn([], []);
ui = app.ResultsTabGroup.UserData;
if strcmp(ui.StatusLabel.Text, reason)
    assert(isempty(ui.Result));
else
    % The integrated Run tab can stop at the missing backend before rechecking values.
    [ready, ~] = solverBackend().check();
    assert(~ready && isempty(ui.Result) && contains(ui.StatusLabel.Text, 'backend'));
end
ui.PanelRunButton.ButtonPushedFcn([], []);
panelStatus = findobj(ui.PanelRunButton.Parent, 'Type', 'uitextarea');
assert(isequal(panelStatus.Value, {reason}));
app.ExportButton.ButtonPushedFcn(app.ExportButton, []);
assert(isequal(app.MessagesTextArea.Value, {reason}));
end

function restoreSession(oldPath, oldFolder, folder, oldResults)
cd(oldFolder);
path(oldPath);
if isempty(oldResults)
    evalin('base', 'clear results');
else
    assignin('base', 'results', oldResults{1});
end
rmdir(folder, 's');
end
