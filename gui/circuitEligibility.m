function [ok, reason] = circuitEligibility(app, recheck)
%CIRCUITELIGIBILITY Check that the current inspection can be used by the solver.
if nargin < 2
    recheck = false;
end
ok = false;
report = app.Report;
if isempty(report)
    reason = 'Inspect a model first.';
    return
end
warnings = report.Warnings;
% Solver Configuration is required by Simscape, but it is not a solver stamp.
blocked = strcmp(warnings.Severity, 'ERROR') & ...
    ~strcmp(warnings.Code, 'NO_SOLVER_CONFIGURATION');
if any(blocked)
    reason = sprintf('See Warnings. %s', warnings.Message{find(blocked, 1)});
    return
end
stamp = circuitModelStamp(app.ModelFile);
model = report.Summary.Model{1};
if isempty(stamp) || ~isequal(stamp, report.SourceStamp) || ...
        (bdIsLoaded(model) && (strcmp(get_param(model, 'Dirty'), 'on') || ...
        ~isequal(stamp, circuitModelStamp(get_param(model, 'FileName')))))
    reason = 'The model changed after inspection. Save it and inspect again.';
    return
end
T = app.NetlistTable.Data;
if isempty(T) || ~all(ismember({'Type', 'NodePos', 'NodeNeg'}, T.Properties.VariableNames))
    reason = 'The Netlist tab has no usable circuit rows.';
    return
end
if any(strip(string(T.NodePos)) == "?" | strip(string(T.NodeNeg)) == "?")
    reason = 'The Netlist has an unconnected terminal ("?"). Connect it in the model and inspect again.';
    return
end
if recheck
    for k = 1:size(report.LibraryStamps, 1)
        name = report.LibraryStamps{k, 1};
        previous = report.LibraryStamps{k, 2};
        file = which(name);
        if bdIsLoaded(name)
            file = get_param(name, 'FileName');
            if strcmp(get_param(name, 'Dirty'), 'on')
                reason = sprintf('Save library "%s" and inspect the model again.', name);
                return
            end
        end
        if isempty(previous) || ~isequal(previous, circuitModelStamp(file))
            reason = sprintf('Library "%s" changed or is unavailable. Reopen the model and inspect again.', name);
            return
        end
    end

    % Compare the extracted values, preserving edits made in the Netlist tab.
    try
        current = inspectCircuit(app.ModelFile, '', 'CloseModel', true);
    catch ME
        reason = sprintf('Could not verify the circuit. Inspect the model again. %s', ME.message);
        return
    end
    if ~isequaln(current.Netlist, report.Netlist) || ~isequaln(current.Warnings, warnings)
        reason = 'The circuit or its parameter values changed. Inspect the model again.';
        return
    end
end
ok = true;
reason = '';
end
