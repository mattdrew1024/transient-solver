function [path, reason] = suggestSolverPath(T)
%SUGGESTSOLVERPATH  Choose the runSolver path (0-3) for a circuit table.
%
%   [path, reason] = suggestSolverPath(T)
%
%   T is the circuit table (needs a Type column). Paths (see solver_core/README.md):
%     0  linear, no capacitor or inductor
%     1  nonlinear, no capacitor or inductor
%     2  capacitor or inductor, linear
%     3  capacitor or inductor, nonlinear

if ~istable(T) || ~ismember('Type', T.Properties.VariableNames)
    error('suggestSolverPath:input', 'Expected a circuit table with a Type column.');
end
types = upper(string(T.Type));
hasStorage = any(types == "C" | types == "L");
hasNonlinear = any(types == "NL");
if hasStorage
    path = 2;
else
    path = 0;
end
if hasNonlinear
    path = path + 1;
end

storage = {'has no capacitor or inductor', 'has a capacitor or inductor'};
linearity = {'is linear', 'contains a nonlinear element'};
reason = sprintf('Path %d: the circuit %s and %s.', path, storage{hasStorage + 1}, linearity{hasNonlinear + 1});
end
