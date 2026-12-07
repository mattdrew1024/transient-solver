% test_robust_linear_solver.m
% Tests the reusable Section 4 / future Section 8 linear algebra routine.
clear; clc;

% TEST 1: Well-conditioned dense system with two right-hand sides.
A=[4,1;2,3]; Xtrue=[1,2;3,4]; B=A*Xtrue;
[X,info]=solve_linear_robust(A,B);
assert(max(abs(X(:)-Xtrue(:)))<1e-12);
assert(info.maxBackwardError<1e-12);
fprintf('TEST 1 passed: dense multi-RHS solve.\n');

% TEST 2: Strongly scaled but nonsingular matrix.
% Its unscaled rcond is very small, yet a well-defined solution exists.
A=diag([1e-12,1e12]); Xtrue=[2;-3]; B=A*Xtrue;
[X,info]=solve_linear_robust(A,B);
assert(norm(X-Xtrue,inf)<1e-10);
assert(info.maxBackwardError<1e-12);
fprintf('TEST 2 passed: strongly scaled nonsingular system.\n');

% TEST 3: Sparse system with multiple RHS (sensitivity-ready).
A=sparse([6,-1,0;-1,5,-2;0,-2,7]);
Xtrue=[1,2;3,4;5,6]; B=A*Xtrue;
[X,info]=solve_linear_robust(A,B);
assert(norm(X-Xtrue,inf)<1e-11);
assert(info.wasSparse);
fprintf('TEST 3 passed: sparse multi-RHS solve.\n');

% TEST 4: Structurally singular matrix must be rejected.
caught=false;
try
    solve_linear_robust(sparse([1,0;0,0]),[1;0]);
catch ME
    caught=~isempty(strfind(lower(ME.message),'singular'));
end
assert(caught,'Failed to reject structurally singular matrix.');
fprintf('TEST 4 passed: zero-row singularity rejected.\n');

% TEST 5: Nontrivial singular matrix (no empty rows/columns).
caught=false;
try
    solve_linear_robust([1,2;2,4],[1;2]);
catch ME
    caught=~isempty(strfind(lower(ME.message),'singular'));
end
assert(caught,'Failed to reject rank-deficient matrix.');
fprintf('TEST 5 passed: rank-deficient matrix rejected.\n');

fprintf('\nAll robust linear solver tests passed.\n');
