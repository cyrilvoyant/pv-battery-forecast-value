function r = tache_selection2(Nh, tarif_nom, foyer, graine, lambdas, Ks, dossier, coeurs, opt_elmq)
% TACHE_SELECTION2  One selection task of ELM^Q: validation by blocks of the first year (qelm_cv) for ONE
% (Nh, tariff, development home, seed) and the whole grid lambdas x Ks, with the options of ELM^Q (opt_elmq:
% clipped prices, inputs per type, GPU). Writes one CSV per task.
% RESUME: task skipped if its complete CSV exists; otherwise qelm_cv restarts from its saved point.
maxNumCompThreads(coeurs);
if isfield(opt_elmq, 'gpu') && opt_elmq.gpu, fin_gpu = onCleanup(@liberer_gpu); end %#ok<NASGU>
base = fullfile(dossier, sprintf('sel_Nh%d_%s_f%03d_g%d', Nh, regexprep(tarif_nom, '/', '-'), foyer, graine));
fichier = [base '.csv'];
attendu = numel(lambdas) * numel(Ks);
% signature of the configuration (options, grids, seed, code) in the CSV; a CSV or a saved point of another
% configuration is never reused
signature = signature_selection(Nh, tarif_nom, foyer, graine, lambdas, Ks, opt_elmq);
if isfile(fichier)
    T = readtable(fichier, 'TextType', 'string');
    if height(T) == attendu && all(isfinite(T.cout_validation)) && ismember('signature', T.Properties.VariableNames) ...
            && all(T.signature == signature)
        r = 'already done'; return
    end
end
tdeb = tic;
site = charger_site('ausgrid', foyer);
tarif = tarif_paire(site, tarif_nom);
D = qelm_data(site, tarif, [], [], struct('soc_rep', 48));
Dsrc = D;
if isfield(opt_elmq, 'info') && strcmp(opt_elmq.info, 'futur')   % variant 'futur': prices to come
    % to validate block f, the forecast prices of ALL blocks come from models that have never seen f
    % (nested forecasts Pcv(:, :, f)); data specific to each outer block (qelm_cv accepts Dsrc(f))
    zone = tarif.zone;
    if isempty(zone)
        Dsrc = prix_futurs(D, site, tarif, []);
    else
        S = load(fullfile(opt_elmq.dprev, sprintf('000_siso_spot_%s.mat', zone)), 'Pcv');
        assert(isfield(S, 'Pcv'), 'tache_selection2: nested forecasts missing for the spot price %s', zone);
        Pcv = S.Pcv;
        Dsrc = @(f) prix_futurs(D, site, tarif, double(Pcv(:, :, f)));
    end
end
bat = bat_params(10, 0.5);
cfg = struct('Nh', Nh, 'lambda', lambdas, 'K_list', Ks, 'n_ech', 2 * 8760, 'nSOC', 5, 'info', 'embedded', ...
             'mem_max', 24e9, 'purge', 48, 'actions', 4, 'seed', graine, 'reprise', [base '_reprise.mat'], ...
             'signature_reprise', signature);
for of = setdiff(fieldnames(opt_elmq)', {'dprev'}), cfg.(of{1}) = opt_elmq.(of{1}); end
S = qelm_cv(Dsrc, bat, site.fold, cfg);
lignes = {};
for l = 1:numel(S.lambda_list)
    for j = 1:numel(S.K_list)
        lignes(end+1, :) = {foyer, tarif_nom, graine, S.lambda_list(l), S.K_list(j), S.cout_total(j, l), Nh}; %#ok<AGROW>
    end
end
T = cell2table(lignes, 'VariableNames', {'foyer', 'tarif', 'graine', 'lambda', 'K', 'cout_validation', 'Nh'});
T.t_s = repmat(toc(tdeb), height(T), 1);
T.signature = repmat(string(signature), height(T), 1);
writetable(T, fichier);
if isfile(cfg.reprise), delete(cfg.reprise); end
r = sprintf('ok (%.0f s)', toc(tdeb));
end


function s = signature_selection(Nh, tarif_nom, foyer, graine, lambdas, Ks, opt_elmq)
% signature of a selection task: complete configuration and fingerprint of the training and validation code
ici = fileparts(fileparts(mfilename('fullpath')));
o = rmfield(opt_elmq, intersect(fieldnames(opt_elmq), {'gpu', 'dprev'}));
md = java.security.MessageDigest.getInstance('MD5');
for f = {'qelm_train.m', 'qelm_cv.m', 'qelm_rollout.m', 'qelm_state.m', 'qelm_data.m', 'qelm_act.m', 'qelm_consigne.m', ...
         'ecreter_prix.m', 'prix_futurs.m', 'elm_init.m', 'elm_hidden.m', 'bat_step.m', 'charger_site.m', 'tarif_paire.m'}
    p = fullfile(ici, f{1});
    if exist(p, 'file'), md.update(uint8(fileread(p))); end
end
h = lower(reshape(dec2hex(typecast(md.digest(), 'uint8'))', 1, []));
s = jsonencode(struct('Nh', Nh, 'tarif', tarif_nom, 'foyer', foyer, 'graine', graine, 'lambdas', lambdas, 'Ks', Ks, ...
                      'opt', o, 'code', h(1:12)));
end
