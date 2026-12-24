% TEST_LP_PRED_MASQUE  LP-pred plans with the discharge mask known at the decision.
% Toy case: 2 steps, no PV, demand 2 kW, purchase [0.5; 0.1], export [-0.1; 0]; export price in real time
% (known after the step) -> mask [no; yes].
% Perfect forecasts: LP-pred must discharge 1 kW in the first step; cost 0.500000 EUR
% (0.414625 EUR is the cost of the global plan of LP-perfect, with another horizon).
% Then only the future values are changed: the first decision does not move.
if ~exist('dossier_code', 'var'), dossier_code = fullfile(fileparts(mfilename('fullpath')), '..'); end
addpath(dossier_code);
bat = bat_params(2, 0.5);
D = struct('pv', [0; 0], 'load', [2; 2], 'buy', [0.5; 0.1], 'sell', [-0.1; 0], ...
           'regle', [false; true], 'buy_i_connu', true, 'sell_i_connu', false);
H = 48;
F = struct('pv', nan(2, H), 'load', nan(2, H), 'buy', nan(2, H), 'sell', nan(2, H));
for c = {'pv', 'load', 'buy', 'sell'}
    F.(c{1})(1, 1:2) = D.(c{1})';
    F.(c{1})(2, 1) = D.(c{1})(2);
end
R = lp_pred(D, bat, (1:2)', F);
assert(abs(R.Pdis(1) - 1) < 1e-6, 'first decision: discharge of 1 kW expected');
assert(abs(R.cout - 0.5) < 1e-6, 'expected LP-pred cost: 0.500000 EUR');
% causality: the future value (step 2) is changed, not the forecast issued before step 1
D2 = D;  D2.pv(2) = 5;  D2.load(2) = 0.3;  D2.buy(2) = 0.9;  D2.sell(2) = 0.4;
R2 = lp_pred(D2, bat, (1:2)', F);
assert(abs(R2.Pdis(1) - R.Pdis(1)) < 1e-9 && abs(R2.Pch(1) - R.Pch(1)) < 1e-9, 'the first decision depends on future values');
fprintf('test_lp_pred_masque: OK (discharge %.3f kW, cost %.6f EUR, first decision unchanged)\n', R.Pdis(1), R.cout);
