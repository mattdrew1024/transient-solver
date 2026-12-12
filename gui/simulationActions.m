function simulationActions(action, app)
%SIMULATIONACTIONS  Manage the Simulate and Results tabs.
%   Actions: setup, reset, refresh, run, plot, exportPlot, exportData.
%   Controls and results are stored in ResultsTabGroup.UserData.
%   Validation and solver calls are handled by solveCircuit.

try
    switch char(action)
        case 'setup'
            setup(app);
        case 'reset'
            resetTabs(app);
        case 'refresh'
            refresh(app);
        case 'run'
            runSimulation(app);
        case 'plot'
            plotResult(app);
        case 'exportPlot'
            exportPlot(app);
        case 'exportData'
            exportData(app);
        otherwise
            error('simulationActions:unknownAction', 'Unknown action "%s".', char(action));
    end
catch ME
    circuitInspectorActions('error', app, ME, sprintf('Simulation "%s" failed', char(action)));
end
end

% ---------------------------------------------------------------------

function setup(app)
tg = app.ResultsTabGroup;
if hasUi(app)
    resetTabs(app);
    return
end
ui = struct();

ui.SimTab = uitab(tg, 'Title', 'Simulate');
g = uigridlayout(ui.SimTab, [6 2]);
g.ColumnWidth = {190, '1x'};
g.RowHeight = {'fit', 'fit', 'fit', 'fit', '1x', 'fit'};
g.Padding = [10 10 10 10];

place(uilabel(g, 'Text', 'Time step h (s):'), 1, 1);
ui.StepField = place(uieditfield(g, 'text'), 1, 2);
place(uilabel(g, 'Text', 'Stop time (s):'), 2, 1);
ui.StopField = place(uieditfield(g, 'text'), 2, 2);
place(uilabel(g, 'Text', 'Solver path (automatic):'), 3, 1);
ui.PathLabel = place(uilabel(g, 'Text', '-', 'WordWrap', 'on'), 3, 2);
place(uilabel(g, 'Text', 'Sensitivities dx/dp for:'), 4, 1);
ui.SensLabel = place(uilabel(g, 'Text', '-', 'WordWrap', 'on'), 4, 2);
ui.StatusLabel = place(uilabel(g, 'WordWrap', 'on', 'VerticalAlignment', 'top'), 5, [1 2]);
ui.RunButton = place(uibutton(g, 'push', 'Text', 'Run simulation', 'Enable', 'off', ...
    'ButtonPushedFcn', @(~, ~) simulationActions('run', app)), 6, 1);

ui.ResTab = uitab(tg, 'Title', 'Results');
rg = uigridlayout(ui.ResTab, [1 2]);
rg.ColumnWidth = {230, '1x'};
rg.Padding = [10 10 10 10];
left = place(uigridlayout(rg, [6 1]), 1, 1);
left.RowHeight = {'fit', 'fit', 'fit', '1x', 'fit', 'fit'};
left.Padding = [0 0 0 0];
uilabel(left, 'Text', 'Show:');
ui.ViewDropDown = uidropdown(left, 'Items', {'x(t)'}, ...
    'ValueChangedFcn', @(~, ~) simulationActions('plot', app));
uilabel(left, 'Text', 'Signals:');
ui.SignalList = uilistbox(left, 'Items', {}, 'Multiselect', 'on', ...
    'ValueChangedFcn', @(~, ~) simulationActions('plot', app));
ui.ExportPlotButton = uibutton(left, 'push', 'Text', 'Export plot ...', 'Enable', 'off', ...
    'ButtonPushedFcn', @(~, ~) simulationActions('exportPlot', app));
ui.ExportDataButton = uibutton(left, 'push', 'Text', 'Export data (CSV) ...', 'Enable', 'off', ...
    'ButtonPushedFcn', @(~, ~) simulationActions('exportData', app));
ui.Axes = place(uiaxes(rg), 1, 2);

ui.Result = [];
tg.UserData = ui;
resetTabs(app);
end

function c = place(c, row, col)
c.Layout.Row = row;
c.Layout.Column = col;
end

function tf = hasUi(app)
ui = app.ResultsTabGroup.UserData;
tf = isstruct(ui) && isfield(ui, 'SimTab') && isvalid(ui.SimTab);
end

function ui = getUi(app)
if ~hasUi(app)
    error('simulationActions:setup', 'The Simulate and Results tabs have not been created.');
end
ui = app.ResultsTabGroup.UserData;
end

function resetTabs(app)
if ~hasUi(app)
    return
end
ui = getUi(app);
ui.PathLabel.Text = '-';
ui.SensLabel.Text = '-';
ui.RunButton.Enable = 'off';
if isfield(ui, 'PanelRunButton') && isvalid(ui.PanelRunButton)
    ui.PanelRunButton.Enable = 'off';
end
ui.StatusLabel.Text = ['Select and inspect a model, then enter a time step and a stop time. ' ...
    'Stop time / time step must be a whole number. The solver starts at t = 0 from zero initial conditions.'];
clearResults(app, 'No results yet');
end

% Forget the last result, so a failed or new run never shows an old plot.
function clearResults(app, message)
ui = getUi(app);
ui.Result = [];
app.ResultsTabGroup.UserData = ui;
ui.ViewDropDown.Items = {'x(t)'};
ui.ViewDropDown.Value = 'x(t)';
ui.SignalList.Items = {};
ui.ExportPlotButton.Enable = 'off';
ui.ExportDataButton.Enable = 'off';
cla(ui.Axes);
title(ui.Axes, message);
end

% After an inspection: show the solver path and which parameters get sensitivities.
function refresh(app)
if ~hasUi(app)
    return
end
resetTabs(app);
ui = getUi(app);
if isempty(app.Report)
    return
end
showCircuitInfo(app, app.NetlistTable.Data);
end

% Path, sensitivities and the Run button for the table as it is now.
function ok = showCircuitInfo(app, T)
ui = getUi(app);
ok = false;
ui.RunButton.Enable = 'off';
[eligible, eligibilityReason] = circuitEligibility(app);
app.ExportButton.Enable = eligible;
if isfield(ui, 'PanelRunButton') && isvalid(ui.PanelRunButton)
    ui.PanelRunButton.Enable = eligible;
end
if ~eligible
    ui.StatusLabel.Text = eligibilityReason;
    return
end
[path, reason] = suggestSolverPath(T);
ui.PathLabel.Text = reason;
sens = sensitivityParts(T);
if isempty(sens)
    ui.SensLabel.Text = 'none (type 1 in the Sensitivity column of the Netlist tab for the parts you want)';
else
    ui.SensLabel.Text = strjoin(sens, ', ');
end
status = '';
[backendOk, backendMsg] = solverBackend().check();
if ~backendOk
    status = ['Solver backend not available: ' backendMsg ' '];
end
cls = app.Report.Summary.Classification{1};
if ~ismember(cls, {'LINEAR_CANDIDATE', 'NONLINEAR_COMPONENTS_PRESENT'})
    status = ['The inspector classification is ' cls '; see the Warnings tab. '];
end
if any(path == [1 3])
    status = [status 'This circuit is nonlinear and build_mna has no NL support yet, so it cannot be run.'];
elseif backendOk
    ui.RunButton.Enable = 'on';
    ok = true;
end
ui.StatusLabel.Text = status;
end

function sens = sensitivityParts(T)
flag = strtrim(string(T.Sensitivity));
sens = cellstr(string(T.Designator(flag == "1")))';
end

% ---------------------------------------------------------------------

function runSimulation(app)
ui = getUi(app);
if isempty(app.Report)
    uialert(app.UIFigure, 'Inspect a model first.', 'No circuit');
    return
end
% Whatever happens next, the old result must not stay on screen.
clearResults(app, 'No results: the last run did not finish');
h = str2double(strtrim(ui.StepField.Value));
stopTime = str2double(strtrim(ui.StopField.Value));

% Read the Netlist tab now, so edits made after the inspection are used.
T = app.NetlistTable.Data;
if ~showCircuitInfo(app, T)
    return
end
d = uiprogressdlg(app.UIFigure, 'Title', 'Simulating', 'Indeterminate', 'on', ...
    'Message', 'Building matrices and running the solver ...');
cleanup = onCleanup(@() closeDialog(d)); %#ok<NASGU>
[eligible, reason] = circuitEligibility(app, true);
if ~eligible
    ui.StatusLabel.Text = reason;
    return
end
res = solveCircuit(app.NetlistTable.Data, h, stopTime);

ui = getUi(app);
ui.Result = res;
app.ResultsTabGroup.UserData = ui;
ui.ViewDropDown.Items = [{'x(t)'}, res.labels];
ui.ViewDropDown.Value = 'x(t)';
ui.SignalList.Items = res.names;
ui.SignalList.Value = res.names;
ui.ExportPlotButton.Enable = 'on';
ui.ExportDataButton.Enable = 'on';
plotResult(app);
app.ResultsTabGroup.SelectedTab = ui.ResTab;

msgs = {sprintf('Ran %s', res.reason)
    sprintf('%d unknowns, %d time points, h = %g s, stop time = %g s.', ...
    size(res.x, 1), size(res.x, 2), h, stopTime)};
msgs = [msgs; res.notes(:)];
if res.path >= 2 && ~isempty(res.params)
    msgs{end + 1} = 'dx/dp for circuits with a capacitor or inductor is unverified (the solver team marks that step unfinished).';
end
app.MessagesTextArea.Value = msgs;
end

function plotResult(app)
ui = getUi(app);
if isempty(ui.Result)
    return
end
plotSimulation(ui.Axes, ui.Result, ui.ViewDropDown.Value, ui.SignalList.Value);
end

% The data of the view on screen: rows = chosen signals, with a time column.
function [tbl, view] = currentData(ui)
res = ui.Result;
view = ui.ViewDropDown.Value;
if strcmp(view, 'x(t)')
    data = res.x;
else
    data = res.M{strcmp(res.labels, view)};
end
idx = find(ismember(res.names, cellstr(ui.SignalList.Value)));
tbl = array2table([res.t(:), data(idx, :).'], ...
    'VariableNames', [{'t'}, matlab.lang.makeValidName(res.names(idx))]);
end

function exportPlot(app)
ui = getUi(app);
if isempty(ui.Result)
    return
end
[f, p] = uiputfile({'*.pdf', 'PDF (vector)'; '*.png', 'PNG'}, 'Save the plot', 'simulation_plot.pdf');
figure(app.UIFigure);
if isequal(f, 0)
    return
end
target = fullfile(p, f);
exportgraphics(ui.Axes, target, 'ContentType', 'auto');
writeResultNotes(target, ui.Result);
app.MessagesTextArea.Value = [{sprintf('Saved the plot to %s (with notes)', target)}; ui.Result.notes(:)];
end

function exportData(app)
ui = getUi(app);
if isempty(ui.Result)
    return
end
[f, p] = uiputfile({'*.csv', 'CSV'}, 'Save the data', 'simulation_data.csv');
figure(app.UIFigure);
if isequal(f, 0)
    return
end
target = fullfile(p, f);
[tbl, view] = currentData(ui);
writetable(tbl, target);
writeResultNotes(target, ui.Result);
app.MessagesTextArea.Value = [{sprintf('Saved %d rows (%s) to %s (with notes)', height(tbl), view, target)}; ui.Result.notes(:)];
end

function closeDialog(d)
if isvalid(d)
    close(d);
end
end

function writeResultNotes(target, res)
fid = fopen([target '.notes.txt'], 'w');
if fid < 0
    error('simulationActions:exportNotes', 'Could not write result notes alongside the export.');
end
cleanup = onCleanup(@() fclose(fid)); %#ok<NASGU>
fprintf(fid, 'Backend: %s\nMock: %d\nRequested step: %.17g s\nRequested stop: %.17g s\nLast returned time: %.17g s\n', ...
    res.backend, res.isMock, res.h, res.stop, res.t(end));
for k = 1:numel(res.notes)
    fprintf(fid, '%s\n', res.notes{k});
end
end
