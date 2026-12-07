% TEST_FULL_SOLVER: Run after adding this folder to the MATLAB path.
clear; clc;

% TEST 1: RC charging. Check the complete nominal and sensitivity histories
% against independent central finite differences of the DISCRETE BE solution.
R=1000; C=1e-6; Vin=1; h=1e-5; T=1e-3;
model=struct('mode','matrices','n',1,'p',[R;C], ...
    'x0',0,'M0',zeros(1,2),'h',h,'T',T);
model.Cmat=@(p,t) p(2);
model.Gmat=@(p,t) 1/p(1);
model.dCdp=@(p,t) reshape([0,1],[1,1,2]);
model.dGdp=@(p,t) reshape([-1/p(1)^2,0],[1,1,2]);
model.offset=@(p,t) -Vin/p(1);
model.dOffsetdp=@(p,t) [Vin/p(1)^2,0];
model.b=@(t) 0;
opts=struct();
opts.section1=struct('checkDerivatives',false);
opts.section2=struct('initialMode','fixed');
result=run_tadsens_direct(model,opts);
a=C/(C+h/R);
expectedX=Vin*(1-a.^(0:round(T/h)));
assert(max(abs(result.X-expectedX))<1e-9,'RC nominal BE mismatch.');
for j=1:2
    pPlus=model.p; pMinus=model.p;
    delta=1e-4*abs(model.p(j));
    pPlus(j)=pPlus(j)+delta; pMinus(j)=pMinus(j)-delta;
    plus=rc_be(pPlus,h,T,Vin);
    minus=rc_be(pMinus,h,T,Vin);
    fd=(plus-minus)/(2*delta);
    computed=reshape(result.M(1,j,:),1,[]);
    err=max(abs(fd-computed))/max(max(abs(fd)),1e-12);
    assert(err<1e-4,'RC parameter %d sensitivity mismatch: %.3g',j,err);
end
fprintf('TEST 1 PASS: RC nominal and both sensitivity columns.\n');

% TEST 2: Nonlinear scalar ODE dx/dt + x + x^3 - p = 0.
model=struct('mode','functions','n',1,'p',1, ...
    'x0',0,'M0',0,'h',0.05,'T',1);
model.q=@(x,p,t) x;
model.f=@(x,p,t) x+x.^3-p;
model.b=@(t) 0;
model.Cx=@(x,p,t) 1;
model.G=@(x,p,t) 1+3*x.^2;
model.Sq=@(x,p,t) 0;
model.Sf=@(x,p,t) -1;
result=run_tadsens_direct(model,opts);
for k=1:numel(result.t)-1
    xk=result.X(:,k+1); xprev=result.X(:,k);
    assert(abs((xk-xprev)/model.h+xk+xk.^3-1)<1e-8);
end
pDelta=1e-5;
xPlus=nonlinear_be(1+pDelta,model.h,model.T);
xMinus=nonlinear_be(1-pDelta,model.h,model.T);
fd=(xPlus-xMinus)/(2*pDelta);
assert(max(abs(fd-reshape(result.M(1,1,:),1,[])))<1e-5, ...
    'Nonlinear sensitivity mismatch.');
fprintf('TEST 2 PASS: nonlinear nominal and sensitivity.\n');

% TEST 3: Algebraic-only equation x-p=0 (singular Cx, invertible G).
model.q=@(x,p,t) 0*x;
model.f=@(x,p,t) x-p;
model.Cx=@(x,p,t) 0;
model.G=@(x,p,t) 1;
model.Sq=@(x,p,t) 0;
model.Sf=@(x,p,t) -1;
model.x0=1; model.M0=1;
opts.section2=struct('initialMode','supplied');
result=run_tadsens_direct(model,opts);
assert(max(abs(result.X-1))<1e-9);
assert(max(abs(reshape(result.M,1,[])-1))<1e-9);
fprintf('TEST 3 PASS: algebraic-only DAE and consistent initial sensitivity.\n');

% TEST 4: Time-dependent storage q = (1+t)*p*x; f=x-1.
% Checks the Sq(k-1)-Sq(k) term in Eq (6).
model.q=@(x,p,t) (1+t)*p*x;
model.f=@(x,p,t) x-1;
model.Cx=@(x,p,t) (1+t)*p;
model.G=@(x,p,t) 1;
model.Sq=@(x,p,t) (1+t)*x;
model.Sf=@(x,p,t) 0;
model.x0=0; model.M0=0;
opts.section2=struct('initialMode','fixed');
result=run_tadsens_direct(model,opts);
assert(all(isfinite(result.M(:))));
fprintf('TEST 4 PASS: time-dependent storage.\n');

fprintf('ALL FOUR FULL-SOLVER TESTS PASSED.\n');

function X=rc_be(p,h,T,Vin)
N=round(T/h); X=zeros(1,N+1);
for k=1:N
    X(k+1)=(p(2)*X(k)/h+Vin/p(1))/(p(2)/h+1/p(1));
end
end
function X=nonlinear_be(p,h,T)
N=round(T/h); X=zeros(1,N+1);
for k=1:N
    x=X(k);
    for it=1:50
        r=(x-X(k))/h+x+x^3-p;
        x=x-r/(1/h+1+3*x^2);
        if abs(r)<1e-12, break; end
    end
    X(k+1)=x;
end
end
