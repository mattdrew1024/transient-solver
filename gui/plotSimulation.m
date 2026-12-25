function plotSimulation(ax, res, view, signals)
%PLOTSIMULATION  Plot selected state or sensitivity rows on ax.
%   view is 'x(t)' or a sensitivity label from res.labels.
%   signals contains the selected names from res.names.

cla(ax);
if strcmp(view, 'x(t)')
    data = res.x;
    unit = res.units;
else
    m = find(strcmp(res.labels, view), 1);
    if isempty(m)
        error('plotSimulation:view', 'Unknown view "%s".', view);
    end
    data = res.M{m};
    unit = repmat({''}, 1, numel(res.names));
end
idx = find(ismember(res.names, cellstr(signals)));

hold(ax, 'on');
for k = idx(:)'
    plot(ax, res.t, data(k, :), 'DisplayName', res.names{k});
end
hold(ax, 'off');
grid(ax, 'on');
xlabel(ax, 't (s)');
ylabel(ax, axisLabel(view, unit(idx)), 'Interpreter', 'none');

ttl = sprintf('Solver path %d, h = %g s', res.path, res.h);
if ~res.isMock && res.path >= 2
    ttl = sprintf('Path %d | partial output to %.6g s', res.path, res.t(end));
    if ~strcmp(view, 'x(t)')
        ttl = [ttl ' | unverified sensitivity'];
    end
end
if res.isMock
    ttl = ['MOCK DATA (test only) - ' ttl];
end
title(ax, ttl, 'Interpreter', 'none');

if isempty(idx)
    legend(ax, 'off');
    return
end
shown = data(idx, :);
lo = min(shown(:));
hi = max(shown(:));
if hi - lo <= 1e-12 * max(1, abs(hi))
    pad = max(0.1 * abs(hi), 1e-3);
    ylim(ax, [lo - pad, hi + pad]);
else
    ylim(ax, 'auto');
end
lg = legend(ax, 'show');
lg.Interpreter = 'none';
end

function txt = axisLabel(view, units)
if ~strcmp(view, 'x(t)')
    txt = view;
    return
end
u = unique(units);
if isequal(u, {'V'})
    txt = 'Voltage (V)';
elseif isequal(u, {'A'})
    txt = 'Current (A)';
else
    txt = 'Voltage (V) / current (A)';
end
end
