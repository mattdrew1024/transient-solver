% test_backward_euler.m
% Section 3: Test Backward Euler formation with the TADsens RC circuit.
% No circuit stamping or transient solver is performed in this test.

clear;
clc;

% STEP 1: Define the RC example parameters.
R = 1000;
C = 1e-6;
Vin = 1;
p = [R; C];

% STEP 2: Supply the already-assembled DAE to Section 1.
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

dae = construct_dae(model);

% STEP 3: Check initial conditions using Section 2.
initialOptions.initialMode = 'fixed';
initial = validate_initial_conditions(dae,initialOptions);

% STEP 4: Choose the first timestep and a trial capacitor voltage.
k = 1;
xPrevious = initial.x0;
xTrial = 0;

% STEP 5: Construct the Backward Euler residual and Jacobian.
options.checkJacobian = true;
step = construct_backward_euler(dae,xPrevious,xTrial,k,options);

fprintf('\nPhysical RC example, first timestep:\n');
fprintf('Trial voltage: %.9f V\n',xTrial);
fprintf('Residual F: %.9e\n',step.F);
fprintf('Jacobian J: %.9e\n',step.J);

% At xTrial=0: F=-Vin/R and J=C/h+1/R.
assert(abs(step.F + Vin/R) < 1e-12, 'Incorrect RC residual.');
assert(abs(step.J - (C/model.h+1/R)) < 1e-12, 'Incorrect RC Jacobian.');

% STEP 6: Evaluate the residual at the known first-step BE solution.
% This reference is only for testing Section 3, not part of its solver.
xBE = (C/model.h*xPrevious + Vin/R)/(C/model.h+1/R);
stepAtSolution = construct_backward_euler(dae,xPrevious,xBE,k,options);
assert(abs(stepAtSolution.F) < 1e-11, ...
    'Residual should vanish at the known Backward Euler solution.');
fprintf('Reference BE voltage: %.9f V\n',xBE);
fprintf('Residual at reference solution: %.3e\n',stepAtSolution.F);

% STEP 7: Repeat the test for the paper's two-state RC DAE.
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
initial = validate_initial_conditions(dae,initialOptions);

xTrial = [0;0];
step = construct_backward_euler(dae,initial.x0,xTrial,1,options);

expectedF = [-Vin/R; -model.h/(R*C)];
expectedJ = [C/model.h+1/R,0;0,1];
assert(norm(step.F-expectedF,inf)<1e-11, 'Incorrect two-state residual.');
assert(norm(step.J-expectedJ,inf)<1e-11, 'Incorrect two-state Jacobian.');

% STEP 8: Evaluate the two-state residual at its known BE solution.
xBE2 = [xBE; model.h/(R*C)];
stepAtSolution = construct_backward_euler(dae,initial.x0,xBE2,1,options);
assert(norm(stepAtSolution.F,inf)<1e-11, ...
    'Two-state residual should vanish at the reference solution.');

fprintf('\nTwo-state RC residual and Jacobian checks passed.\n');
fprintf('All Section 3 tests passed.\n');
