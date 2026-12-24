% TEST_REGLE_NEGATIF  Shared rule: no discharge at a negative price.
clearvars;
addpath(fullfile(fileparts(mfilename('fullpath')), '..'));
bat = bat_params(10, 0.5);

% simulate_policy: discharge set-point ignored only at the steps with a negative price
D = struct('pv', [0; 0; 0], 'load', [1; 1; 1], 'buy', [-0.1; 0.2; 0.2], 'sell', [0; -0.05; 0.05]);
R = simulate_policy(D, bat, (1:3)', @(i, E) -bat.Pmax);
assert(R.Pdis(1) == 0 && R.Pdis(2) == 0 && R.Pdis(3) > 0);

% a charging set-point is not changed (same trajectory as with positive prices)
R = simulate_policy(D, bat, (1:3)', @(i, E) bat.Pmax);
Dp = D; Dp.buy = abs(D.buy); Dp.sell = abs(D.sell);
Rp = simulate_policy(Dp, bat, (1:3)', @(i, E) bat.Pmax);
assert(isequal(R.Pch, Rp.Pch) && R.Pch(1) > 0);

% causal version: D.regle (price known at the decision) prevails over the true price
Dc = struct('pv', [0; 0; 0], 'load', [1; 1; 1], 'buy', [0.2; 0.2; -0.1], 'sell', [0; 0; 0], ...
            'regle', [false; true; false]);
R = simulate_policy(Dc, bat, (1:3)', @(i, E) -bat.Pmax);
assert(R.Pdis(1) > 0 && R.Pdis(2) == 0 && R.Pdis(3) > 0);

% qelm_data: real-time price (AU) -> rule on the price of i-1; published price -> price of i
site = struct('pv', zeros(4, 1), 'load', ones(4, 1), 'idx1', true(4, 1), ...
              't', datetime(2020, 1, 1) + minutes(30) * (0:3)');
tar = struct('buy', [0.1; -0.1; 0.2; 0.2], 'sell', [0; 0; 0; 0], 'pub_achat', 'temps_reel', 'pub_revente', 'fixe');
Dq = qelm_data(site, tar, [], []);
assert(isequal(Dq.regle, [false; false; true; false]));
tar.pub_achat = 'dayahead';
Dq = qelm_data(site, tar, [], []);
assert(isequal(Dq.regle, [false; true; false; false]));

% storage_plan: spot-only tariff with negative prices -> LP, no discharge at the negative steps
prix = [0.1; -0.2; -0.2; -0.05; 0.3; 0.3];
P = storage_plan(zeros(6, 1), ones(6, 1), prix, prix, bat, 0);
assert(strcmp(P.solver, 'LP'));
assert(all(P.power(prix < 0) >= -1e-9));
assert(P.power(5) < 0);   % discharge as soon as the price is positive again

% lp_perfect replays the plan identically (the rule of the simulator changes nothing)
D = struct('pv', zeros(6, 1), 'load', ones(6, 1), 'buy', prix, 'sell', prix);
R = lp_perfect(D, bat, (1:6)');
assert(all(R.Pdis(prix < 0) == 0));

fprintf('test_regle_negatif: OK (simulator, LP plan, replay of LP-perfect)\n');
