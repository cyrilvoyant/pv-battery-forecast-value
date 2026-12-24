function ok = tests_serveur()
% TESTS_SERVEUR  Reproducibility on another machine: it must give the values of the campaign's compute node
% (R2025a, Linux).
%  T1  data and toolboxes present;
%  T2  RBS on the validation blocks (6 cases) = reference values (difference < 1e-6 EUR);
%  T3  LP-perfect, home 4, spot_DE/brut_DE, 10 kWh, second year = -0.171401 EUR (difference < 1e-5 EUR);
%  T4  qelm_cv, 4 actions, Nh 3000, home 70, Tempo, seed 1, lambda 1e4, K {24, 48} = 1540.699090 and
%      1524.172921 EUR (relative difference < 1e-5).
ok = true;
disp('--- T1 data and toolboxes ---');
ici = fileparts(fileparts(mfilename('fullpath')));
for p = {'../data/processed/ausgrid/cust_004.csv.gz', '../data/processed/prices/ausgrid_30min.csv.gz', ...
         '../data/qc/panel_propose.csv'}
    e = exist(fullfile(ici, p{1}), 'file') > 0;
    fprintf('%d  %s\n', e, p{1});  ok = ok && e;
end
for b = {'linprog', 'intlinprog', 'parpool'}
    e = exist(b{1}) > 0; %#ok<EXIST>
    fprintf('%d  %s\n', e, b{1});  ok = ok && e;
end
if ~ok, disp('T1 FAILED: missing files or toolboxes'); return; end

disp('--- T2 RBS on the validation blocks (about 1 min) ---');  tT = tic;
bat = bat_params(10, 0.5);
ref = {70, 'tempo_FR/fr2026', 1533.689145; 70, 'dyn_DE/spot_DE', 3659.291921; 70, 'dyn_AU/spot_AU', 1295.252431;
       131, 'tempo_FR/fr2026', 1633.423050; 131, 'dyn_DE/spot_DE', 3941.836417; 131, 'dyn_AU/spot_AU', 1477.270860};
for k = 1:size(ref, 1)
    site = charger_site('ausgrid', ref{k, 1});
    D = qelm_data(site, tarif_paire(site, ref{k, 2}), [], [], struct('soc_rep', 48));
    c = 0;
    for f = 1:4
        bloc = find(site.fold == f);  bloc = bloc(bloc >= 49);
        R = simulate_policy(D, bat, bloc, @(i, E) D.pv(i) - D.load(i));
        c = c + R.summary.cost_raw - (R.E(end) - bat.E0) * bat.eta_d * mean(D.buy(bloc));
    end
    e = abs(c - ref{k, 3});
    fprintf('%3d %-16s %.6f (reference %.6f) difference %.2g\n', ref{k, 1}, ref{k, 2}, c, ref{k, 3}, e);
    ok = ok && e < 1e-6;
end

fprintf('T2: %.0f s\n', toc(tT));
disp('--- T3 LP-perfect (about 1 to 3 min) ---');  tT = tic;
site = charger_site('ausgrid', 4);
D = qelm_data(site, tarif_paire(site, 'spot_DE/brut_DE'), [], [], struct('soc_rep', 48));
R = lp_perfect(D, bat, find(site.idx2));
e = abs(R.cout - (-0.171401));
fprintf('LP-perfect %.6f (reference -0.171401) difference %.2g\n', R.cout, e);
ok = ok && e < 1e-5;

fprintf('T3: %.0f s\n', toc(tT));
disp('--- T4 qelm_cv, 4 actions, Nh 3000 (5 to 20 min) ---');
site = charger_site('ausgrid', 70);
D = qelm_data(site, tarif_paire(site, 'tempo_FR/fr2026'), [], [], struct('soc_rep', 48));
cfg = struct('Nh', 3000, 'lambda', 1e4, 'K_list', [24 48], 'n_ech', 2 * 8760, 'nSOC', 5, 'info', 'embedded', ...
             'mem_max', 12e9, 'purge', 48, 'actions', 4, 'seed', 1);
t0 = tic;
S = qelm_cv(D, bat, site.fold, cfg);
loc = [1540.699090; 1524.172921];
e = abs(S.cout_total(:) - loc);
fprintf('K 24: %.6f (reference %.6f) difference %.2g | K 48: %.6f (reference %.6f) difference %.2g | %.0f s\n', ...
    S.cout_total(1), loc(1), e(1), S.cout_total(2), loc(2), e(2), toc(t0));
% The random layer uses the same generator on all machines (elm_init): the Q-iteration then gives the same costs.
ok = ok && all(e ./ loc < 1e-5);
if ok, disp('ALL TESTS: OK'); else, disp('AT LEAST ONE TEST FAILED: do not start the campaign'); end
end
