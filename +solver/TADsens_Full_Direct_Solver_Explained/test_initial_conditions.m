% test_initial_conditions.m
% Section 2: Verify initial state and initial sensitivity consistency.

clear;
clc;

% STEP 1: Define nominal RC values.
R = 1000;
C = 1e-6;
Vin = 1;
p = [R; C];

% STEP 2: Provide the assembled physical RC DAE.
% C*dVc/dt + (Vc-Vin)/R = 0.
model.mode = 'functions';
model.n = 1;
model.p = p;
model.x0 = 0;
model.M0 = zeros(1,2);
model.h = 1e-5;
model.T = 1e-3;
model.q = @(x,p,t) p(2)*x;
model.f = @(x,p,t) (x-Vin)/p(1);
model.b = @(t) 0;
model.Cx = @(x,p,t) p(2);
model.G = @(x,p,t) 1/p(1);
model.Sq = @(x,p,t) [0,x];
model.Sf = @(x,p,t) [-(x-Vin)/p(1)^2,0];

% STEP 3: Verify fixed initial conditions (x0=0, M0=0).
dae = construct_dae(model);
options.initialMode = 'fixed';
initial = validate_initial_conditions(dae,options);
disp('Physical RC initial state:');
disp(initial.x0);
disp('Physical RC initial sensitivity:');
disp(initial.M0);

% STEP 4: Test the paper's two-state RC example.
% Algebraic equation: x2-t/(R*C)=0.
model.n = 2;
model.x0 = [0;0];
model.M0 = zeros(2,2);
model.q = @(x,p,t) [p(2)*x(1);0];
model.f = @(x,p,t) [(x(1)-Vin)/p(1); x(2)-t/(p(1)*p(2))];
model.b = @(t) [0;0];
model.Cx = @(x,p,t) [p(2),0;0,0];
model.G = @(x,p,t) [1/p(1),0;0,1];
model.Sq = @(x,p,t) [0,x(1);0,0];
model.Sf = @(x,p,t) [-(x(1)-Vin)/p(1)^2,0; ...
                      t/(p(1)^2*p(2)),t/(p(1)*p(2)^2)];
dae = construct_dae(model);
initial = validate_initial_conditions(dae,options);
disp('Two-state RC initial conditions passed.');

% STEP 5: Deliberately violate the algebraic state equation.
model.x0 = [0;1];
dae = construct_dae(model);
try
    validate_initial_conditions(dae,options);
    error('Test failed: inconsistent algebraic initial state was accepted.');
catch ME
    if contains(ME.message,'Initial state is inconsistent')
        disp('Correctly rejected inconsistent algebraic initial state.');
    else
        rethrow(ME);
    end
end

% STEP 6: Deliberately supply a nonzero M0 for a fixed initial state.
model.x0 = [0;0];
model.M0 = [0.1,0;0,0];
dae = construct_dae(model);
try
    validate_initial_conditions(dae,options);
    error('Test failed: incorrect fixed-state M0 was accepted.');
catch ME
    if contains(ME.message,'Fixed initial state requires')
        disp('Correctly rejected nonzero M0 for fixed initial state.');
    else
        rethrow(ME);
    end
end

% STEP 7: Test a parameter-dependent initial voltage.
% Example: x0(p) = 0.2 + 100*C, so dx0/dC = 100.
model.n = 1;
model.x0 = 0.2+100*C;
model.M0 = [0,100];
model.q = @(x,p,t) p(2)*x;
model.f = @(x,p,t) (x-Vin)/p(1);
model.b = @(t) 0;
model.Cx = @(x,p,t) p(2);
model.G = @(x,p,t) 1/p(1);
model.Sq = @(x,p,t) [0,x];
model.Sf = @(x,p,t) [-(x-Vin)/p(1)^2,0];
dae = construct_dae(model);
options.initialMode = 'function';
options.initialStateFunction = @(p) 0.2+100*p(2);
options.initialSensitivityFunction = @(p) [0,100];
initial = validate_initial_conditions(dae,options);
disp('Parameter-dependent initial sensitivity passed.');

% STEP 8: Check that a wrong parameter-dependent M0 is rejected.
model.M0 = [0,0];
dae = construct_dae(model);
try
    validate_initial_conditions(dae,options);
    error('Test failed: incorrect parameter-dependent M0 was accepted.');
catch ME
    if contains(ME.message,'M0 disagrees')
        disp('Correctly rejected incorrect parameter-dependent M0.');
    else
        rethrow(ME);
    end
end

% STEP 9: Test the finite-difference initial sensitivity calculation.
model.M0 = [0,100];
dae = construct_dae(model);
options = rmfield(options,'initialSensitivityFunction');
initial = validate_initial_conditions(dae,options);
disp('Finite-difference initial sensitivity check passed.');

fprintf('All Section 2 tests completed.\n');
