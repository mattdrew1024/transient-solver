function scale = paramScale(model, T)
%PARAMSCALE  Turns the hand-worked d/dg answers into the stamper's d/dR.
%
%   scale = paramScale(model, T)
%
%   The hand-worked references use the conductance g = 1/R for resistors,
%   while solver.build_mna uses p = R. By the chain rule
%   d/dR = d/dg * dg/dR = d/dg * (-1/R^2). C and L need no change.

isR = ismember(string(model.params(:)), T.Designator(upper(T.Type) == "R"));
scale = ones(numel(model.p), 1);
scale(isR) = -1 ./ model.p(isR).^2;
end
