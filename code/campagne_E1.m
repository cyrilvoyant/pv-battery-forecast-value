% CAMPAGNE_E1  Main experiment: same homes and tariffs, all controllers.
%
%   no battery, RBS, RBS-causal,
%   ELM^Q (embedded), ELM-pred* (persistence), ELM-pred (ELM forecast), ELM-perfect,
%   LP-pred* (persistence), LP-pred (ELM forecast), LP-perfect.
%   In the paper, this script is called by campaign/tache_E1_2.m, which sets the
%   variables below and gives the forecasts (Px_impose) and the setting of ELM^Q
%   (reglage_E1). Published prices are never forecast (previsions_contrat).
%   Results: <sortie_E1>/resultats<suffixe>.csv + one MAT archive per configuration
%   (resuming: a configuration is skipped if all its rows are present with the
%   same fingerprint).
%
%   Variables set before the call: sites_E1 (cell of {dataset, id}), tarifs_E1,
%   capacite_E1 (kWh), Nh_campagne (ELM^Q), Nh_prev (forecasts), essai (short trial),
%   suffixe (file resultats<suffixe>.csv, one per parallel process),
%   seulement_previsions (true: computes and stores the forecasts, then stops;
%   they do not depend on the setting of ELM^Q).
%   Stored forecasts: results/previsions_E1/ (key = series, Nh, version of the forecast code).

ici = fileparts(mfilename('fullpath'));
addpath(ici);
racine = fullfile(ici, '..', 'results');
if ~exist('essai', 'var'), essai = false; end
if ~exist('Nh_campagne', 'var'), Nh_campagne = 3000; end
if ~exist('Nh_prev', 'var'), Nh_prev = 3000; end
if ~exist('capacite_E1', 'var'), capacite_E1 = 10; end
if ~exist('tarifs_E1', 'var')
    tarifs_E1 = {'dyn_DE/spot_DE', 'dyn_AU/spot_AU', 'spot_AU/brut_AU', 'tempo_FR/fr2026'};
end
if ~exist('sites_E1', 'var')
    panel = readtable(fullfile(ici, '..', 'data', 'qc', 'panel_propose.csv'));
    sites_E1 = arrayfun(@(c) {'ausgrid', c}, panel.customer(1:3:end), 'UniformOutput', false);
end

if ~exist('suffixe', 'var'), suffixe = ''; end
if ~exist('seulement_previsions', 'var'), seulement_previsions = false; end
cache = fullfile(racine, 'previsions_E1');
if ~exist(cache, 'dir'), mkdir(cache); end

% ---------- setting of ELM^Q ----------
% Optional variables:
%   actions_E1 (3 or 4), reglage_E1 = struct('lambda', 'K', 'seed') (otherwise read from the selection),
%   mem_max_E1 (memory of the cache of qelm_train, 2e9 by default), sortie_E1 (output folder).
if ~exist('actions_E1', 'var'), actions_E1 = 3; end
assert(isscalar(actions_E1) && ismember(actions_E1, [3 4]), 'campagne_E1: actions_E1 must be 3 or 4');
suffixe_A = '';  if actions_E1 ~= 3, suffixe_A = sprintf('_A%d', actions_E1); end
if ~exist('mem_max_E1', 'var'), mem_max_E1 = 2e9; end
if essai || seulement_previsions
    elmq = struct('Nh', Nh_campagne, 'lambda', 100, 'K', 8, 'seed', 1);
elseif exist('reglage_E1', 'var')
    elmq = struct('Nh', Nh_campagne, 'lambda', reglage_E1.lambda, 'K', reglage_E1.K, 'seed', reglage_E1.seed);
else
    G = readtable(fullfile(racine, sprintf('selection_elmq_Nh%d%s', Nh_campagne, suffixe_A), 'rang_moyen.csv'));
    [~, ib] = min(G.mean_rang);
    elmq = struct('Nh', Nh_campagne, 'lambda', G.lambda(ib), 'K', G.K(ib), 'seed', G.graine(ib));
end
elmq.n_ech = 2 * 8760;  elmq.soc_rep = 48;
% Optional: opt_elmq (options of qelm_train: ecretage, centrer, entrees, gpu) and
% Px_impose (forecasts computed beforehand: .pv, .load, .spot_<zone>, N x 48, .version, .scores)
if ~exist('opt_elmq', 'var'), opt_elmq = struct(); end
if ~exist('Px_impose', 'var'), Px_impose = []; end
cfg_prev = struct('Nlag', 48, 'H', 48, 'purge', 48, 'Nh_grid', Nh_prev, ...
                  'lambda_grid', [1e-2 1 1e2 1e3], 'seeds', 1);
empreinte = sprintf('Q%d_l%g_K%d_g%d%s_P%d_%s', elmq.Nh, elmq.lambda, elmq.K, elmq.seed, suffixe_A, Nh_prev, ...
                    version_code_E1(ici));
if ~isempty(fieldnames(opt_elmq)) || ~isempty(Px_impose)
    vp = '';  if ~isempty(Px_impose), vp = Px_impose.version; end
    empreinte = sprintf('%s_o%s', empreinte, md5court([jsonencode(opt_elmq) vp]));
end

sortie = fullfile(racine, 'campagne_E1');
if exist('sortie_E1', 'var'), sortie = sortie_E1; end
if essai, sortie = fullfile(racine, 'campagne_E1_essai'); end
archives = fullfile(sortie, 'archives');
if ~exist(archives, 'dir'), mkdir(archives); end
fichier = fullfile(sortie, ['resultats' suffixe '.csv']);
controleurs = {'sans_stockage', 'RBS', 'RBS-causal', 'ELMQ', 'ELM-pred*', 'ELM-pred', 'ELM-perfect', ...
               'LP-pred*', 'LP-pred', 'LP-perfect'};
% seulement_elmq_E1 = true -> only the variants of ELM^Q (and the home without battery) are
% computed (RBS and LP do not depend on the size of the ELM: computed once, at the reference size)
if ~exist('seulement_elmq_E1', 'var'), seulement_elmq_E1 = false; end
if seulement_elmq_E1, controleurs = {'sans_stockage', 'ELMQ', 'ELM-pred*', 'ELM-pred', 'ELM-perfect'}; end
faites = strings(0);
if exist(fichier, 'file')
    A = readtable(fichier, 'TextType', 'string');
    A = A(A.empreinte == empreinte, :);
    for c = unique(A.config)'
        if all(ismember(controleurs, A.controleur(A.config == c))), faites(end+1) = c; end %#ok<SAGROW>
    end
end

for s = 1:numel(sites_E1)
    [jeu, id] = sites_E1{s}{:};
    site = charger_site(jeu, id);
    if isnumeric(id), idtxt = sprintf('%03d', id); else, idtxt = id; end
    bat = bat_params(capacite_E1, 0.5);
    J2 = find(site.idx2);
    if essai, J2 = J2(1:672); end   % trial: only two weeks of test

    % ---------- PV and demand forecasts: one ELM per series ----------
    if isempty(Px_impose)
    Fpv = prevision_cache(site.pv, site, cfg_prev, [jeu '_' idtxt '_pv'], cache, ici);
    Fld = prevision_cache(site.load, site, cfg_prev, [jeu '_' idtxt '_load'], cache, ici);
    prev_scores = {'PV', Fpv.score(1).m, Fpv.score(end).m; 'demand', Fld.score(1).m, Fld.score(end).m};
    else   % forecasts of the campaign (SISO or MIMO chosen by validation)
    Fpv = struct('P', Px_impose.pv);  Fld = struct('P', Px_impose.load);
    prev_scores = Px_impose.scores;
    end

    % forecast of the spot price if it enters a price that is not published in advance: real time (AU) or
    % next day before 13:00 (day-ahead); same price series for all homes of a dataset
    c = cfg_prev;  c.positif = false;
    Fspot = struct();
    for k = 1:numel(tarifs_E1)
        tarif = tarif_paire(site, tarifs_E1{k});
        suit = (tarif.a_achat > 0 && ~strcmp(tarif.pub_achat, 'fixe')) || ...
               (tarif.a_revente > 0 && ~strcmp(tarif.pub_revente, 'fixe'));
        z = tarif.zone;
        if suit && ~isfield(Fspot, z)
            if isempty(Px_impose)
                Fspot.(z) = prevision_cache(site.price.(['spot_' z]), site, c, [jeu '_spot_' z], cache, ici);
            else
                Fspot.(z) = struct('P', Px_impose.(['spot_' z]));
            end
        end
    end
    if seulement_previsions, continue; end

    for k = 1:numel(tarifs_E1)
        tnom = tarifs_E1{k};
        config = sprintf('%s_%s|C%g|%s', jeu, idtxt, capacite_E1, tnom);
        if any(faites == config), continue; end
        tarif = tarif_paire(site, tnom);
        Px = struct('pv', Fpv.P, 'load', Fld.P);
        if isfield(Fspot, tarif.zone), Px.spot = Fspot.(tarif.zone).P; end
        Fc_per = previsions_contrat(site, tarif, 'persistance');
        Fc_elm = previsions_contrat(site, tarif, 'elm', Px);
        lignes = {};
        arch = struct('config', config, 'empreinte', empreinte, 'elmq', elmq, 'cfg_prev', cfg_prev, 'bat', bat);
        % saved point AFTER EACH CONTROLLER (same fingerprint), deleted once the configuration is written
        ckpt = fullfile(archives, ['reprise_' regexprep(config, '[|/]', '_') '.mat']);
        if isfile(ckpt)
            C = load(ckpt);
            if isequal(C.empreinte, empreinte), lignes = C.lignes;  arch = C.arch; end
        end
        fait = @(nom) ~isempty(lignes) && any(strcmp(lignes(:, 3), nom));

        D = qelm_data(site, tarif, [], [], struct('soc_rep', elmq.soc_rep));
        net = D.load(J2) - D.pv(J2);
        c0 = sum(D.buy(J2) .* max(net, 0) - D.sell(J2) .* max(-net, 0)) * bat.dt;
        if ~fait('sans_stockage')
            lignes(end+1, :) = {config, tnom, 'sans_stockage', c0, c0, 0, NaN, 0, 0, NaN, '', empreinte}; %#ok<SAGROW>
        end

        if ~seulement_elmq_E1 && ~fait('RBS')
            R = simulate_policy(D, bat, J2, @(i, E) D.pv(i) - D.load(i));
            lignes(end+1, :) = une_ligne(config, tnom, 'RBS', R, NaN, 0, 0, '', empreinte); %#ok<SAGROW>
            save(ckpt, 'lignes', 'arch', 'empreinte');
        end
        if ~seulement_elmq_E1 && ~fait('RBS-causal')
            R = simulate_policy(D, bat, J2, @(i, E) D.pv(i - 1) - D.load(i - 1));
            lignes(end+1, :) = une_ligne(config, tnom, 'RBS-causal', R, NaN, 0, 0, '', empreinte); %#ok<SAGROW>
            save(ckpt, 'lignes', 'arch', 'empreinte');
        end

        % ---------- ELM^Q and its three levels of information ----------
        variantes = {'ELMQ', 'embedded', []; 'ELM-pred*', 'forecast', Fc_per; ...
                     'ELM-pred', 'forecast', Fc_elm; 'ELM-perfect', 'perfect', []};
        for v = 1:4
            if fait(variantes{v, 1}), continue; end
            Dv = qelm_data(site, tarif, variantes{v, 3}, [], struct('soc_rep', elmq.soc_rep));
            cfg = struct('Nh', elmq.Nh, 'lambda', elmq.lambda, 'K', elmq.K, 'seed', elmq.seed, ...
                         'n_ech', elmq.n_ech, 'nSOC', 5, 'info', variantes{v, 2}, 'mem_max', mem_max_E1, ...
                         'actions', actions_E1);
            for of = fieldnames(opt_elmq)', cfg.(of{1}) = opt_elmq.(of{1}); end
            t0 = tic;
            Q = qelm_train(Dv, bat, find(site.idx1), cfg);
            t_app = toc(t0);
            Q.beta = Q.B(:, :, elmq.K, 1);
            if isfield(Q, 'C'), Q.c = Q.C(elmq.K, :, 1); end   % constant term (cfg.centrer)
            R = simulate_policy(Dv, bat, J2, qelm_policy(Q, Dv, bat));
            arch.(matlab.lang.makeValidName(variantes{v, 1})) = trajectoire_E1(R);
            lignes(end+1, :) = une_ligne(config, tnom, variantes{v, 1}, R, t_app, Q.n_stored, Q.n_fitted, '', empreinte); %#ok<SAGROW>
            save(ckpt, 'lignes', 'arch', 'empreinte');
        end

        % ---------- LP over a rolling horizon and LP-perfect ----------
        if ~seulement_elmq_E1 && ~fait('LP-pred*')
            R = lp_pred(D, bat, J2, Fc_per);
            arch.LP_pred_per = trajectoire_E1(R);  arch.LP_pred_per.solver = R.solver;
            lignes(end+1, :) = une_ligne(config, tnom, 'LP-pred*', R, NaN, 0, 0, solveurs(R.solver), empreinte); %#ok<SAGROW>
            save(ckpt, 'lignes', 'arch', 'empreinte');
        end
        if ~seulement_elmq_E1 && ~fait('LP-pred')
            R = lp_pred(D, bat, J2, Fc_elm);
            arch.LP_pred = trajectoire_E1(R);  arch.LP_pred.solver = R.solver;
            lignes(end+1, :) = une_ligne(config, tnom, 'LP-pred', R, NaN, 0, 0, solveurs(R.solver), empreinte); %#ok<SAGROW>
            save(ckpt, 'lignes', 'arch', 'empreinte');
        end
        if ~seulement_elmq_E1 && ~fait('LP-perfect')
            R = lp_perfect(D, bat, J2);
            arch.LP = trajectoire_E1(R);  arch.LP.solver = R.solver;  arch.LP.solver_output = R.solver_output;
            lignes(end+1, :) = une_ligne(config, tnom, 'LP-perfect', R, NaN, 0, 0, char(string(R.solver)), empreinte); %#ok<SAGROW>
            save(ckpt, 'lignes', 'arch', 'empreinte');
        end

        arch.prev_scores = prev_scores;
        save(fullfile(archives, [regexprep(config, '[|/]', '_') '.mat']), '-struct', 'arch');
        T = cell2table(lignes, 'VariableNames', {'config', 'tarif', 'controleur', 'cout', 'cout_brut', ...
            'cycles_stock', 't_apprentissage_s', 'param_stockes', 'param_ajustables', ...
            't_decision_median_s', 'solveur', 'empreinte'});
        if exist(fichier, 'file'), writetable(T, fichier, 'WriteMode', 'append'); else, writetable(T, fichier); end
        if isfile(ckpt), delete(ckpt); end
        fprintf('%s :\n', config);
        for r = 1:size(lignes, 1), fprintf('   %-12s %8.1f EUR\n', lignes{r, 3}, lignes{r, 4}); end
    end
end


function l = une_ligne(config, tnom, ctrl, R, t_app, ns, nf, solv, emp)
td = NaN;
if isfield(R.summary, 'decision_median_s'), td = R.summary.decision_median_s; end
l = {config, tnom, ctrl, R.cout, R.cout_brut, R.summary.cycles_stock, t_app, ns, nf, td, solv, emp};
end

function s = solveurs(v)
% summary of the solvers used over the steps (e.g. "LP:17000 MILP:520")
[u, ~, k] = unique(string(v));
s = char(strjoin(u + ":" + string(accumarray(k, 1)), ' '));
end

function tr = trajectoire_E1(R)
tr = struct('E', single(R.E), 'Pch', single(R.Pch), 'Pdis', single(R.Pdis), ...
            'Pimp', single(R.Pimp), 'Pexp', single(R.Pexp), 'summary', R.summary);
end

function F = prevision_cache(x, site, cfg, nom, dossier, ici)
% ELM forecast of a series: computed once, then read.
md = java.security.MessageDigest.getInstance('MD5');
for f = {'elm_forecast.m', 'elm_fit.m', 'elm_init.m', 'elm_hidden.m', 'elm_predict.m', 'charger_site.m'}
    p = fullfile(ici, f{1});
    if exist(p, 'file'), md.update(uint8(fileread(p))); end
end
md.update(uint8(jsonencode(cfg)));
h = lower(reshape(dec2hex(typecast(md.digest(), 'uint8'))', 1, []));
fichier = fullfile(dossier, sprintf('%s_P%d_%s.mat', nom, cfg.Nh_grid, h(1:8)));
if exist(fichier, 'file')
    F = load(fichier);
    return
end
F = elm_forecast(x, site.t, site.idx1, site.idx2, site.fold, cfg);
F = struct('P', F.P, 'score', F.score);
save(fichier, '-struct', 'F');
end

function h = version_code_E1(ici)
f = {'bat_step.m', 'simulate_policy.m', 'trajectory_summary.m', 'lp_perfect.m', 'lp_pred.m', ...
     'storage_plan.m', 'qelm_train.m', 'qelm_state.m', 'qelm_data.m', 'qelm_act.m', 'qelm_policy.m', ...
     'elm_forecast.m', 'elm_fit.m', 'elm_init.m', 'previsions_contrat.m', 'tarif_paire.m', ...
     'charger_site.m', 'campagne_E1.m'};
md = java.security.MessageDigest.getInstance('MD5');
for k = 1:numel(f)
    p = fullfile(ici, f{k});
    if exist(p, 'file'), md.update(uint8(fileread(p))); end
end
h = lower(reshape(dec2hex(typecast(md.digest(), 'uint8'))', 1, []));
h = h(1:8);
end


function h = md5court(txt)
% short fingerprint (8 characters) of a text
md = java.security.MessageDigest.getInstance('MD5');
md.update(uint8(txt));
h = lower(reshape(dec2hex(typecast(md.digest(), 'uint8'))', 1, []));
h = h(1:8);
end
