function figs = showResults(results, varargin)
%SHOWRESULTS  Print and plot what runCircuit returned, with real labels.
%
%   figs = showResults(results)
%   figs = showResults(results, 'Sensitivity', 'raw')
%
%   Prints a summary in the Command Window, then draws:
%     - "Circuit response": node voltages and branch currents against time
%       (bar charts instead when the circuit has no C or L, since the DC
%       answer is the same at every time);
%     - "What if a part is 1% bigger?": for every sensitivity parameter, how
%       much each node voltage changes when that part's value (R, C or L
%       itself, not 1/R) is increased by 1%. Positive means the voltage goes
%       up. This is the "volts per percent" view used in the adjoint
%       sensitivity paper (Fig. 2), and needs no maths to read.
%   'Sensitivity', 'raw' plots the solver's dx/dp instead (for R, p = 1/R),
%   which is what results.M holds.
%
%   Curves are labelled v(n2), i(L1), R1, ... (never X1, X2).
%   Returns the figure handles (empty if the run failed).

ip = inputParser;
addParameter(ip, 'Sensitivity', 'percent', @(s) any(strcmpi(s, {'percent', 'raw'})));
parse(ip, varargin{:});
percentView = strcmpi(ip.Results.Sensitivity, 'percent');

figs = gobjects(0);
name = results.options.source;
if isempty(name) || strcmp(name, 'table')
    name = 'circuit';
else
    [~, name] = fileparts(name);
end

fprintf('\n=== %s ===\n', name);
for k = 1:numel(results.messages)
    fprintf('  %s\n', results.messages{k});
end
if ~results.ok
    fprintf(2, '  Stopped at the %s step: %s\n', results.stage, results.error.message);
    return
end

names = string(results.names);
isV = startsWith(names, "v(");
dc = results.mna.path < 2;
final = results.x(:, end);
fprintf('  h = %.4g s, end time = %.4g s, %d unknowns, %d sensitivity parameters\n', ...
    results.options.h, results.options.time, numel(names), numel(results.params));
if dc
    fprintf('  DC solution:\n');
else
    fprintf('  Values at t = %.4g s:\n', results.t(end));
end
for k = 1:numel(names)
    fprintf('    %-12s %12.6g %s\n', names(k), final(k), unitOf(isV(k)));
end

% ---- response
figs(end + 1) = figure('Name', [name ': circuit response'], 'NumberTitle', 'off');
tl = tiledlayout(figs(end), 'vertical', 'TileSpacing', 'compact');
title(tl, ['Circuit response: ' name], 'Interpreter', 'none');
groups = {isV, ~isV};
labels = {'Node voltage (V)', 'Branch current (A)'};
for g = 1:2
    rows = find(groups{g});
    if isempty(rows), continue, end
    ax = nexttile(tl);
    if dc
        bar(ax, categorical(names(rows), names(rows)), final(rows));
        ylabel(ax, labels{g});
    else
        plot(ax, results.t, results.x(rows, :), 'LineWidth', 1.2);
        xlabel(ax, 't (s)');
        ylabel(ax, labels{g});
        legend(ax, names(rows), 'Interpreter', 'none', 'Location', 'best');
    end
    grid(ax, 'on');
end

% ---- sensitivities
np = numel(results.params);
if np == 0
    return
end
if percentView
    figs(end + 1) = percentFigure(results, name, names, isV, dc);
    printPercentSummary(results, names, isV, dc);
else
    figs(end + 1) = rawFigure(results, name, names, dc);
end
end


% ======================================================================

function fig = percentFigure(results, name, names, isV, dc)
% "What if a part is 1% bigger?": one panel per part, node voltages only
% (currents have different units; they are in results.M).
fig = figure('Name', [name ': what if a part is 1% bigger'], 'NumberTitle', 'off');
tl = tiledlayout(fig, 'flow', 'TileSpacing', 'compact');
title(tl, sprintf('%s: change in each voltage when one part is made 1%% bigger', name), ...
    'Interpreter', 'none');
subtitle(tl, 'Positive: the voltage goes up.  Negative: it goes down.  Zero: that part has no effect then.');
rows = find(isV);
for k = 1:numel(results.params)
    [d, value, unit, ok] = partValue(results, k);
    ax = nexttile(tl);
    if ~ok
        text(ax, 0.5, 0.5, sprintf('No value found for %s', d), 'HorizontalAlignment', 'center');
        axis(ax, 'off');
        continue
    end
    dV = percentChange(results, k, value);
    % Leave out voltages this part never changes (e.g. a node held by a
    % source), and say so under the panel title.
    moves = rows(max(abs(dV(rows, :)), [], 2) > 1e-12*max(1, max(abs(dV(:)))));
    still = setdiff(rows, moves);
    if isempty(moves)
        text(ax, 0.5, 0.5, 'No node voltage changes', 'HorizontalAlignment', 'center', ...
            'Units', 'normalized');
    elseif dc
        bar(ax, categorical(names(moves), names(moves)), dV(moves, end));
    else
        plot(ax, results.t, dV(moves, :), 'LineWidth', 1.3);
        xlabel(ax, 't (s)');
        legend(ax, names(moves), 'Interpreter', 'none', 'Location', 'best');
    end
    yline(ax, 0, ':', 'HandleVisibility', 'off');
    title(ax, sprintf('%s = %s, made 1%% bigger', d, engText(value, unit)), 'Interpreter', 'none');
    if ~isempty(still)
        subtitle(ax, "Unchanged: " + strjoin(names(still), ", "), 'Interpreter', 'none');
    end
    ylabel(ax, 'Change in voltage (V)');
    grid(ax, 'on');
end
end

function printPercentSummary(results, names, isV, dc)
% One line per part: the biggest change it causes, and when.
fprintf('  If one part is made 1%% bigger:\n');
for k = 1:numel(results.params)
    [d, value, unit, ok] = partValue(results, k);
    if ~ok, continue, end
    dV = percentChange(results, k, value);
    dV(~isV, :) = 0;
    [m, idx] = max(abs(dV(:)));
    if m == 0
        fprintf('    %-6s (%s): no node voltage changes\n', d, engText(value, unit));
        continue
    end
    [r, c] = ind2sub(size(dV), idx);
    if dc
        when = '';
    else
        when = sprintf(' at t = %.3g s', results.t(c));
    end
    fprintf('    %-6s (%s): %s changes by at most %+.3g V%s\n', ...
        d, engText(value, unit), names(r), dV(r, c), when);
end
end

function dV = percentChange(results, k, value)
% The solver's parameter is p = 1/R for a resistor and p = 1/L for an
% inductor when its label starts with "1/", else the value itself.
%   value itself:  dx per 1% of X = (X/100) dx/dX
%   p = 1/X:       dx/dX = -dx/dp / X^2, so dx per 1% = -(1/(100 X)) dx/dp
if startsWith(results.params{k}, '1/')
    dV = -results.M{k}/(100*value);
else
    dV = results.M{k}*value/100;
end
end

function [d, value, unit, ok] = partValue(results, k)
d = erase(string(results.params{k}), "1/");
T = results.circuit;
row = find(T.Designator == d, 1);
value = NaN;
unit = '';
ok = false;
if isempty(row), return, end
value = str2double(T.Value(row));
units = struct('R', 'Ω', 'C', 'F', 'L', 'H');
type = char(upper(T.Type(row)));
if isfield(units, type), unit = units.(type); end
ok = isfinite(value) && value ~= 0;
d = char(d);
end

function fig = rawFigure(results, name, names, dc)
fig = figure('Name', [name ': sensitivities'], 'NumberTitle', 'off');
tl = tiledlayout(fig, 'flow', 'TileSpacing', 'compact');
title(tl, ['Sensitivities dx/dp: ' name], 'Interpreter', 'none');
for k = 1:numel(results.params)
    ax = nexttile(tl);
    Mk = results.M{k};
    if dc
        bar(ax, categorical(names, names), Mk(:, end));
    else
        plot(ax, results.t, Mk, 'LineWidth', 1.1);
        xlabel(ax, 't (s)');
        legend(ax, names, 'Interpreter', 'none', 'Location', 'best');
    end
    title(ax, sprintf('p = %s', results.params{k}), 'Interpreter', 'none');
    ylabel(ax, 'dx/dp');
    grid(ax, 'on');
end
end

function s = engText(v, unit)
% 1000 -> '1 kΩ', 1e-3 -> '1 mF'
prefixes = {'p', 'n', 'µ', 'm', '', 'k', 'M', 'G'};
e = floor(log10(abs(v))/3);
e = min(max(e, -4), 3);
s = sprintf('%g %s%s', v/10^(3*e), prefixes{e + 5}, unit);
end

function u = unitOf(isVoltage)
if isVoltage
    u = 'V';
else
    u = 'A';
end
end
