function circuits = knownCircuits()
%KNOWNCIRCUITS  Textbook test circuits, easiest to hardest, with answers.
%
%   circuits = knownCircuits()
%
%   Each entry describes one CSV in tests/circuits/known/ and holds:
%     id, file, title, level, about   what the circuit is
%     h, time                         solver step and end time
%     ref                             the solver inputs, stamped BY HAND in
%                                     Lasha's G/C/B format (compareModelInputs
%                                     checks build_mna's model against it)
%     checks                          known responses x(t), from circuit theory
%     sens                            known sensitivities dx/dp(t)
%     needsX0                         true if the circuit starts from an IC
%                                     (information only: Evan's solver takes x0)
%
%   The references are written out here independently of build_mna, the
%   same way Lasha typed the Path 0-3 inputs in testRun.mlx. Unknowns are
%   x = [node voltages n1, n2, ...; V-source currents; inductor currents],
%   and a V-source current is the current flowing INTO its + terminal from
%   the circuit (so a source delivering power has a negative current).
%
%   Values are scaled so every time constant is 1 s (for example
%   1 kOhm with 1 mF). That keeps the step sizes exact binary fractions.
%
%   See tests/circuits/known/README.md for the schematics and the maths.

e = @(t) exp(-t);
z3 = zeros(3, 1);
circuits = struct([]);

% ---------------------------------------------------------------- 01
% Voltage divider. v2 = V*R2/(R1+R2).
g1 = 1/2000; g2 = 1/3000; V = 10;
c = base(1, '01_voltage_divider.csv', 'Voltage divider', 'Easy (Path 0)', ...
    'V1 = 10 V across R1 = 2 kOhm in series with R2 = 3 kOhm.');
c.h = 0.25; c.time = 1;
c.ref.G = [g1, -g1, 1; -g1, g1 + g2, 0; 1, 0, 0];
c.ref.C = zeros(3);
c.ref.B = {[0; 0; 1], 10, 0};
c.ref.dGxdp = {[1; -1; 0], [1, 2]; [0; 1; 0], [2, 0]};
c.ref.dCxdp = {z3, [0, 0]; z3, [0, 0]};
c.ref.lnth = [3, 2];
c.ref.path = 0;
c.ref.names = {'v(n1)', 'v(n2)', 'i(V1)'};
S = (g1 + g2)^2;
c.checks = [chk(1, 'v(n1) = 10 V', @(t) 10 + 0*t, 1e-9)
            chk(2, 'v(n2) = 6 V', @(t) 6 + 0*t, 1e-9)
            chk(3, 'i(V1) = -2 mA', @(t) -0.002 + 0*t, 1e-12)];
c.sens = [sen(1, 2, 'dv(n2)/dg1 = V*g2/(g1+g2)^2', @(t) V*g2/S + 0*t, 1e-9)
          sen(2, 2, 'dv(n2)/dg2 = -V*g1/(g1+g2)^2', @(t) -V*g1/S + 0*t, 1e-9)];
circuits = [circuits, c];

% ---------------------------------------------------------------- 02
% Current divider fed by a current source. R2 + R3 (4 kOhm) is in
% parallel with R1 (1 kOhm): v1 = I*800 Ohm, v2 = v1/2.
g1 = 1/1000; g2 = 1/2000; g3 = 1/2000; I = 0.002;
c = base(2, '02_current_divider.csv', 'Current divider', 'Easy (Path 0)', ...
    'I1 = 2 mA into n1; R1 = 1 kOhm to ground in parallel with R2 + R3 = 2 kOhm + 2 kOhm.');
c.h = 0.25; c.time = 1;
c.ref.G = [g1 + g2, -g2; -g2, g2 + g3];
c.ref.C = zeros(2);
c.ref.B = {[1; 0], 0.002, 0};
c.ref.dGxdp = {[1; 0], [1, 0]};
c.ref.dCxdp = {[0; 0], [0, 0]};
c.ref.lnth = [2, 1];
c.ref.path = 0;
c.ref.names = {'v(n1)', 'v(n2)'};
g23 = g2*g3/(g2 + g3);
d1 = -I/(g1 + g23)^2;
c.checks = [chk(1, 'v(n1) = I/(g1 + g23) = 1.6 V', @(t) 1.6 + 0*t, 1e-9)
            chk(2, 'v(n2) = v(n1)/2 = 0.8 V', @(t) 0.8 + 0*t, 1e-9)];
c.sens = [sen(1, 1, 'dv(n1)/dg1 = -I/(g1+g23)^2', @(t) d1 + 0*t, 1e-9)
          sen(1, 2, 'dv(n2)/dg1 = half of that', @(t) d1/2 + 0*t, 1e-9)];
circuits = [circuits, c];

% ---------------------------------------------------------------- 03
% Balanced Wheatstone bridge: R1/R2 = R3/R4, so v2 = v3 and no current
% flows through the bridge resistor R5.
g1 = 1/1000; g2 = 1/2000; g3 = 1/2000; g4 = 1/4000; g5 = 1/500;
c = base(3, '03_wheatstone_bridge.csv', 'Balanced Wheatstone bridge', 'Medium (Path 0)', ...
    'V1 = 12 V; arms R1/R2 = 1k/2k and R3/R4 = 2k/4k; R5 = 500 Ohm across the middle.');
c.h = 0.25; c.time = 1;
c.ref.G = [g1 + g3, -g1, -g3, 1
           -g1, g1 + g2 + g5, -g5, 0
           -g3, -g5, g3 + g4 + g5, 0
           1, 0, 0, 0];
c.ref.C = zeros(4);
c.ref.B = {[0; 0; 0; 1], 12, 0};
c.ref.dGxdp = {[1; -1; 0; 0], [1, 2]};
c.ref.dCxdp = {zeros(4, 1), [0, 0]};
c.ref.lnth = [4, 1];
c.ref.path = 0;
c.ref.names = {'v(n1)', 'v(n2)', 'v(n3)', 'i(V1)'};
% Sensitivities to g1 from symbolic nodal analysis (sympy), exact fractions.
c.checks = [chk(2, 'v(n2) = 8 V', @(t) 8 + 0*t, 1e-9)
            chk(3, 'v(n3) = 8 V (bridge balanced, no current in R5)', @(t) 8 + 0*t, 1e-9)
            chk(4, 'i(V1) = -(12/3k + 12/6k) = -6 mA', @(t) -0.006 + 0*t, 1e-12)];
c.sens = [sen(1, 2, 'dv(n2)/dg1 = 17600/9', @(t) 17600/9 + 0*t, 1e-9)
          sen(1, 3, 'dv(n3)/dg1 = 12800/9', @(t) 12800/9 + 0*t, 1e-9)
          sen(1, 4, 'di(V1)/dg1 = -4/3', @(t) -4/3 + 0*t, 1e-9)];
circuits = [circuits, c];

% ---------------------------------------------------------------- 04
% RC charging: v2 = 5(1 - e^(-t/RC)), RC = 1 s.
g = 1e-3; cap = 1e-3;
c = base(4, '04_rc_charging.csv', 'RC charging', 'Medium (Path 2)', ...
    'V1 = 5 V charges C1 = 1 mF through R1 = 1 kOhm (tau = 1 s), starting empty.');
c.h = 1/64; c.time = 8;
c.ref.G = [g, -g, 1; -g, g, 0; 1, 0, 0];
c.ref.C = [0, 0, 0; 0, cap, 0; 0, 0, 0];
c.ref.B = {[0; 0; 1], 5, 0};
c.ref.dGxdp = {[1; -1; 0], [1, 2]; z3, [0, 0]};
c.ref.dCxdp = {z3, [0, 0]; [0; 1; 0], [2, 0]};
c.ref.lnth = [3, 2];
c.ref.path = 2;
c.ref.names = {'v(n1)', 'v(n2)', 'i(V1)'};
c.checks = [chk(2, 'v(n2) = 5(1 - e^-t)', @(t) 5*(1 - e(t)), 0.03)
            chk(3, 'i(V1) = -5 mA e^-t', @(t) -0.005*e(t), 3e-5)];
% v = 5(1 - exp(-g t/C)):  dv/dg = 5 (t/C) e^-t,  dv/dC = -5 (g t/C^2) e^-t
c.sens = [sen(1, 2, 'dv(n2)/dg = 5000 t e^-t', @(t) 5000*t.*e(t), 0.05)
          sen(2, 2, 'dv(n2)/dC = -5000 t e^-t', @(t) -5000*t.*e(t), 0.05)];
circuits = [circuits, c];

% ---------------------------------------------------------------- 05
% RC discharge from an initial voltage: v = 5 e^(-t/RC). No source.
c = base(5, '05_rc_discharge.csv', 'RC discharge from an initial charge', 'Medium (Path 2, IC)', ...
    'C1 = 1 mF starts at 5 V (IC column) and discharges through R1 = 1 kOhm.');
c.h = 1/64; c.time = 8;
c.ref.G = 1e-3;
c.ref.C = 1e-3;
c.ref.B = cell(0, 3);
c.ref.dGxdp = cell(0, 2);
c.ref.dCxdp = cell(0, 2);
c.ref.lnth = [1, 0];
c.ref.path = 2;
c.ref.x0 = 5;
c.ref.names = {'v(n1)'};
c.checks = chk(1, 'v(n1) = 5 e^-t', @(t) 5*e(t), 0.03);
c.needsX0 = true;
circuits = [circuits, c];

% ---------------------------------------------------------------- 06
% RL step: i_L = (V/R)(1 - e^(-tR/L)), L/R = 1 s; v(n2) = L di/dt.
c = base(6, '06_rl_step.csv', 'RL step response', 'Medium (Path 2, inductor)', ...
    'V1 = 10 V drives R1 = 10 Ohm in series with L1 = 10 H (tau = L/R = 1 s).');
c.h = 1/64; c.time = 8;
g = 0.1;
c.ref.G = [g, -g, 1, 0
           -g, g, 0, 1
           1, 0, 0, 0
           0, 1, 0, 0];
c.ref.C = zeros(4);  c.ref.C(4, 4) = -10;
c.ref.B = {[0; 0; 1; 0], 10, 0};
c.ref.dGxdp = {zeros(4, 1), [0, 0]};
c.ref.dCxdp = {[0; 0; 0; -1], [4, 0]};
c.ref.lnth = [4, 1];
c.ref.path = 2;
c.ref.names = {'v(n1)', 'v(n2)', 'i(V1)', 'i(L1)'};
% i = (V/R)(1 - exp(-R t/L)):  di/dL = -(V/R)(R t/L^2) e^-t = -0.1 t e^-t
c.checks = [chk(4, 'i(L1) = 1 - e^-t', @(t) 1 - e(t), 0.006)
            chk(2, 'v(n2) = L di/dt = 10 e^-t', @(t) 10*e(t), 0.06)];
c.sens = sen(1, 4, 'di(L1)/dL = -0.1 t e^-t', @(t) -0.1*t.*e(t), 0.05);
circuits = [circuits, c];

% ---------------------------------------------------------------- 07
% Series RLC step, underdamped: w0 = 1/sqrt(LC) = 1, zeta = (R/2)sqrt(C/L) = 0.25.
c = base(7, '07_series_rlc.csv', 'Series RLC step (underdamped)', 'Hard (Path 2, L and C)', ...
    'V1 = 1 V step into R1 = 0.5 Ohm, L1 = 1 H, C1 = 1 F: rings at ~0.97 rad/s, 44% overshoot.');
c.h = 1/256; c.time = 16;
g = 2;
c.ref.G = [g, -g, 0, 1, 0
           -g, g, 0, 0, 1
           0, 0, 0, 0, -1
           1, 0, 0, 0, 0
           0, 1, -1, 0, 0];
c.ref.C = zeros(5);  c.ref.C(3, 3) = 1;  c.ref.C(5, 5) = -1;
c.ref.B = {[0; 0; 0; 1; 0], 1, 0};
c.ref.dGxdp = cell(0, 2);
c.ref.dCxdp = cell(0, 2);
c.ref.lnth = [5, 0];
c.ref.path = 2;
c.ref.names = {'v(n1)', 'v(n2)', 'v(n3)', 'i(V1)', 'i(L1)'};
zeta = 0.25;  wd = sqrt(1 - zeta^2);
c.checks = [chk(3, 'v(C1) = 1 - e^(-zt)(cos wd t + z/wd sin wd t)', ...
                @(t) 1 - exp(-zeta*t).*(cos(wd*t) + zeta/wd*sin(wd*t)), 0.006)
            chk(5, 'i(L1) = e^(-zt) sin(wd t)/wd', @(t) exp(-zeta*t).*sin(wd*t)/wd, 0.006)];
circuits = [circuits, c];

% ---------------------------------------------------------------- 08
% Square-law device (I = k v^2, like a MOSFET in saturation) feeding a
% 1 kOhm load: k (10 - v)^2 = v/1000  ->  v^2 - 21 v + 100 = 0.
k = 1e-3; g = 1e-3;
c = base(8, '08_square_law.csv', 'Square-law device with a load', 'Hard (Path 1, nonlinear)', ...
    'V1 = 10 V; NL1 with I = 1e-3 v^2 from n1 to n2; R1 = 1 kOhm load to ground.');
c.h = 0.25; c.time = 1;
c.ref.G = [0, 0, 1; 0, g, 0; 1, 0, 0];
c.ref.C = zeros(3);
c.ref.B = {[0; 0; 1], 10, 0};
c.ref.F = {[1; -1; 0], @(vH, vL) k*(vH - vL).^2, [1, 2]};
c.ref.dFdx = {[1, -1, 0; -1, 1, 0; 0, 0, 0], @(vH, vL) 2*k*(vH - vL), [1, 2]};
c.ref.dGxdp = {[0; 1; 0], [2, 0]};
c.ref.dCxdp = {z3, [0, 0]};
c.ref.lnth = [3, 1];
c.ref.path = 1;
c.ref.names = {'v(n1)', 'v(n2)', 'i(V1)'};
vq = (21 - sqrt(41))/2;
c.checks = [chk(2, 'v(n2) = (21 - sqrt(41))/2 = 7.298 V', @(t) vq + 0*t, 1e-3)
            chk(3, 'i(V1) = -v(n2)/1k', @(t) -vq/1000 + 0*t, 1e-6)];
% implicit differentiation of k(V - v)^2 = g v
c.sens = sen(1, 2, 'dv(n2)/dg = -v/(2k(V - v) + g)', @(t) -vq/(2*k*(10 - vq) + g) + 0*t, 0.01);
circuits = [circuits, c];

% ---------------------------------------------------------------- 09
% Diode with a series resistor. Operating point from (5 - v)/R = Is(e^(v/Vt) - 1).
Is = 1e-14; Vt = 0.02585; g = 1e-3;
diodeI  = @(v) Is*(exp(v/Vt) - 1);
diodeDI = @(v) Is/Vt*exp(v/Vt);
vd = fzero(@(v) (5 - v)*g - diodeI(v), [0, 1]);
c = base(9, '09_diode_resistor.csv', 'Diode and resistor (operating point)', 'Hard (Path 1, exponential)', ...
    'V1 = 5 V; R1 = 1 kOhm in series with a diode (Is = 1e-14 A, Vt = 25.85 mV) to ground.');
c.h = 0.25; c.time = 1;
c.ref.G = [g, -g, 1; -g, g, 0; 1, 0, 0];
c.ref.C = zeros(3);
c.ref.B = {[0; 0; 1], 5, 0};
c.ref.F = {[0; 1; 0], @(vH, vL) Is*(exp((vH - vL)/Vt) - 1), [2, 0]};
c.ref.dFdx = {[0, 0, 0; 0, 1, 0; 0, 0, 0], @(vH, vL) Is/Vt*exp((vH - vL)/Vt), [2, 0]};
c.ref.dGxdp = {[1; -1; 0], [1, 2]};
c.ref.dCxdp = {z3, [0, 0]};
c.ref.lnth = [3, 1];
c.ref.path = 1;
c.ref.names = {'v(n1)', 'v(n2)', 'i(V1)'};
c.checks = [chk(2, sprintf('v(n2) = %.4f V (diode drop)', vd), @(t) vd + 0*t, 1e-3)
            chk(3, sprintf('i(V1) = -%.3f mA', (5 - vd)), @(t) -(5 - vd)*g + 0*t, 1e-6)];
c.sens = sen(1, 2, 'dv(n2)/dg = (V - v)/(g + Id''(v))', ...
    @(t) (5 - vd)/(g + diodeDI(vd)) + 0*t, 0.01);
circuits = [circuits, c];

% ---------------------------------------------------------------- 10
% Same diode across the capacitor of circuit 04: the capacitor charges as
% plain RC until the diode turns on, then is clamped at the diode drop.
c = base(10, '10_diode_clamped_rc.csv', 'RC charging clamped by a diode', 'Hardest (Path 3, C + nonlinear)', ...
    'Circuit 04 with the circuit 09 diode across C1: charges like RC, then clamps near 0.69 V.');
c.h = 1/64; c.time = 8;
c.ref.G = [g, -g, 1; -g, g, 0; 1, 0, 0];
c.ref.C = [0, 0, 0; 0, 1e-3, 0; 0, 0, 0];
c.ref.B = {[0; 0; 1], 5, 0};
c.ref.F = {[0; 1; 0], @(vH, vL) Is*(exp((vH - vL)/Vt) - 1), [2, 0]};
c.ref.dFdx = {[0, 0, 0; 0, 1, 0; 0, 0, 0], @(vH, vL) Is/Vt*exp((vH - vL)/Vt), [2, 0]};
c.ref.dGxdp = {[1; -1; 0], [1, 2]};
c.ref.dCxdp = {z3, [0, 0]};
c.ref.lnth = [3, 1];
c.ref.path = 3;
c.ref.names = {'v(n1)', 'v(n2)', 'i(V1)'};
c.checks = [chk(2, 'early: v(n2) = 5(1 - e^-t) while the diode is off (t <= 0.1 s)', ...
                @(t) 5*(1 - e(t)), 0.007, @(t) t > 0 & t <= 0.1)
            chk(2, sprintf('final: v(n2) = %.4f V, the circuit 09 operating point', vd), ...
                @(t) vd + 0*t, 1e-3, @(t) t >= 7 & t < 8)];
c.sens = sen(1, 2, 'final: dv(n2)/dg = circuit 09 value', ...
    @(t) (5 - vd)/(g + diodeDI(vd)) + 0*t, 0.01, @(t) t >= 7 & t < 8 - 1/64);
circuits = [circuits, c];
end


% ======================================================================

function c = base(id, file, title, level, about)
c.id = id;
c.file = file;
c.title = title;
c.level = level;
c.about = about;
c.h = [];
c.time = [];
c.ref = struct('G', [], 'C', [], 'B', {cell(0, 3)}, 'F', {cell(0, 3)}, ...
    'dFdx', {cell(0, 3)}, 'dGxdp', {cell(0, 2)}, 'dCxdp', {cell(0, 2)}, ...
    'lnth', [], 'path', [], 'x0', [], 'names', {{}});
c.checks = chk(1, '', @(t) 0*t, 0);
c.checks(:) = [];
c.sens = sen(1, 1, '', @(t) 0*t, 0);
c.sens(:) = [];
c.needsX0 = false;
end

function s = chk(row, label, fun, tol, window)
% Known response: x(row, t) = fun(t) within tol (absolute, in V or A).
% window(t) picks the time points checked; default every computed step
% after t = 0 (the solver stores x0 there).
if nargin < 5, window = []; end
s = struct('row', row, 'label', label, 'fun', fun, 'tol', tol, 'window', {window});
end

function s = sen(param, row, label, fun, relTol, window)
% Known sensitivity: M{param}(row, t) = fun(t) within relTol of its peak.
if nargin < 6, window = []; end
s = struct('param', param, 'row', row, 'label', label, 'fun', fun, ...
    'relTol', relTol, 'window', {window});
end
