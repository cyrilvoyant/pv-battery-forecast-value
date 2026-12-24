function [ok, msg] = tests_campagne2()
% TESTS_CAMPAGNE2  Tests run before the campaign. If one fails, the campaign is NOT started.
%  A  tests_serveur: data, toolboxes; RBS, LP-perfect and qelm_cv give the reference values;
%  B  ELM^Q of the paper (clipped prices, inputs per type bounded in [-1, 1]): GPU and CPU give the same weights
%     after the first iteration (relative difference < 1e-6) and, after 8 iterations, close weights and cost (< 1 %);
%  C  forecasts (SISO and MIMO, small network): they run and beat persistence at 24 h.
msg = '';
ok = tests_serveur();
msg = sprintf('A tests_serveur: %d', ok);
if ~ok, return; end

site = charger_site('ausgrid', 70);
D = qelm_data(site, tarif_paire(site, 'spot_AU/brut_AU'), [], [], struct('soc_rep', 48));
bat = bat_params(10, 0.5);
I1 = find(site.idx1);
cfg = struct('Nh', 500, 'lambda', [100 1e4], 'K', 8, 'seed', 1, 'n_ech', 4000, 'nSOC', 5, 'info', 'embedded', ...
             'mem_max', 24e9, 'actions', 4, 'ecretage', [1 99], 'entrees', 'minmax_p', 'gpu', false);
Qc = qelm_train(D, bat, I1, cfg);
J = find(site.idx2);  J = J(1:672);
Qc.beta = Qc.B(:, :, 8, 1);  Qc.c = Qc.C(8, :, 1);
Rc = simulate_policy(D, bat, J, qelm_policy(Qc, D, bat));
if gpuDeviceCount > 0
    cfg.gpu = true;
    Qg = qelm_train(D, bat, I1, cfg);
    Qg.beta = Qg.B(:, :, 8, 1);  Qg.c = Qg.C(8, :, 1);
    Rg = simulate_policy(D, bat, J, qelm_policy(Qg, D, bat));
    b1g = Qg.B(:, :, 1, :);  b1c = Qc.B(:, :, 1, :);
    e1 = norm(b1g(:) - b1c(:)) / norm(b1c(:));   % first iteration: linear algebra only, strict
    eb = norm(Qg.B(:) - Qc.B(:)) / norm(Qc.B(:));   % 8 iterations: looser tolerance
    ec = abs(Rg.cout - Rc.cout) / max(1, abs(Rc.cout));
    okB = Qg.gpu && e1 < 1e-6 && eb < 1e-2 && ec < 1e-2;
    msg = sprintf('%s | B GPU/CPU: difference 1st iteration %.2g, weights %.2g, relative cost %.2g, GPU used %d: %d', ...
                  msg, e1, eb, ec, Qg.gpu, okB);
else
    okB = isfinite(Rc.cout);
    msg = sprintf('%s | B no visible GPU: CPU only, cost %.3f EUR: %d', msg, Rc.cout, okB);
end
ok = ok && okB;

c = struct('Nlag', 48, 'H', 48, 'purge', 48, 'Nh_grid', 200, 'lambda_grid', [1 100], 'seeds', 1, ...
           'echelle_type', true, 'sorties_centrees', true, 'sans_pcv1', true, 'mode', 'siso');
F = elm_forecast(site.pv, site.t, site.idx1, site.idx2, site.fold, c);
c.mode = 'serie';  c.positif = [true true false];
G = elm_forecast([site.pv, site.load, site.price.spot_AU], site.t, site.idx1, site.idx2, site.fold, c);
nS = F.score(end).m.NICES;  nM = G.scores{1}(end).m.NICES;
okC = nS < 1 && nM < 1 && size(G.P, 3) == 3;
msg = sprintf('%s | C forecasts: NICE PV 24 h SISO %.3f, MIMO %.3f: %d', msg, nS, nM, okC);
ok = ok && okC;
end
