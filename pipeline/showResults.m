function figs = showResults(results)
%SHOWRESULTS  Print and plot what runCircuit returned, with real labels.
%
%   figs = showResults(results)
%
%   Prints a summary in the Command Window, then draws:
%     - "Circuit response": node voltages and branch currents against time
%       (bar charts instead when the circuit has no C or L, since the DC
%       answer is the same at every time);
%     - "Sensitivities": dx/dp for every sensitivity parameter, one panel each.
%   Curves are labelled v(n2), i(L1), 1/R1, ... (never X1, X2).
%
%   Returns the figure handles (empty if the run failed).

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
figs(end + 1) = figure('Name', [name ': sensitivities'], 'NumberTitle', 'off');
tl = tiledlayout(figs(end), 'flow', 'TileSpacing', 'compact');
title(tl, ['Sensitivities dx/dp: ' name], 'Interpreter', 'none');
for k = 1:np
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

function u = unitOf(isVoltage)
if isVoltage
    u = 'V';
else
    u = 'A';
end
end
