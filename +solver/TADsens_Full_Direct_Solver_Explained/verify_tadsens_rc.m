function verification = verify_tadsens_rc(options)
% VERIFY_TADSENS_RC  Verify the complete direct solver using an RC circuit.
%
% PURPOSE:
%   Build a stamped one-state RC charging model, solve it with Sections 1-9,
%   and compare the nominal and sensitivity histories against exact
%   continuous-time analytical expressions. Plot the comparisons, errors,
%   and a Backward Euler timestep convergence study.
%
% IMPORTANT:
%   This is an independent RC benchmark, NOT a claim to reproduce the
%   exact topology or every output of the paper's page-4 example.
%
% MODEL:
%   C*dV/dt + (V - Vin)/R = 0, V(0) = V0.
%   p = [R; C], x = V, M = [dV/dR, dV/dC].
%   Exact: V(t) = Vin + (V0-Vin)*exp(-t/(R*C)).
%   Exact sensitivities for parameter-independent V0:
%       dV/dR = (V0-Vin)*exp(-t/(R*C))*t/(R^2*C)
%       dV/dC = (V0-Vin)*exp(-t/(R*C))*t/(R*C^2)
%
% INPUT:
%   options - Optional structure:
%       R, C, Vin, V0, h, T, visible, saveFolder
%       defaults: 1000, 1e-6, 1, 0, 1e-5, 1e-3, 'on', ''
%
% OUTPUT:
%   verification.result, .exactX, .exactM, .errors,
%   .stepSizes, .convergenceErrors, .figures
%
% USAGE:
%   verification = verify_tadsens_rc();
%   verification = verify_tadsens_rc(struct('saveFolder','RC_Graphs'));

    % STEP 1: Read the circuit and plotting settings.
    if nargin < 1, options=struct(); end
    assert(isstruct(options) && isscalar(options),'options must be a scalar structure.');
    R=getSetting(options,'R',1000);
    C=getSetting(options,'C',1e-6);
    Vin=getSetting(options,'Vin',1);
    V0=getSetting(options,'V0',0);
    h=getSetting(options,'h',1e-5);
    T=getSetting(options,'T',1e-3);
    visible=char(getSetting(options,'visible','on'));
    saveFolder=char(getSetting(options,'saveFolder',''));
    validateattributes([R,C,h,T],{'numeric'},{'vector','real','finite','positive'});
    validateattributes([Vin,V0],{'numeric'},{'vector','real','finite'});
    assert(any(strcmp(visible,{'on','off'})), 'visible must be on or off.');
    N=round(T/h);
    assert(N>=1 && abs(N*h-T)<=1e-9*max(T,h), 'T must be an integer multiple of h.');
    if ~isempty(saveFolder) && ~exist(saveFolder,'dir'), mkdir(saveFolder); end

    % STEP 2: Build the RC model using the Section 1 stamped-matrix format.
    model=makeRCModel(R,C,Vin,V0,h,T);
    solverOptions=struct();
    solverOptions.section1=struct('checkDerivatives',false);
    solverOptions.section2=struct('initialMode','fixed');

    % STEP 3: Run all nine solver sections and calculate analytical values.
    result=run_tadsens_direct(model,solverOptions);
    [exactX,exactM]=exactRC(result.t,R,C,Vin,V0);
    numR=reshape(result.M(1,1,:),1,[]);
    numC=reshape(result.M(1,2,:),1,[]);
    errX=result.X(1,:)-exactX;
    errR=numR-exactM(1,:);
    errC=numC-exactM(2,:);

    % STEP 4: Report numerical errors. Different parameters have different
    % physical units; use separate relative scales for their sensitivities.
    verification.result=result;
    verification.exactX=exactX;
    verification.exactM=exactM;
    verification.errors.nominalMaxAbs=max(abs(errX));
    verification.errors.resistanceMaxAbs=max(abs(errR));
    verification.errors.capacitanceMaxAbs=max(abs(errC));
    verification.errors.resistanceRelative=max(abs(errR))/max(max(abs(exactM(1,:))),eps);
    verification.errors.capacitanceRelative=max(abs(errC))/max(max(abs(exactM(2,:))),eps);
    fprintf('\nRC BENCHMARK: R=%.6g Ohm, C=%.6g F, Vin=%.6g V, V0=%.6g V\n',R,C,Vin,V0);
    fprintf('Max |V_BE - V_exact|:           %.6e V\n',verification.errors.nominalMaxAbs);
    fprintf('Max |dV/dR_BE - exact|:        %.6e\n',verification.errors.resistanceMaxAbs);
    fprintf('Max |dV/dC_BE - exact|:        %.6e\n',verification.errors.capacitanceMaxAbs);
    fprintf('Relative max error in dV/dR:  %.6e\n',verification.errors.resistanceRelative);
    fprintf('Relative max error in dV/dC:  %.6e\n',verification.errors.capacitanceRelative);
    fprintf('Final sensitivity [dV/dR, dV/dC]:\n');
    disp(result.Mfinal);

    % STEP 5: Plot the nominal voltage and each sensitivity, with exact
    % curves overlaid so differences are visible on the same time axis.
    timeMs=result.t*1e3;
    figs.nominal=figure('Name','RC - Nominal Verification','Visible',visible);
    plot(timeMs,result.X(1,:),'b-','LineWidth',1.5); hold on;
    plot(timeMs,exactX,'k--','LineWidth',1.5); hold off;
    grid on; xlabel('Time (ms)'); ylabel('Capacitor voltage (V)');
    title('RC Nominal Response: Backward Euler vs Analytical');
    legend('Backward Euler','Analytical','Location','best');

    figs.resistance=figure('Name','RC - Resistance Sensitivity','Visible',visible);
    plot(timeMs,numR,'b-','LineWidth',1.5); hold on;
    plot(timeMs,exactM(1,:),'k--','LineWidth',1.5); hold off;
    grid on; xlabel('Time (ms)'); ylabel('dV/dR (V/Ohm)');
    title('Resistance Sensitivity: Backward Euler vs Analytical');
    legend('Backward Euler','Analytical','Location','best');

    figs.capacitance=figure('Name','RC - Capacitance Sensitivity','Visible',visible);
    plot(timeMs,numC,'b-','LineWidth',1.5); hold on;
    plot(timeMs,exactM(2,:),'k--','LineWidth',1.5); hold off;
    grid on; xlabel('Time (ms)'); ylabel('dV/dC (V/F)');
    title('Capacitance Sensitivity: Backward Euler vs Analytical');
    legend('Backward Euler','Analytical','Location','best');

    % STEP 6: Plot the absolute errors in the state and both sensitivities.
    % Separate panels prevent differing physical units from hiding curves.
    figs.error=figure('Name','RC - Absolute Errors','Visible',visible);
    subplot(3,1,1); plot(timeMs,abs(errX),'LineWidth',1.4); grid on;
    ylabel('|Voltage error| (V)'); title('Backward Euler Absolute Errors');
    subplot(3,1,2); plot(timeMs,abs(errR),'LineWidth',1.4); grid on;
    ylabel('|dV/dR error|');
    subplot(3,1,3); plot(timeMs,abs(errC),'LineWidth',1.4); grid on;
    ylabel('|dV/dC error|'); xlabel('Time (ms)');

    % STEP 7: Repeat the full solver with decreasing time steps and measure
    % the error at final time. Backward Euler is first-order accurate for
    % this smooth benchmark; errors should generally decrease with h.
    stepSizes=h*[4,2,1,0.5,0.25];
    stepSizes=T./max(1,round(T./stepSizes)); % exact integer step counts
    stepSizes=unique(stepSizes,'stable');
    convErrors=zeros(3,numel(stepSizes));
    [xFinalExact,mFinalExact]=exactRC(T,R,C,Vin,V0);
    for j=1:numel(stepSizes)
        testModel=makeRCModel(R,C,Vin,V0,stepSizes(j),T);
        testResult=run_tadsens_direct(testModel,solverOptions);
        convErrors(1,j)=abs(testResult.xFinal-xFinalExact);
        convErrors(2,j)=abs(testResult.Mfinal(1,1)-mFinalExact(1));
        convErrors(3,j)=abs(testResult.Mfinal(1,2)-mFinalExact(2));
    end
    verification.stepSizes=stepSizes;
    verification.convergenceErrors=convErrors;
    figs.convergence=figure('Name','RC - Timestep Convergence','Visible',visible);
    loglog(stepSizes,convErrors(1,:),'o-','LineWidth',1.4); hold on;
    loglog(stepSizes,convErrors(2,:)/max(abs(mFinalExact(1)),eps),'s-','LineWidth',1.4);
    loglog(stepSizes,convErrors(3,:)/max(abs(mFinalExact(2)),eps),'d-','LineWidth',1.4); hold off;
    grid on; xlabel('Backward Euler timestep h (s)');
    ylabel('Final-time error (V absolute; sensitivities relative)');
    title('RC Backward Euler Timestep Convergence');
    legend('Voltage absolute error','Resistance sensitivity relative error', ...
        'Capacitance sensitivity relative error','Location','best');
    fprintf('\nTimestep convergence (columns: h, voltage abs, dV/dR abs, dV/dC abs):\n');
    disp([stepSizes(:),convErrors.']);

    % STEP 8: Save figures if requested and return handles for later editing.
    verification.figures=figs;
    if ~isempty(saveFolder)
        saveas(figs.nominal,fullfile(saveFolder,'rc_nominal_comparison.png'));
        saveas(figs.resistance,fullfile(saveFolder,'rc_resistance_sensitivity.png'));
        saveas(figs.capacitance,fullfile(saveFolder,'rc_capacitance_sensitivity.png'));
        saveas(figs.error,fullfile(saveFolder,'rc_absolute_errors.png'));
        saveas(figs.convergence,fullfile(saveFolder,'rc_timestep_convergence.png'));
    end
end

function model=makeRCModel(R,C,Vin,V0,h,T)
% HELPER FUNCTION: Create the already-stamped linear RC DAE.
    model=struct('mode','matrices','n',1,'p',[R;C], ...
        'x0',V0,'M0',zeros(1,2),'h',h,'T',T);
    model.Cmat=@(p,t) p(2);
    model.Gmat=@(p,t) 1/p(1);
    model.dCdp=@(p,t) reshape([0,1],[1,1,2]);
    model.dGdp=@(p,t) reshape([-1/p(1)^2,0],[1,1,2]);
    model.offset=@(p,t) -Vin/p(1);
    model.dOffsetdp=@(p,t) [Vin/p(1)^2,0];
    model.b=@(t) 0;
end

function [voltage,sensitivity]=exactRC(t,R,C,Vin,V0)
% HELPER FUNCTION: Analytical voltage and direct parameter sensitivities.
    t=t(:).';
    decay=exp(-t/(R*C));
    voltage=Vin+(V0-Vin)*decay;
    sensitivity=[(V0-Vin)*decay.*t/(R^2*C); ...
                 (V0-Vin)*decay.*t/(R*C^2)];
end

function value=getSetting(options,name,defaultValue)
% HELPER FUNCTION: Return an optional setting or its default value.
    if isfield(options,name), value=options.(name); else, value=defaultValue; end
end
