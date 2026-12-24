% EXAMPLE_HOME  One home, one tariff, one test year: the controllers of the paper side by side (about 5 minutes).
%
%   home = 261;  tariff = 'dyn_DE/spot_DE';  run code/example_home       (defaults: home 4, dynamic German tariff)
%
% Training on the first year, test on the second one. The score eta is the share of the attainable saving: 0 = no better
% than without battery, 1 = perfect foresight. Needs the data (see data/README.md). LP-pred with the ELM forecasts is not
% run here, because its forecasts take longer to train: see code/campaign.
if ~exist('home', 'var'), home = 4; end
if ~exist('tariff', 'var'), tariff = 'dyn_DE/spot_DE'; end
addpath(fileparts(mfilename('fullpath')));

site = charger_site('ausgrid', home);              % PV, demand and prices at 30-min steps
T = tarif_paire(site, tariff);                     % purchase and export price series
bat = bat_params(10, 0.5);                         % 10 kWh, 8 kWh usable, 5 kW, 95% each way
D = qelm_data(site, T, [], [], struct('soc_rep', 48));
year1 = find(site.idx1);  year2 = find(site.idx2);

% 1. rule: store the PV surplus, use it later
rbs = @(i, E) site.pv(i) - site.load(i);
% 2. policy learned offline (ELM^Q), setting of the paper: 3k neurons, lambda 30, 48 iterations, seed 5
cfg = struct('Nh', 3000, 'lambda', 30, 'K', 48, 'seed', 5, 'n_ech', 2 * 8760, 'nSOC', 5, 'info', 'embedded', ...
             'mem_max', 2e9, 'actions', 4, 'ecretage', [1 99], 'entrees', 'minmax_p');
fprintf('training of ELM^Q ...\n');
Q = qelm_train(D, bat, year1, cfg);
% 3. predictive control with naive forecasts (LP-pred*): one linear program per half-hour
F = previsions_contrat(site, T, 'persistance');

R = {'no battery', simulate_policy(D, bat, year2, @(i, E) 0)
     'RBS',        simulate_policy(D, bat, year2, rbs)
     'ELM^Q',      simulate_policy(D, bat, year2, qelm_policy(Q, D, bat))
     'LP-perfect', lp_perfect(D, bat, year2)};
fprintf('LP-pred* (17,520 linear programs) ...\n');
R(end+1, :) = {'LP-pred*', lp_pred(D, bat, year2, F)};
J0 = R{1, 2}.cout;  Jp = R{4, 2}.cout;
fprintf('\nhome %d, tariff %s, one year\n%-12s %10s %8s %8s\n', home, tariff, 'controller', 'cost (EUR)', 'eta', 'cycles');
for k = [1 2 3 5 4]
    fprintf('%-12s %10.2f %8.2f %8.0f\n', R{k, 1}, R{k, 2}.cout, (J0 - R{k, 2}.cout) / (J0 - Jp), R{k, 2}.summary.cycles_stock);
end
