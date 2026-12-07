% test_nominal_transient.m
% Section 4 tests: single RC, two-node RC, nonlinear DAE and failure case.
clear; clc;

% TEST 1: One-state RC. Compare against exact Backward Euler recursion.
R=1000; C=1e-6; Vin=1; h=1e-5; T=1e-3;
model=struct();
model.mode='matrices'; model.n=1; model.p=[R;C];
model.x0=0; model.M0=zeros(1,2); model.h=h; model.T=T;
model.Cmat=@(p,t) p(2);
model.Gmat=@(p,t) 1/p(1);
model.dCdp=@(p,t) reshape([0,1],[1,1,2]);
model.dGdp=@(p,t) reshape([-1/p(1)^2,0],[1,1,2]);
model.offset=@(p,t) -Vin/p(1);
model.dOffsetdp=@(p,t) [Vin/p(1)^2,0];
model.b=@(t) 0;
dae=construct_dae(model);
initial=validate_initial_conditions(dae,struct('initialMode','fixed'));
sol=solve_nominal_transient(dae,initial);
a=C/(C+h/R);
reference=Vin*(1-a.^(0:dae.N));
assert(max(abs(sol.X-reference))<1e-10,'RC BE reference mismatch.');
fprintf('TEST 1 passed: RC final voltage = %.9f V\n',sol.xFinal);

% TEST 2: Two-node RC ladder with 4 parameters, linear matrix mode.
R1=1000; R2=2000; C1=1e-6; C2=2e-6;
model.n=2; model.p=[R1;R2;C1;C2];
model.x0=[0;0]; model.M0=zeros(2,4);
model.Cmat=@(p,t) diag(p(3:4));
model.Gmat=@(p,t) [1/p(1)+1/p(2),-1/p(2); ...
                    -1/p(2),1/p(2)];
model.dCdp=@(p,t) cat(3,zeros(2),zeros(2), ...
    diag([1,0]),diag([0,1]));
model.dGdp=@(p,t) cat(3, ...
    [-1/p(1)^2,0;0,0], ...
    [-1/p(2)^2,1/p(2)^2;1/p(2)^2,-1/p(2)^2], ...
    zeros(2),zeros(2));
model.offset=@(p,t) [-Vin/p(1);0];
model.dOffsetdp=@(p,t) [Vin/p(1)^2,0,0,0;0,0,0,0];
model.b=@(t) [0;0];
dae=construct_dae(model);
initial=validate_initial_conditions(dae,struct('initialMode','fixed'));
sol=solve_nominal_transient(dae,initial);
assert(isequal(size(sol.X),[2,dae.N+1]),'Incorrect state dimensions.');
assert(all(sol.xFinal>=0) && all(sol.xFinal<=Vin), ...
    'Two-node voltage outside physical bounds.');
assert(sol.xFinal(1)>sol.xFinal(2), ...
    'Two-node ladder voltage ordering incorrect.');
assert(sol.maxResidual<1e-8,'Two-node residual too large.');
fprintf('TEST 2 passed: two-node RC final voltages = %.7f, %.7f V\n', ...
    sol.xFinal(1),sol.xFinal(2));

% TEST 2B: Sparse two-node system must match dense results.
% Reuse the same model but supply sparse stamped C and G.
referenceDense=sol.X;
model.Cmat=@(p,t) sparse(diag(p(3:4)));
model.Gmat=@(p,t) sparse([1/p(1)+1/p(2),-1/p(2); ...
                         -1/p(2),1/p(2)]);
dae=construct_dae(model);
initial=validate_initial_conditions(dae,struct('initialMode','fixed'));
sol=solve_nominal_transient(dae,initial);
assert(max(abs(sol.X(:)-referenceDense(:)))<1e-9, ...
    'Sparse and dense transient results disagree.');
fprintf('TEST 2B passed: sparse and dense results agree.\n');

% TEST 3: Nonlinear scalar DAE: dx/dt + x + x^3 - 1 = 0.
% Independent of RC model. Check numerical BE residual at all timesteps.
model=struct();
model.mode='functions'; model.n=1; model.p=1;
model.x0=0; model.M0=0; model.h=0.05; model.T=1;
model.q=@(x,p,t) x;
model.f=@(x,p,t) x+x.^3-p;
model.b=@(t) 0;
model.Cx=@(x,p,t) 1;
model.G=@(x,p,t) 1+3*x.^2;
model.Sq=@(x,p,t) 0;
model.Sf=@(x,p,t) -1;
dae=construct_dae(model);
initial=validate_initial_conditions(dae,struct('initialMode','fixed'));
sol=solve_nominal_transient(dae,initial);
assert(all(diff(sol.X)>0),'Nonlinear solution must increase.');
assert(sol.xFinal>0 && sol.xFinal<1,'Nonlinear final state outside bounds.');
for k=1:dae.N
    step=construct_backward_euler(dae,sol.X(:,k),sol.X(:,k+1),k);
    assert(norm(step.F,inf)<1e-8,'Nonlinear BE residual not satisfied.');
end
fprintf('TEST 3 passed: nonlinear final state = %.9f\n',sol.xFinal);

% TEST 4: Singular Jacobian must produce an error, not a false result.
model.q=@(x,p,t) 0*x;
model.f=@(x,p,t) -1+0*x;
model.Cx=@(x,p,t) 0;
model.G=@(x,p,t) 0;
model.Sq=@(x,p,t) 0;
model.Sf=@(x,p,t) 0;
dae=construct_dae(model);
% This intentionally inconsistent model bypasses Section 2 solely to
% exercise Section 4's singular-Jacobian safeguard.
fakeInitial=struct('x0',0,'t0',dae.t0,'p',dae.p);
caught=false;
try
    solve_nominal_transient(dae,fakeInitial);
catch ME
    caught=~isempty(strfind(lower(ME.message),'singular')); 
end
assert(caught,'Singular Jacobian was not rejected.');
fprintf('TEST 4 passed: singular Jacobian correctly rejected.\n');
fprintf('\nAll Section 4 tests passed.\n');
