function figs = plot_tadsens_results(result, options)
% PLOT_TADSENS_RESULTS  Plot nominal states and direct sensitivities.
%
% PURPOSE:
%   Display the output of Sections 1-9 without changing solver mathematics.
%   One figure shows all nominal states; one figure per parameter shows
%   the sensitivities of every state with respect to that parameter.
%
% INPUTS:
%   result  - Output structure from run_tadsens_direct.
%   options - Optional structure:
%       stateNames      cell array/string array of n names (default x1, x2,...)
%       parameterNames  cell array/string array of np names (default p1,...)
%       timeScale       multiplier for time axis (default 1)
%       timeUnit        displayed time unit (default 's')
%       visible         'on' or 'off' (default 'on')
%       saveFolder      optional folder for PNG figures (default '')
%
% OUTPUT:
%   figs.nominal      handle to nominal response figure
%   figs.sensitivity  1 x np vector of sensitivity figure handles
%
% USAGE:
%   result = run_tadsens_direct(model, opts);
%   figs = plot_tadsens_results(result, struct('timeScale',1e3,'timeUnit','ms'));

    % STEP 1: Read and validate the solver outputs.
    if nargin < 2, options = struct(); end
    assert(isstruct(options) && isscalar(options), 'options must be a scalar structure.');
    assert(isstruct(result) && all(isfield(result, {'t','X','M'})), ...
        'result must contain t, X, and M from run_tadsens_direct.');
    t = result.t(:).';
    X = result.X;
    M = result.M;
    assert(isnumeric(t) && isvector(t) && all(isfinite(t)), 'Invalid time vector.');
    assert(isnumeric(X) && ismatrix(X) && all(isfinite(X(:))), 'Invalid nominal states.');
    n = size(X,1);
    nt = numel(t);
    assert(size(X,2) == nt, 'X must have one column per time value.');
    assert(isnumeric(M) && ndims(M) <= 3 && size(M,1) == n && ...
        size(M,3) == nt && all(isfinite(M(:))), ...
        'M must be n x np x number-of-times, with finite entries.');
    np = size(M,2);
    assert(np >= 1, 'At least one parameter is required.');

    % STEP 2: Set readable labels and plotting preferences.
    stateNames = getSetting(options,'stateNames',arrayfun(@(k)sprintf('x%d',k),1:n,'UniformOutput',false));
    parameterNames = getSetting(options,'parameterNames',arrayfun(@(k)sprintf('p%d',k),1:np,'UniformOutput',false));
    stateNames = cellstr(stateNames);
    parameterNames = cellstr(parameterNames);
    assert(numel(stateNames) == n, 'stateNames must contain n labels.');
    assert(numel(parameterNames) == np, 'parameterNames must contain np labels.');
    timeScale = getSetting(options,'timeScale',1);
    timeUnit = char(getSetting(options,'timeUnit','s'));
    visible = char(getSetting(options,'visible','on'));
    saveFolder = char(getSetting(options,'saveFolder',''));
    validateattributes(timeScale,{'numeric'},{'scalar','real','finite','positive'});
    assert(any(strcmp(visible,{'on','off'})), 'visible must be on or off.');
    if ~isempty(saveFolder) && ~exist(saveFolder,'dir'), mkdir(saveFolder); end
    timeAxis = t*timeScale;

    % STEP 3: Plot the nominal state history x(t).
    figs.nominal = figure('Name','TADsens - Nominal States','Visible',visible);
    plot(timeAxis, X.','LineWidth',1.5);
    grid on;
    xlabel(sprintf('Time (%s)',timeUnit));
    ylabel('Nominal circuit state x(t)');
    title('Nominal Circuit Response');
    legend(stateNames,'Location','best');
    if ~isempty(saveFolder)
        saveas(figs.nominal,fullfile(saveFolder,'nominal_response.png'));
    end

    % STEP 4: Plot the sensitivity history M(:,j,t) for every parameter.
    figs.sensitivity = gobjects(1,np);
    for j = 1:np
        figs.sensitivity(j) = figure('Name',sprintf('TADsens - Parameter %d',j),'Visible',visible);
        sensitivities = reshape(M(:,j,:),n,nt);
        plot(timeAxis,sensitivities.','LineWidth',1.5);
        grid on;
        xlabel(sprintf('Time (%s)',timeUnit));
        ylabel(sprintf('Sensitivity dx/d%s',parameterNames{j}));
        title(sprintf('Direct Sensitivity to %s',parameterNames{j}));
        legend(stateNames,'Location','best');
        if ~isempty(saveFolder)
            saveas(figs.sensitivity(j),fullfile(saveFolder,sprintf('sensitivity_parameter_%d.png',j)));
        end
    end

    % STEP 5: Display the final sensitivity matrix in the command window.
    fprintf('\nFinal sensitivity matrix M(T), rows=states, columns=parameters:\n');
    disp(result.M(:,:,end));
end

function value = getSetting(options,name,defaultValue)
% HELPER FUNCTION: Read a plotting option or return its default.
    if isfield(options,name), value=options.(name); else, value=defaultValue; end
end
