% TEST_LAMBDA_GRILLE  Checks of the grid of lambda.
%   1. one call with a grid = separate calls with each lambda (same seed)
%   2. qelm_cv: changing the data of the second year (outside the pool) changes
%      no validation cost
%   3. very small lambda: finite beta

clearvars;
addpath(fullfile(fileparts(mfilename('fullpath')), '..'));
site = charger_test(3);
tarif = struct('buy', site.price.buy_tempo_FR, 'sell', site.price.sell_fr2026);
D = qelm_data(site, tarif, [], [], struct('soc_rep', 48));
bat = bat_params(5, 0.5);
I = (49:3000)';
c.Nh = 50;  c.seed = 2;  c.K = 6;  c.nSOC = 3;  c.info = 'embedded';  c.mem_max = 2e9;

% ---- 1. grid = separate calls ----
lam = [1e-6 1 1e3];
c.lambda = lam;
Qg = qelm_train(D, bat, I, c);
ecart = 0;
for l = 1:numel(lam)
    c.lambda = lam(l);
    Qs = qelm_train(D, bat, I, c);
    ecart = max(ecart, max(abs(Qs.B(:) - reshape(Qg.B(:, :, :, l), [], 1))) / max(abs(Qs.B(:))));
end
assert(ecart < 1e-10, 'grid and separate calls differ: relative difference %g', ecart);

% ---- 2. the second year has no influence on the validation ----
c.lambda = lam;  c.K_list = [1 3 6];  c.purge = 48;
fold = site.fold;
S1 = qelm_cv(D, bat, fold, c);
D2 = D;  j2 = find(site.idx2);
D2.buy(j2) = 10 * D2.buy(j2);  D2.load(j2) = 3 * D2.load(j2);
S2 = qelm_cv(D2, bat, fold, c);
assert(isequal(S1.cout, S2.cout), 'the validation depends on the second year');

% ---- 3. small lambda: finite ----
assert(all(isfinite(Qg.B(:))), 'beta not finite for a lambda of the grid');

fprintf('test_lambda_grille: OK (difference grid/separate %.1e; choice by validation: K=%d, lambda=%g)\n', ...
    ecart, S1.K, S1.lambda);
