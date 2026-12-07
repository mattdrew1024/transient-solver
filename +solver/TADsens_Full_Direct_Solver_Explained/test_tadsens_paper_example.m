function verification = test_tadsens_paper_example(options)
% TEST_TADSENS_PAPER_EXAMPLE  Reproduce the paper's Figure 1 / Eq. (29) DAE.
%
% PURPOSE:
%   Exercise Sections 1-9 on the EXACT TWO-STATE hand-solvable DAE from
%   Section III-A of the TADsens paper (Figure 1, Equations 29-31).
%   Compare both states, all four direct sensitivities, and the paper's
%   selected output c'*x with its analytical solution. Plot the paper's
%   resistance sensitivity in V per 1% nominal resistance change.
%
% IMPORTANT DISTINCTION:
%   Our code implements the DIRECT method (paper Eq. 6), NOT the paper's
%   adjoint algorithm. This test verifies the direct result against the
%   analytical curve shown alongside the adjoint result in Figure 2.
%
% PAPER MODEL:
%   C*dx1/dt + (x1 - Vin)/R = 0
%   x2 - t/(R*C) = 0       (x2 counts elapsed RC time constants)
%   p=[R;C], x=[x1;x2], c=[2;1], output y=c'*x.
%   R=1e3 Ohm, C=1e-6 F, Vin=1 V, x(0)=[0;0], T=1e-3 s.
%
% INPUTS (optional struct):
%   h=1e-5, R=1e3, C=1e-6, Vin=1, T=1e-3,
%   visible='on', saveFolder='', convergenceStudy=true.
%   h must divide T into an integer number of intervals.
%
% OUTPUTS:
%   verification.result      full Sections 1-9 result
%   verification.exactX      exact state history (2 x N+1)
%   verification.exactM      exact sensitivity history (2 x 2 x N+1)
%   verification.output      numerical and exact selected output
%   verification.errors      state, sensitivity, output errors
%   verification.figures     figure handles
%   verification.convergence (optional) step sizes and errors
%
% USAGE:
%   v = test_tadsens_paper_example();
%   v = test_tadsens_paper_example(struct('saveFolder','Paper_Graphs'));

    % STEP 1: Read settings and create the output directory if requested.
    if nargin < 1, options=struct(); end
    assert(isstruct(options) && isscalar(options), 'options must be a scalar struct.');
    R=setting(options,'R',1e3);
    C=setting(options,'C',1e-6);
    Vin=setting(options,'Vin',1);
    h=setting(options,'h',1e-5);
    T=setting(options,'T',1e-3);
    visible=char(setting(options,'visible','on'));
    saveFolder=char(setting(options,'saveFolder',''));
    convergenceStudy=setting(options,'convergenceStudy',true);
    validateattributes([R,C,h,T],{'numeric'},{'real','finite','positive'});
    validateattributes(Vin,{'numeric'},{'real','finite','scalar'});
    assert(any(strcmp(visible,{'on','off'})), 'visible must be on or off.');
    assert(isscalar(convergenceStudy) && (islogical(convergenceStudy) || isnumeric(convergenceStudy)), ...
        'convergenceStudy must be scalar true or false.');
    N=round(T/h);
    assert(N>=1 && abs(N*h-T)<=1e-9*max(T,h), 'T must be an integer multiple of h.');
    if ~isempty(saveFolder) && ~exist(saveFolder,'dir'), mkdir(saveFolder); end

    % STEP 2: Build the two-state DAE and run our unchanged Sections 1-9.
    % Unlike the simpler one-state RC benchmark, the paper adds the
    % algebraic variable x2=t/(R*C). Thus Cx is SINGULAR (a real DAE).
    model=paperModel(R,C,Vin,h,T);
    solverOptions=struct();
    solverOptions.section1=struct('checkDerivatives',false);
    solverOptions.section2=struct('initialMode','fixed');
    result=run_tadsens_direct(model,solverOptions);

    % STEP 3: Compute analytical states and partial derivatives from Eq. 31.
    [exactX,exactM]=paperExact(result.t,R,C,Vin);
    exactOutput=[2,1]*exactX;
    numOutput=[2,1]*result.X;
    numOutputR=reshape(2*result.M(1,1,:)+result.M(2,1,:),1,[]);
    numOutputC=reshape(2*result.M(1,2,:)+result.M(2,2,:),1,[]);
    exactOutputR=2*reshape(exactM(1,1,:),1,[])+reshape(exactM(2,1,:),1,[]);
    exactOutputC=2*reshape(exactM(1,2,:),1,[])+reshape(exactM(2,2,:),1,[]);
    % Figure 2 uses V per 1% nominal resistance change, NOT V/Ohm.
    scaleR=R/100;
    paperNumR=scaleR*numOutputR;
    paperExactR=scaleR*exactOutputR;

    % STEP 4: Measure errors; test against the EXACT DISCRETE BE result too.
    % The discrete BE solution is an independent check that should agree
    % nearly to floating-point precision, unlike the continuous solution.
    [discreteX,discreteM]=paperBackwardEulerExact(result.t,R,C,Vin,h);
    stateError=result.X-exactX;
    sensitivityError=result.M-exactM;
    discreteStateError=max(abs(result.X(:)-discreteX(:)));
    discreteSensitivityError=max(abs(result.M(:)-discreteM(:)));
    relativeDiscreteSensitivityError=discreteSensitivityError/max(1,max(abs(discreteM(:))));
    verification.result=result;
    verification.exactX=exactX;
    verification.exactM=exactM;
    verification.discreteX=discreteX;
    verification.discreteM=discreteM;
    verification.output.numerical=numOutput;
    verification.output.analytical=exactOutput;
    verification.output.resistanceNumerical=numOutputR;
    verification.output.resistanceAnalytical=exactOutputR;
    verification.output.capacitanceNumerical=numOutputC;
    verification.output.capacitanceAnalytical=exactOutputC;
    verification.output.resistancePerPercentNumerical=paperNumR;
    verification.output.resistancePerPercentAnalytical=paperExactR;
    verification.errors.maxStateAbsolute=max(abs(stateError(:)));
    verification.errors.maxSensitivityAbsolute=max(abs(sensitivityError(:)));
    verification.errors.maxOutputAbsolute=max(abs(numOutput-exactOutput));
    verification.errors.maxResistancePerPercentAbsolute=max(abs(paperNumR-paperExactR));
    verification.errors.discreteStateAbsolute=discreteStateError;
    verification.errors.discreteSensitivityAbsolute=discreteSensitivityError;
    verification.errors.discreteSensitivityRelative=relativeDiscreteSensitivityError;
    verification.errors.finalOutputResistancePerPercent=paperNumR(end)-paperExactR(end);
    assert(discreteStateError<1e-8, 'Nominal solution disagrees with independent discrete BE recurrence.');
    assert(relativeDiscreteSensitivityError<1e-7, 'Sensitivity matrix disagrees with derivative of discrete BE solution.');

    fprintf('\n===== PAPER SECTION III-A: TWO-STATE DAE BENCHMARK =====\n');
    fprintf('R=%.8g Ohm, C=%.8g F, Vin=%.8g V, h=%.8g s, T=%.8g s\n',R,C,Vin,h,T);
    fprintf('Final numerical x = [%.10g; %.10g]\n',result.xFinal(1),result.xFinal(2));
    fprintf('Final analytical x = [%.10g; %.10g]\n',exactX(1,end),exactX(2,end));
    fprintf('Final numerical M (rows x1,x2; columns R,C):\n'); disp(result.Mfinal);
    fprintf('Final analytical M:\n'); disp(exactM(:,:,end));
    fprintf('Paper output c=[2;1]: final sensitivity to R per 1%% = %.10g V/%%\n',paperNumR(end));
    fprintf('Analytical final sensitivity to R per 1%% = %.10g V/%%\n',paperExactR(end));
    fprintf('Max state error vs continuous solution = %.6e\n',verification.errors.maxStateAbsolute);
    fprintf('Max sensitivity error vs continuous solution = %.6e (mixed units)\n',verification.errors.maxSensitivityAbsolute);
    fprintf('Max Figure-2 curve difference = %.6e V/%%\n',verification.errors.maxResistancePerPercentAbsolute);
    fprintf('Max state error vs independent discrete BE = %.6e\n',discreteStateError);
    fprintf('Relative sensitivity error vs independent discrete BE = %.6e\n',relativeDiscreteSensitivityError);
    fprintf('Discrete BE checks PASSED.\n');

    % STEP 5: Plot the two nominal states and their analytical references.
    ms=result.t*1e3;
    figs.states=figure('Name','Paper Eq 29 - Both States','Visible',visible);
    subplot(2,1,1);
    plot(ms,result.X(1,:),'b-','LineWidth',1.5); hold on;
    plot(ms,exactX(1,:),'k--','LineWidth',1.3); hold off;
    grid on; ylabel('x_1: capacitor voltage (V)');
    title('Paper Figure 1 / Equation (29): Nominal States');
    legend('Backward Euler','Analytical','Location','best');
    subplot(2,1,2);
    plot(ms,result.X(2,:),'b-','LineWidth',1.5); hold on;
    plot(ms,exactX(2,:),'k--','LineWidth',1.3); hold off;
    grid on; xlabel('Time (ms)'); ylabel('x_2 = t/(RC)');
    legend('Backward Euler','Analytical','Location','best');

    % STEP 6: Plot every entry of the 2-by-2 sensitivity matrix.
    figs.sensitivities=figure('Name','Paper Eq 31 - Four Sensitivities','Visible',visible);
    stateLabels={'x_1','x_2'}; paramLabels={'R','C'};
    for i=1:2
        for j=1:2
            subplot(2,2,(i-1)*2+j);
            num=reshape(result.M(i,j,:),1,[]);
            ex=reshape(exactM(i,j,:),1,[]);
            plot(ms,num,'b-','LineWidth',1.5); hold on;
            plot(ms,ex,'k--','LineWidth',1.3); hold off; grid on;
            xlabel('Time (ms)'); ylabel(['d',stateLabels{i},'/d',paramLabels{j}]);
            title(['Sensitivity of ',stateLabels{i},' to ',paramLabels{j}]);
            legend('Backward Euler','Analytical','Location','best');
        end
    end

    % STEP 7: Reproduce the quantity plotted in paper Figure 2.
    figs.figure2=figure('Name','Paper Figure 2 - Output Sensitivity','Visible',visible);
    plot(ms,paperNumR,'b-','LineWidth',1.7); hold on;
    plot(ms,paperExactR,'k--','LineWidth',1.5); hold off;
    grid on; xlabel('Time (ms)'); ylabel('Sensitivity to R (V per 1% change)');
    title('Paper Figure 2: c^T x, c=[2;1], Resistance Sensitivity');
    legend('Our Direct BE','Analytical (paper Eq 31)','Location','best');

    % STEP 8: Show absolute difference in the paper's output sensitivity.
    figs.error=figure('Name','Paper Figure 2 - Sensitivity Error','Visible',visible);
    plot(ms,abs(paperNumR-paperExactR),'LineWidth',1.5); grid on;
    xlabel('Time (ms)'); ylabel('Absolute sensitivity error (V per 1%)');
    title('Backward Euler vs Analytical: Figure 2 Output Error');

    % STEP 9: Optional timestep refinement: BE should converge at O(h).
    if convergenceStudy
        stepCounts=N*[1,2,4,8];
        hs=T./stepCounts;
        err=zeros(size(hs));
        % Exact Figure-2 final sensitivity from Eq 31:
        [~,mExactFinal]=paperExact(T,R,C,Vin);
        target=(R/100)*([2,1]*mExactFinal(:,1));
        for z=1:numel(hs)
            m=paperModel(R,C,Vin,hs(z),T);
            r=run_tadsens_direct(m,solverOptions);
            actual=(R/100)*([2,1]*r.Mfinal(:,1));
            err(z)=abs(actual-target);
        end
        verification.convergence.stepSizes=hs;
        verification.convergence.finalOutputSensitivityError=err;
        figs.convergence=figure('Name','Paper - BE Timestep Convergence','Visible',visible);
        loglog(hs,err,'o-','LineWidth',1.5); grid on;
        xlabel('Backward Euler timestep h (s)');
        ylabel('Final sensitivity error (V per 1%)');
        title('Paper DAE: Direct Sensitivity Timestep Convergence');
        fprintf('Timestep convergence: [h (s), final Figure-2 error (V/%%)]\n');
        disp([hs(:),err(:)]);
    end

    % STEP 10: Return handles and optionally save all graphs as PNG.
    verification.figures=figs;
    if ~isempty(saveFolder)
        names=fieldnames(figs);
        for k=1:numel(names)
            saveas(figs.(names{k}),fullfile(saveFolder,['paper_',names{k},'.png']));
        end
        fprintf('Saved figures to: %s\n',saveFolder);
    end
end

function model=paperModel(R,C,Vin,h,T)
% Build paper Eq (29) as a two-state, parameter-dependent DAE.
% x2 is an algebraic state, so the storage Jacobian is singular.
    model.mode='functions'; model.n=2;
    model.p=[R;C]; model.x0=[0;0]; model.M0=zeros(2,2);
    model.h=h; model.T=T;
    model.q=@(x,p,t) [p(2)*x(1);0];
    model.f=@(x,p,t) [(x(1)-Vin)/p(1);x(2)-t/(p(1)*p(2))];
    model.b=@(t) [0;0];
    model.Cx=@(x,p,t) [p(2),0;0,0];
    model.G=@(x,p,t) [1/p(1),0;0,1];
    model.Sq=@(x,p,t) [0,x(1);0,0];
    model.Sf=@(x,p,t) [-(x(1)-Vin)/p(1)^2,0; ...
                       t/(p(1)^2*p(2)),t/(p(1)*p(2)^2)];
end

function [X,M]=paperExact(t,R,C,Vin)
% Paper Equations (30) and (31), specialized to x1(0)=0.
    t=reshape(t,1,[]);
    z=t/(R*C); e=exp(-z);
    X=[Vin*(1-e);z];
    M=zeros(2,2,numel(t));
    M(1,1,:)=reshape(-Vin*e.*t/(R^2*C),1,1,[]);
    M(1,2,:)=reshape(-Vin*e.*t/(R*C^2),1,1,[]);
    M(2,1,:)=reshape(-t/(R^2*C),1,1,[]);
    M(2,2,:)=reshape(-t/(R*C^2),1,1,[]);
end

function [X,M]=paperBackwardEulerExact(t,R,C,Vin,h)
% Independent closed-form solution of the DISCRETE Backward Euler system.
% x1_k=Vin*(1-a^k), a=RC/(RC+h); x2_k=t_k/(RC).
% Differentiate this exact discrete solution with respect to R and C.
    k=0:(numel(t)-1);
    a=R*C/(R*C+h);
    X=[Vin*(1-a.^k);t/(R*C)];
    M=zeros(2,2,numel(t));
    % d(a)/dR=C*h/(RC+h)^2; d(a)/dC=R*h/(RC+h)^2.
    factor=zeros(size(k));
    factor(2:end)=-Vin*k(2:end).*a.^(k(2:end)-1);
    M(1,1,:)=reshape(factor*C*h/(R*C+h)^2,1,1,[]);
    M(1,2,:)=reshape(factor*R*h/(R*C+h)^2,1,1,[]);
    M(2,1,:)=reshape(-t/(R^2*C),1,1,[]);
    M(2,2,:)=reshape(-t/(R*C^2),1,1,[]);
end

function v=setting(s,key,defaultValue)
    if isfield(s,key), v=s.(key); else, v=defaultValue; end
end
