function out = main(varargin)
%MAIN  The one file to run the transient solver.
%
%   main                        open the Circuit Inspector and a Run panel
%   main('my_circuit.csv')      solve a circuit CSV and plot the results
%   main('test')                run every saved test and print PASS/FAIL
%   main(..., 'h', h, 'time', T)   time step and end time in s
%                                  (default: chosen from the circuit)
%
%   Open transient-solver.prj first; it puts every folder on the path.
%
%   GUI mode: pick a Simscape model in the Circuit Inspector and click
%   Inspect (edit Sensitivity, IC, Expression or Derivative on the Netlist
%   tab if needed). Then click "Run circuit" in the Run panel. The panel
%   sends the Netlist tab to runCircuit and shows the results. You don't
%   need to export the CSV first.
%
%   Every mode calls runCircuit, so the GUI, a CSV run and the tests all
%   solve circuits the same way. Returns the results struct (CSV mode),
%   the test summary table (test mode) or the app (GUI mode).
%
%   See also runCircuit, showResults, runAllTests.

if nargin == 0 || isOption(varargin{1})
    out = openGui(varargin{:});
    return
end

first = varargin{1};
rest = varargin(2:end);
if (ischar(first) || isstring(first)) && strcmpi(first, 'test')
    out = runAllTests(rest{:});
    return
end

% CSV (or table) mode
results = runCircuit(first, rest{:});
showResults(results);
if nargout > 0
    out = results;
end
end


% ======================================================================

function tf = isOption(a)
% main('h', 1e-4) with no circuit means GUI mode with options.
tf = (ischar(a) || isstring(a)) && any(strcmpi(a, {'h', 'time'}));
end

function app = openGui(varargin)
if isMATLABReleaseOlderThan('R2026b')
    error('main:release', ['The Circuit Inspector needs MATLAB R2026b or newer (this is %s).\n' ...
        'You can still run a circuit file with main(''my_circuit.csv'').'], version('-release'));
end
if exist('CircuitInspectorApp', 'file') ~= 2
    error('main:noGui', 'CircuitInspectorApp is not on the path. Open transient-solver.prj first.');
end
p = inputParser;
addParameter(p, 'h', []);
addParameter(p, 'time', []);
parse(p, varargin{:});

app = CircuitInspectorApp;
panel = runPanel(app, p.Results.h, p.Results.time);
% The Run panel closes with the inspector.
addlistener(app.UIFigure, 'ObjectBeingDestroyed', @(~, ~) delete(panel));
end

function fig = runPanel(app, h, time)
% A small window next to the inspector: step, end time and a Run button.
appPos = app.UIFigure.Position;
fig = uifigure('Name', 'Transient solver: Run', ...
    'Position', [appPos(1) + appPos(3) + 10, appPos(2) + appPos(4) - 230, 300, 230]);
g = uigridlayout(fig, [5, 2]);
g.RowHeight = {22, 22, 22, 40, '1x'};
g.ColumnWidth = {110, '1x'};

uilabel(g, 'Text', 'Time step h (s)');
hField = uieditfield(g, 'text', 'Value', numText(h), 'Placeholder', 'automatic');
uilabel(g, 'Text', 'End time (s)');
tField = uieditfield(g, 'text', 'Value', numText(time), 'Placeholder', 'automatic');
note = uilabel(g, 'Text', 'Leave blank to choose from the circuit.', 'FontAngle', 'italic');
note.Layout.Column = [1, 2];
btn = uibutton(g, 'Text', 'Run circuit', 'FontWeight', 'bold', 'Enable', 'off');
ui = app.ResultsTabGroup.UserData;
ui.PanelRunButton = btn;
app.ResultsTabGroup.UserData = ui;
btn.Layout.Column = [1, 2];
status = uitextarea(g, 'Editable', 'off', 'Value', ...
    {'1. Select Model, then Inspect.', '2. Click Run circuit.'});
status.Layout.Column = [1, 2];
btn.ButtonPushedFcn = @(~, ~) onRun(app, fig, hField, tField, status);
end

function onRun(app, fig, hField, tField, status)
if ~isvalid(app)
    uialert(fig, 'The Circuit Inspector was closed.', 'No circuit');
    return
end
[ok, reason] = circuitEligibility(app);
if ~ok
    status.Value = {reason};
    return
end
[h, okH] = readNumber(hField.Value);
[time, okT] = readNumber(tField.Value);
if ~okH || ~okT
    uialert(fig, 'Time step and end time must be positive numbers, or blank.', 'Check the inputs');
    return
end
status.Value = {'Running...'};
drawnow
d = uiprogressdlg(fig, 'Title', 'Solving', 'Indeterminate', 'on');
cleanup = onCleanup(@() delete(d));
[ok, reason] = circuitEligibility(app, true);
if ~ok
    status.Value = {reason};
    return
end
results = runCircuit(app.NetlistTable.Data, 'h', h, 'time', time);
[~, model] = fileparts(app.ModelFile);
results.options.source = [model '.slx'];
clear cleanup
showResults(results);
assignin('base', 'results', results);
if results.ok
    status.Value = [{'Done. Results are in the workspace as "results".'}; results.messages(:)];
else
    status.Value = [{sprintf('Failed at the %s step:', results.stage)}; ...
        {results.error.message}; results.messages(:)];
end
end

function [v, ok] = readNumber(s)
s = strtrim(string(s));
ok = true;
v = [];
if s == ""
    return
end
v = str2double(s);
ok = isfinite(v) && v > 0;
end

function s = numText(v)
if isempty(v)
    s = '';
else
    s = sprintf('%g', v);
end
end
