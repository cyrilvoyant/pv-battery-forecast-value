function r = tache_E1_futur(foyer, tarif_nom, Nh, reglage, sortie, coeurs, opt_elmq, dprev)
% TACHE_E1_FUTUR  Main experiment for ELM^Q-ahead: the state holds, in place of the past 48 prices, the next 48
% prices as LP-pred sees them: published prices at their true value, otherwise the forecast spot price chosen for
% this home as for LP-pred (SISO or MIMO, validation error on the first year). Same training as ELM^Q (opt_elmq).
% One row: controller 'ELMQ-futur', 10 kWh, second year.
% RESUME: task skipped if its CSV exists.
maxNumCompThreads(coeurs);
if isfield(opt_elmq, 'gpu') && opt_elmq.gpu, fin_gpu = onCleanup(@liberer_gpu); end %#ok<NASGU>
config = sprintf('ausgrid_%03d|C10|%s', foyer, tarif_nom);
fichier = fullfile(sortie, sprintf('futur_Nh%d_%03d_%s.csv', Nh, foyer, regexprep(tarif_nom, '/', '-')));
o = rmfield(opt_elmq, intersect(fieldnames(opt_elmq), {'gpu', 'dprev'}));
signature = jsonencode(struct('Nh', Nh, 'reglage', reglage, 'opt', o, 'foyer', foyer, 'tarif', tarif_nom));
if isfile(fichier)
    A = readtable(fichier, 'TextType', 'string');
    if ismember('signature', A.Properties.VariableNames) && all(A.signature == signature), r = 'already done'; return; end
end
tdeb = tic;
site = charger_site('ausgrid', foyer);
tarif = tarif_paire(site, tarif_nom);
bat = bat_params(10, 0.5);
D = qelm_data(site, tarif, [], [], struct('soc_rep', 48));
D = prix_futurs(D, site, tarif, spot_prevu(foyer, tarif.zone, dprev));
cfg = struct('Nh', Nh, 'lambda', reglage.lambda, 'K', reglage.K, 'seed', reglage.seed, 'n_ech', 2 * 8760, ...
             'nSOC', 5, 'info', 'futur', 'mem_max', 24e9, 'actions', 4);
for of = setdiff(fieldnames(opt_elmq)', {'info', 'dprev'}), cfg.(of{1}) = opt_elmq.(of{1}); end
t0 = tic;
Q = qelm_train(D, bat, find(site.idx1), cfg);
t_app = toc(t0);
Q.beta = Q.B(:, :, reglage.K, 1);  Q.c = Q.C(reglage.K, :, 1);
R = simulate_policy(D, bat, find(site.idx2), qelm_policy(Q, D, bat));
T = table(string(config), string(tarif_nom), "ELMQ-futur", R.cout, R.cout_brut, R.summary.cycles_stock, t_app, Nh, ...
          reglage.lambda, reglage.K, reglage.seed, 'VariableNames', {'config', 'tarif', 'controleur', 'cout', 'cout_brut', ...
          'cycles_stock', 't_apprentissage_s', 'Nh', 'lambda', 'K', 'graine'});
T.signature = string(signature);
writetable(T, fichier);
arch = fullfile(sortie, 'archives');  if ~isfolder(arch), mkdir(arch); end
traj = struct('E', single(R.E), 'Pch', single(R.Pch), 'Pdis', single(R.Pdis), 'signature', signature); %#ok<NASGU>
save(fullfile(arch, sprintf('futur_Nh%d_%03d_%s.mat', Nh, foyer, regexprep(tarif_nom, '/', '-'))), '-struct', 'traj');
r = sprintf('ok (%.0f s)', toc(tdeb));
end


function P = spot_prevu(foyer, zone, dprev)
% forecast of the spot price of the zone, chosen as for LP-pred (tache_E1_2): in Australia, shared SISO or spot
% part of the MIMO of the home, after the validation error on the first year; in Europe, shared SISO; [] without zone
P = [];
if isempty(zone), return; end
S = load(fullfile(dprev, sprintf('000_siso_spot_%s.mat', zone)));
P = double(S.P);
if strcmp(zone, 'AU') && foyer > 0 && isfile(fullfile(dprev, sprintf('%03d_mimo.mat', foyer)))
    M = load(fullfile(dprev, sprintf('%03d_mimo.mat', foyer)));
    if mean(M.errc(97:144)) < mean(S.errc(1:48)), P = double(M.P(:, :, 3)); end
end
end
