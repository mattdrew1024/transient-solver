function summary = runAllTests(varargin)
%RUNALLTESTS  Every saved test, as run by main('test').
%
%   summary = runAllTests()
%   summary = runAllTests('UpdateBaselines', true)   % accept the current answers
%
%   1. Stamping:        solver.build_mna's model against four circuits
%                       stamped by hand (test_build_mna).
%   2. Known circuits:  ten textbook circuits; stamps, x(t) and dx/dp are
%                       checked against hand-worked answers (test_known_circuits).
%   3. GUI logic:       input checks, labels and plots of the Simulate tab
%                       (runSimulationLogicTests).
%   4. Baselines:       every circuit CSV in tests/ is run through runCircuit
%                       and compared with the answer saved in
%                       tests/golden_reference/ the last time a change was
%                       accepted. Any change in an answer shows up here, even
%                       for circuits without a known answer.
%
%   Rule (workflow doc, section 6): run this before opening a pull request
%   and paste the summary into the PR. Update the baselines only on purpose,
%   in their own PR, and say why.

p = inputParser;
addParameter(p, 'UpdateBaselines', false);
parse(p, varargin{:});
update = logical(p.Results.UpdateBaselines);

here = fileparts(mfilename('fullpath'));
rows = cell(0, 3);

% ---- 1 to 3
r1 = test_build_mna();
rows(end + 1, :) = {'Stamping', verdict(r1.Status), countText(r1.Status)};
r2 = test_known_circuits();
st = [r2.Stamp; r2.Response; r2.Sensitivity];
rows(end + 1, :) = {'Known circuits (10)', verdict(st), countText(st)};

addpath(fullfile(fileparts(here), 'gui', 'tests'));
r3 = runSimulationLogicTests();
rows(end + 1, :) = {'GUI logic', verdict(r3.Status), countText(r3.Status)};

% ---- 4
r4 = checkBaselines(here, update);
rows(end + 1, :) = {'Baselines (tests/golden_reference)', verdict(r4.Status), countText(r4.Status)};

summary = cell2table(rows, 'VariableNames', {'Suite', 'Result', 'Counts'});
fprintf('\n================ main(''test'') summary ================\n');
disp(summary)
failed = r2(r2.Response == "FAIL" | r2.Stamp == "FAIL" | r2.Sensitivity == "FAIL", :);
for k = 1:height(failed)
    fprintf('  Known circuit %s: %s\n', string(failed.Circuit(k)), string(failed.Notes(k)));
end
failed = r3(r3.Status == "FAIL", :);
for k = 1:height(failed)
    fprintf('  GUI logic, %s: %s\n', failed.Test(k), failed.Detail(k));
end
changed = r4(~ismember(r4.Status, ["PASS", "SAVED"]), :);
for k = 1:height(changed)
    fprintf('  Baseline %s: %s %s\n', changed.Circuit(k), changed.Status(k), changed.Notes(k));
end
end


% ======================================================================

function r = checkBaselines(here, update)
refDir = fullfile(here, 'golden_reference');
files = [dir(fullfile(here, '*.csv')); dir(fullfile(here, 'circuits', '**', '*.csv'))];
rows = cell(0, 3);
for f = files'
    file = fullfile(f.folder, f.name);
    rel = erase(file, [here filesep]);
    key = matlab.lang.makeValidName(erase(rel, '.csv'));
    refFile = fullfile(refDir, [key '.mat']);

    if isfile(refFile)
        ref = load(refFile);
        res = runCircuit(file, 'h', ref.h, 'time', ref.time);
    else
        ref = [];
        res = runCircuit(file);
    end

    if update
        saveBaseline(refFile, res);
        rows(end + 1, :) = {rel, "SAVED", string(okText(res))}; %#ok<AGROW>
        continue
    end
    if isempty(ref)
        rows(end + 1, :) = {rel, "NEW", "no baseline yet: run main('test', 'UpdateBaselines', true)"}; %#ok<AGROW>
        continue
    end
    [status, note] = compareToBaseline(res, ref);
    rows(end + 1, :) = {rel, status, note}; %#ok<AGROW>
end
r = cell2table(rows, 'VariableNames', {'Circuit', 'Status', 'Notes'});
r.Circuit = string(r.Circuit);
r.Status = string(r.Status);
r.Notes = string(r.Notes);
end

function saveBaseline(refFile, res)
if ~isfolder(fileparts(refFile)), mkdir(fileparts(refFile)); end
b.ok = res.ok;
b.message = okText(res);
b.h = res.options.h;
b.time = res.options.time;
if isempty(b.h)
    % failed before a step was chosen: rerun with the same automatic choice
    b.h = [];
    b.time = [];
end
b.t = res.t;
b.x = res.x;
b.M = res.M;
b.names = res.names;
b.params = res.params;
b.savedOn = char(datetime('now', 'Format', 'yyyy-MM-dd HH:mm'));
b.release = version('-release');
save(refFile, '-struct', 'b');
end

function [status, note] = compareToBaseline(res, ref)
tol = 1e-9;
if ~ref.ok && ~res.ok
    status = "PASS";
    note = "still fails the same way: " + string(okText(res));
    return
end
if ref.ok && ~res.ok
    status = "FAIL";
    note = "worked before, now fails: " + string(okText(res));
    return
end
if ~ref.ok && res.ok
    status = "CHANGED";
    note = "failed before, now works: update the baseline if the answer is right";
    return
end
if ~isequal(res.names, ref.names) || ~isequal(res.params, ref.params) || ~isequal(size(res.x), size(ref.x))
    status = "CHANGED";
    note = "different unknowns, parameters or time points";
    return
end
ex = relErr(res.x, ref.x);
eM = 0;
for k = 1:numel(ref.M)
    eM = max(eM, relErr(res.M{k}, ref.M{k}));
end
if ex <= tol && eM <= tol
    status = "PASS";
    note = sprintf("x and M match (max relative difference %.1g)", max(ex, eM));
else
    status = "CHANGED";
    note = sprintf("x differs by %.3g, M by %.3g (relative to their largest value)", ex, eM);
end
end

function e = relErr(a, b)
e = max(abs(a(:) - b(:))) / max(1e-300, max(abs(b(:))));
if isempty(e), e = 0; end
end

function s = okText(res)
if res.ok
    s = 'solved';
else
    s = sprintf('%s step: %s', res.stage, res.error.message);
end
end

function v = verdict(statuses)
statuses = string(statuses);
if any(statuses == "FAIL")
    v = "FAIL";
elseif any(statuses == "CHANGED")
    v = "CHANGED";
elseif any(statuses == "NEW")
    v = "NEW";
else
    v = "PASS";
end
end

function s = countText(statuses)
statuses = string(statuses(:));
[u, ~, j] = unique(statuses);
c = accumarray(j, 1);
s = strjoin(compose('%d %s', c, u), ', ');
end
