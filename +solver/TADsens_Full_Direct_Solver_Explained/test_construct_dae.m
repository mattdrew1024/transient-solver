% test_construct_dae.m
% Section 1 tests: already-stamped matrices -> DAE -> validation.
% Physical RC equation: C*dVc/dt + (Vc - Vin)/R = 0.

clear;
clc;

% STEP 1: Define nominal circuit parameters and simulation settings.
R = 1000;
C = 1e-6;
Vin = 1;
p = [R; C];

% STEP 2: Supply the ALREADY-STAMPED matrices from the stamping team.
% Cmat is the charge/storage matrix, Gmat is the conductance matrix.
Cmat = @(p,t) p(2);              % 1-by-1 storage matrix [C]
Gmat = @(p,t) 1/p(1);             % 1-by-1 conductance matrix [1/R]

% Parameter derivatives of the stamped matrices (one slice per parameter).
% p(1) = R, p(2) = C.
dCdp = @(p,t) reshape([0, 1],1,1,2);
dGdp = @(p,t) reshape([-1/p(1)^2, 0],1,1,2);

% STEP 3: Supply the remaining assembled non-storage/source terms.
% We place -Vin/R in f because it depends on the parameter R.
% The paper's b(t) is zero in this example.
offset = @(p,t) -Vin/p(1);
dOffsetdp = @(p,t) [Vin/p(1)^2, 0];
b_fun = @(t) 0;

% STEP 4: Package the supplied mathematical data.
model.mode = 'matrices';
model.n = 1;
model.p = p;
model.x0 = 0;
model.M0 = zeros(1,2);
model.h = 1e-5;
model.T = 1e-3;
model.Cmat = Cmat;
model.Gmat = Gmat;
model.dCdp = dCdp;
model.dGdp = dGdp;
model.offset = offset;
model.dOffsetdp = dOffsetdp;
model.b = b_fun;

% STEP 5: Construct and validate the DAE automatically.
options.checkDerivatives = true;
dae = construct_dae(model,options);

% STEP 6: Display the DAE values at a test point.
x_test = 0.5;
t_test = 0;
q_value = dae.q(x_test,dae.p,t_test);
f_value = dae.f(x_test,dae.p,t_test);
b_value = dae.b(t_test);
disp('q(x,p,t) ='); disp(q_value);
disp('f(x,p,t) ='); disp(f_value);
disp('b(t) ='); disp(b_value);

% STEP 7: Check that changing R changes the circuit equation.
p_new = [2000; C];
f_new = dae.f(x_test,p_new,t_test);
fprintf('f at R=1000: %.8g\n',f_value);
fprintf('f at R=2000: %.8g\n',f_new);
assert(abs(f_new - 0.5*f_value) < 1e-12);

% STEP 8: Test the alternative general-function input mode.
% The same physical circuit can be supplied as q, f and Jacobians.
functionModel = rmfield(model,{'Cmat','Gmat','dCdp','dGdp', ...
                               'offset','dOffsetdp'});
functionModel.mode = 'functions';
functionModel.q = @(x,p,t) p(2)*x;
functionModel.f = @(x,p,t) (x-Vin)/p(1);
functionModel.Cx = @(x,p,t) p(2);
functionModel.G = @(x,p,t) 1/p(1);
functionModel.Sq = @(x,p,t) [0,x];
functionModel.Sf = @(x,p,t) [-(x-Vin)/p(1)^2,0];
dae2 = construct_dae(functionModel,options);
assert(abs(dae2.q(x_test,p,t_test)-q_value)<1e-12);
assert(abs(dae2.f(x_test,p,t_test)-f_value)<1e-12);

disp('Both input modes produced the same RC DAE.');
