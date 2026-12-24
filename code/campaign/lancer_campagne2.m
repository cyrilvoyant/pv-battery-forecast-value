% LANCER_CAMPAGNE2  Runs the whole campaign of the paper on a compute node (64 cores, 256 GB, one GPU).
% 9 sizes of ELM^Q (30 to 20k neurons), 5 seeds; SISO and MIMO forecasts with 5k neurons; ELM^Q trained with
% clipped prices (1st and 99th percentiles) and inputs scaled per type in [-1, 1]. Its outputs are not centered:
% centering removes the implicit discount of the ridge penalty and degrades the dynamic tariffs.
%
% START: lancer.m, then lancer_futur.m, then lancer_tout.m (batch jobs with 63 workers).
% RESUME: same command; everything already written is kept (forecasts: one file per model;
% selection: one CSV per task and a saved point per block and lambda; main experiment: after each controller).
%
% Steps (parfeval scheduler on the pool of the batch job):
%   0) tests (tests_campagne2): reproducibility, and same results on GPU and CPU; STOP if one fails;
%   1) forecasts: 12 homes x (SISO PV, SISO demand, MIMO) + spot prices DE, FR, ES, AU (SISO);
%   2) selection: 9 sizes x 2 development homes x 5 tariffs x 5 seeds, 8 lambda x 8 K;
%      aggregated by agreger2 as soon as a size is complete;
%   3) main experiment (E1): 12 homes x 8 tariffs per size (variants of ELM^Q; all controllers at 3k), after
%      the forecasts of the home. Budgets: cores, memory, simultaneous GPU tasks.
% Outputs: results/runs/ (journal.txt, etat_taches.csv, previsions/, selection/, E1_Nh<N>/).
if ~exist('mode_essai', 'var'), mode_essai = false; end   % local trial: tiny grids, no GPU
ici = fileparts(mfilename('fullpath'));
code = fileparts(ici);
racine = fileparts(code);
addpath(code);  addpath(ici);
sortie = fullfile(racine, 'results', 'runs');
if mode_essai, sortie = [sortie '_essai']; end
if exist('sortie_imposee', 'var'), sortie = sortie_imposee; end   % e.g. a trial in a separate folder
dsel = fullfile(sortie, 'selection');  dprev = fullfile(sortie, 'previsions');
for d = {sortie, dsel, dprev}, if ~isfolder(d{1}), mkdir(d{1}); end, end
diary(fullfile(sortie, 'journal.txt'));  diary on;
journal = @(t) fprintf('[%s] %s\n', datestr(now, 'yyyy-mm-dd HH:MM:SS'), t);
journal(sprintf('start of lancer_campagne2, MATLAB %s, root %s', version, racine));

% ---------------- parameters ----------------
foyers_dev = [70 131];
tarifs_sel = {'tempo_FR/fr2026', 'dyn_DE/spot_DE', 'dyn_AU/spot_AU', 'spot_DE/brut_DE', 'spot_AU/brut_AU'};
graines = 1:5;
lambdas = [10 30 100 300 1e3 3e3 1e4 1e5];
Ks = [4 8 16 24 32 48 72 96];
% setting of ELM^Q: clipped prices + inputs per type in [-1, 1], outputs NOT centered
opt_base = struct('ecretage', [1 99], 'entrees', 'minmax_p');
cfg_prev = struct('Nlag', 48, 'H', 48, 'purge', 48, 'Nh_grid', 5000, 'lambda_grid', [1e-2 1e-1 1 10 100 1e3 1e4], ...
                  'seeds', 1, 'echelle_type', true, 'sorties_centrees', true, 'sans_pcv1', true);
%        Nh   sel. mem. (GB)  E1 mem. (GB)  cores  priority  GPU
tailles = [3000    4    6    1    1   0;
             30    1    2    1    3   0;
            100    1    2    1    3   0;
            300    1.5  2.5  1    3   0;
           1000    2    3    1    3   0;
           5000    6    8    1    5   0;
           8000    4    6    2    5   1;
          10000    4    6    2    5   1;
          20000    6    8    2    6   1];
Nh_ref = 3000;
panel = readtable(fullfile(racine, 'data', 'qc', 'panel_propose.csv'));
foyers_E1 = panel.customer';
tarifs_E1 = {'dyn_DE/spot_DE', 'spot_DE/brut_DE', 'dyn_FR/spot_FR', 'spot_FR/brut_FR', ...
             'dyn_ES/spot_ES', 'spot_ES/brut_ES', 'dyn_AU/spot_AU', 'spot_AU/brut_AU'};
modeles_prev = {'siso_pv', 'siso_load', 'mimo'};
zones = {'DE', 'FR', 'ES', 'AU'};
% resources of the session, set by hand (automatic detection sees the whole node)
if ~exist('coeurs_session', 'var'), coeurs_session = 64; end
if ~exist('memoire_session_Go', 'var'), memoire_session_Go = 256; end
if ~exist('gpu_max', 'var'), gpu_max = 4; end   % simultaneous GPU tasks
budget_coeurs = coeurs_session;  budget_Go = floor(0.85 * memoire_session_Go);
if mode_essai
    tailles = [50 1 1 1 1 0; 100 1 1 1 3 0];  Nh_ref = 50;  graines = 1;  lambdas = [1e2 1e4];  Ks = [8 24];
    tarifs_sel = {'dyn_DE/spot_DE', 'spot_AU/brut_AU'};  foyers_dev = 70;  foyers_E1 = 4;
    tarifs_E1 = {'spot_AU/brut_AU', 'dyn_DE/spot_DE'};
    cfg_prev.Nh_grid = 100;  cfg_prev.lambda_grid = [1 100];
    budget_Go = 8;  budget_coeurs = 3;  gpu_max = 0;  coeurs_session = 3;
end
% variant 'futur' (ELM^Q-ahead): state with the next 48 prices of LP-pred in place of the past prices;
% selection in selection_futur/, results in E1futur_Nh<N>/; the 9 sizes, 3k and more on the GPU
if ~exist('variante', 'var'), variante = 'base'; end
if strcmp(variante, 'futur')
    dsel = fullfile(sortie, 'selection_futur');  if ~isfolder(dsel), mkdir(dsel); end
    % NESTED forecasts of the spot price (cross-validated over 48 horizons) in a separate folder for the selection;
    % the test uses the price forecasts of LP-pred: same price information
    dprev_cv = fullfile(sortie, 'previsions_cv');  if ~isfolder(dprev_cv), mkdir(dprev_cv); end
    opt_base.info = 'futur';  opt_base.dprev = dprev_cv;
    if ~mode_essai, tailles(tailles(:, 1) >= 3000, 6) = 1; end   % 3k and more on the GPU (fast), 30 to 1k on the CPU
end
% partial run: tailles_a_faire = [20000] -> these sizes only (selection, then E1)
if exist('tailles_a_faire', 'var'), tailles = tailles(ismember(tailles(:, 1), tailles_a_faire), :); end
Nhs = tailles(:, 1)';
journal(sprintf('grids: lambda %s; K %s; seeds %s; opt ELM^Q %s', mat2str(lambdas), mat2str(Ks), ...
    mat2str(graines), jsonencode(opt_base)));

% ---------------- 0) tests ----------------
if ~mode_essai
    journal('tests (reproducibility, GPU) ...');
    [ok, msg] = tests_campagne2();
    journal(msg);
    assert(ok, 'TESTS FAILED: campaign NOT started (see the log)');
end

% without a visible GPU, 8k, 10k and 20k run on the CPU with their CPU memory needs
if ~mode_essai && gpuDeviceCount == 0 && any(tailles(:, 6))
    journal('NO VISIBLE GPU: 8k, 10k and 20k computed on the CPU (9, 11 and 24 GB per selection task)');
    tailles(tailles(:, 1) == 8000, [2 3 6]) = [9 10 0];
    tailles(tailles(:, 1) == 10000, [2 3 6]) = [11 12 0];
    tailles(tailles(:, 1) == 20000, [2 3 4 6]) = [24 26 4 0];
end
% ---------------- tasks ----------------
taches = struct('id', {}, 'type', {}, 'Nh', {}, 'fn', {}, 'args', {}, 'mem', {}, 'coeurs', {}, 'gpu', {}, ...
                'prio', {}, 'dep', {}, 'etat', {});
dspot = dprev;
if strcmp(variante, 'futur')
    dspot = dprev_cv;   % the forecasts of the panel homes already exist
    for f = foyers_E1
        for m = [modeles_prev, {'000_siso_spot_DE', '000_siso_spot_FR', '000_siso_spot_ES', '000_siso_spot_AU'}]
            if startsWith(m{1}, '000_'), fp = fullfile(dprev, [m{1} '.mat']); else, fp = fullfile(dprev, sprintf('%03d_%s.mat', f, m{1})); end
            assert(isfile(fp), 'variant futur: forecast of the campaign missing (%s)', fp);
        end
    end
else
    for f = foyers_E1
        for m = modeles_prev
            taches(end+1) = tache(sprintf('prev_%03d_%s', f, m{1}), "prev", 0, @tache_prevision2, ...
                {f, m{1}, dprev, cfg_prev, 2}, 3, 2, 0, 0, {}); %#ok<SAGROW>
        end
    end
end
for z = zones
    taches(end+1) = tache(sprintf('prev_000_siso_spot_%s', z{1}), "prev", 0, @tache_prevision2, ...
        {0, ['siso_spot_' z{1}], dspot, cfg_prev, 2}, 3, 2, 0, 0, {}); %#ok<SAGROW>
end
% variant 'futur': the selections depend on the nested forecasts of the spot price
dep_sel = {};
if strcmp(variante, 'futur'), dep_sel = cellfun(@(z) ['prev_000_siso_spot_' z], zones, 'UniformOutput', false); end
for q = 1:size(tailles, 1)
    Nh = tailles(q, 1);
    opt = opt_base;  opt.gpu = logical(tailles(q, 6));
    for f = foyers_dev, for t = 1:numel(tarifs_sel), for g = graines
        taches(end+1) = tache(sprintf('sel_Nh%d_%s_f%03d_g%d', Nh, regexprep(tarifs_sel{t}, '/', '-'), f, g), "sel", Nh, ...
            @tache_selection2, {Nh, tarifs_sel{t}, f, g, lambdas, Ks, dsel, tailles(q, 4), opt}, tailles(q, 2), ...
            tailles(q, 4), tailles(q, 6), tailles(q, 5), dep_sel); %#ok<SAGROW>
    end, end, end
end
nsel = numel(foyers_dev) * numel(tarifs_sel) * numel(graines);
% ---------------- confirmation: 12 homes never used before, FROZEN settings ----------------
% data/qc/panel_confirmation.csv (choisir_panel_confirmation.m: same protocol as the panel, seed 2027). Forecasts
% of the new homes, then E1 at each size with the setting already selected (no new selection); with the variant
% 'futur', ELM^Q-ahead on these homes too. Outputs E1conf_Nh<N>/.
if ~exist('confirmation', 'var'), confirmation = false; end
% sizes whose selection may be aggregated although incomplete (not needed after a complete run)
if ~exist('tolerer_incomplet', 'var'), tolerer_incomplet = []; end
foyers_conf = [];
if confirmation
    Cf = readtable(fullfile(racine, 'data', 'qc', 'panel_confirmation.csv'));
    foyers_conf = Cf.customer';
    if mode_essai, foyers_conf = foyers_conf(1); end
    for f = foyers_conf
        for m = modeles_prev
            taches(end+1) = tache(sprintf('prev_%03d_%s', f, m{1}), "prev", 0, @tache_prevision2, ...
                {f, m{1}, dprev, cfg_prev, 2}, 3, 2, 0, 0, {}); %#ok<SAGROW>
        end
    end
    dsel_base = fullfile(sortie, 'selection');
    for q = 1:size(tailles, 1)
        Nh = tailles(q, 1);
        try
            regb = agreger2(dsel_base, Nh, foyers_dev, tarifs_sel, graines, lambdas, Ks, ismember(Nh, tolerer_incomplet));
        catch e
            journal(sprintf('confirmation: no setting at Nh %d (%s)', Nh, e.message));  continue
        end
        journal(sprintf('confirmation Nh %d: frozen setting lambda %g, K %d, seed %d%s', Nh, regb.lambda, regb.K, regb.seed, ...
            iif_txt(regb.groupes_manquants)));
        optb = rmfield(opt_base, intersect(fieldnames(opt_base), {'info', 'dprev'}));  optb.gpu = logical(tailles(q, 6));
        % E1 of the panel missing at this size: run with the same setting
        dE1p = fullfile(sortie, sprintf('E1_Nh%d', Nh));
        if ~isfolder(dE1p)
            mkdir(dE1p);
            journal(sprintf('E1 of the panel at Nh %d: started (setting above)', Nh));
            for f = foyers_E1
                for t = 1:numel(tarifs_E1)
                    taches(end+1) = tache(sprintf('E1_Nh%d_%03d_%s', Nh, f, regexprep(tarifs_E1{t}, '/', '-')), "E1", Nh, ...
                        @tache_E1_2, {f, tarifs_E1{t}, Nh, struct('lambda', regb.lambda, 'K', regb.K, 'seed', regb.seed), ...
                        dE1p, Nh ~= Nh_ref, tailles(q, 4), optb, dprev}, tailles(q, 3), tailles(q, 4), tailles(q, 6), ...
                        tailles(q, 5) + 1, {}); %#ok<SAGROW>
                end
            end
        end
        dE1c = fullfile(sortie, sprintf('E1conf_Nh%d', Nh));  if ~isfolder(dE1c), mkdir(dE1c); end
        for f = foyers_conf
            dep = cellfun(@(m) sprintf('prev_%03d_%s', f, m), modeles_prev, 'UniformOutput', false);
            for t = 1:numel(tarifs_E1)
                taches(end+1) = tache(sprintf('E1conf_Nh%d_%03d_%s', Nh, f, regexprep(tarifs_E1{t}, '/', '-')), "E1", Nh, ...
                    @tache_E1_2, {f, tarifs_E1{t}, Nh, struct('lambda', regb.lambda, 'K', regb.K, 'seed', regb.seed), ...
                    dE1c, Nh ~= Nh_ref, tailles(q, 4), optb, dprev}, tailles(q, 3), tailles(q, 4), tailles(q, 6), ...
                    tailles(q, 5) + 1, dep); %#ok<SAGROW>
            end
        end
    end
end
% ---------------- pooling: saving against the number of homes, FROZEN settings ----------------
% data/qc/agregats.csv (choisir_agregats.m): groups of k homes (k = 2 to 24) among the 24 homes of the evaluation,
% PV and demand added up (charger_site, identifiers >= 1000), shared battery of 10 k kWh and 5 k kW. ELM^Q with the
% setting already selected at Nh_agreg (no new selection), SISO and MIMO forecasts of the groups with 5k neurons
% (chosen by validation), same price forecasts, same controllers as E1. Outputs E1agreg_Nh<N>/. Only these tasks
% are run: all others are removed from the list.
if ~exist('agregation', 'var'), agregation = false; end
if agregation
    if ~exist('Nh_agreg', 'var'), Nh_agreg = 5000; end
    G = readtable(fullfile(racine, 'data', 'qc', 'agregats.csv'), 'TextType', 'string');
    if mode_essai, G = G(1, :); end
    for z = zones
        assert(isfile(fullfile(dprev, sprintf('000_siso_spot_%s.mat', z{1}))), 'pooling: forecast of the spot price %s missing', z{1});
    end
    if mode_essai
        q = 1;  Nh_agreg = tailles(1, 1);  regb = struct('lambda', 100, 'K', 8, 'seed', 1);
    else
        q = find(tailles(:, 1) == Nh_agreg);
        assert(~isempty(q), 'pooling: size %d missing from the table (tailles_a_faire)', Nh_agreg);
        regb = agreger2(fullfile(sortie, 'selection'), Nh_agreg, foyers_dev, tarifs_sel, graines, lambdas, Ks);
    end
    journal(sprintf('pooling: %d groups (k = %s), Nh %d, frozen setting lambda %g, K %d, seed %d', height(G), ...
        mat2str(unique(G.k)'), Nh_agreg, regb.lambda, regb.K, regb.seed));
    optb = rmfield(opt_base, intersect(fieldnames(opt_base), {'info', 'dprev'}));  optb.gpu = false;
    dE1a = fullfile(sortie, sprintf('E1agreg_Nh%d', Nh_agreg));  if ~isfolder(dE1a), mkdir(dE1a); end
    for i = 1:height(G)
        f = G.id(i);
        for m = modeles_prev
            taches(end+1) = tache(sprintf('ag_prev_%04d_%s', f, m{1}), "prev", 0, @tache_prevision2, ...
                {f, m{1}, dprev, cfg_prev, 2}, 3, 2, 0, 0, {}); %#ok<SAGROW>
        end
        dep = cellfun(@(m) sprintf('ag_prev_%04d_%s', f, m), modeles_prev, 'UniformOutput', false);
        for t = 1:numel(tarifs_E1)
            taches(end+1) = tache(sprintf('ag_E1_Nh%d_%04d_%s', Nh_agreg, f, regexprep(tarifs_E1{t}, '/', '-')), "E1", ...
                Nh_agreg, @tache_E1_2, {f, tarifs_E1{t}, Nh_agreg, struct('lambda', regb.lambda, 'K', regb.K, ...
                'seed', regb.seed), dE1a, false, tailles(q, 4), optb, dprev, 10 * G.k(i)}, tailles(q, 3), tailles(q, 4), ...
                0, tailles(q, 5) + 1, dep); %#ok<SAGROW>
        end
    end
end
% ---------------- E2: cost of the forecast errors, one forecast at a time ----------------
% tache_E2_2: PV, demand, purchase price, export price, each alone and then together; error = s x out-of-block
% residuals of the first year, redrawn by whole days, s = niveaux_e2 (alpha in the paper); LP-pred; panel homes,
% 8 tariffs; forecasts of the campaign (never recomputed). Outputs E2x/e2_<home>_<tariff>.csv.
if ~exist('e2', 'var'), e2 = false; end
if e2
    if ~exist('niveaux_e2', 'var'), niveaux_e2 = [0.5 1 1.5 2]; end
    de2 = fullfile(sortie, 'E2x');  if ~isfolder(de2), mkdir(de2); end
    for f = foyers_E1
        for m = modeles_prev
            assert(isfile(fullfile(dprev, sprintf('%03d_%s.mat', f, m{1}))), 'E2: forecast missing (%03d_%s)', f, m{1});
        end
        for t = 1:numel(tarifs_E1)   % one task per group: short critical path (MILP of the AU tariffs)
            grs = {'ref', 'pv', 'load', 'prix', 'achat', 'vente', 'tout'};
            if startsWith(tarifs_E1{t}, 'spot_'), grs = {'ref', 'pv', 'load', 'prix', 'tout'}; end   % purchase = export
            for gr = grs
                taches(end+1) = tache(sprintf('e2_%03d_%s_%s', f, regexprep(tarifs_E1{t}, '/', '-'), gr{1}), "E2", 0, ...
                    @tache_E2_2, {f, tarifs_E1{t}, de2, dprev, 1, niveaux_e2, gr{1}}, 3, 1, 0, 4, {}); %#ok<SAGROW>
            end
        end
    end
    journal(sprintf('E2: %d homes x %d tariffs, levels %s, factors pv, load, prix, achat and vente (dynamic tariffs), tout', ...
        numel(foyers_E1), numel(tarifs_E1), mat2str(niveaux_e2)));
end
if agregation || e2, taches = taches(startsWith({taches.id}, {'ag_', 'e2_'})); end   % these tasks only
% fast resume: forecasts already written are marked as done without starting a task
for k = 1:numel(taches)
    a = taches(k).args;
    % only forecasts with the SAME configuration are marked as done here; the selections check
    % their own signature (fast task)
    if taches(k).type ~= "prev", continue; end
    fp = fullfile(a{3}, sprintf('%03d_%s.mat', a{1}, a{2}));
    if isfile(fp)
        c = cfg_prev;  if startsWith(a{2}, 'siso_spot_'), c.cv_complet = true; end
        A = load(fp, 'signature');
        if isfield(A, 'signature') && strcmp(A.signature, jsonencode(struct('cfg', c, 'modele', a{2}, 'foyer', a{1})))
            taches(k).etat = "ok";
        end
    end
end
journal(sprintf('resume: %d tasks already done (forecasts, selections) out of %d', sum([taches.etat] == "ok"), numel(taches)));
reglages = containers.Map('KeyType', 'double', 'ValueType', 'any');
if agregation || e2, for N = Nhs, reglages(N) = struct(); end, end   % pooling, E2: neither selection nor E1 of the panel

% ---------------- pool (that of the batch job, otherwise a local one) ----------------
p = gcp('nocreate');
if isempty(p), p = parpool('Processes', max(1, min(coeurs_session, feature('numcores')) - 1)); end
nW = p.NumWorkers;
journal(sprintf('pool: %d workers; budgets %g GB, %d cores, %d GPU tasks; %d initial tasks', ...
    nW, budget_Go, budget_coeurs, gpu_max, numel(taches)));

% ---------------- scheduler ----------------
futurs = parallel.FevalFuture.empty;  idf = [];  mem_occ = 0;  c_occ = 0;  g_occ = 0;
debut = containers.Map('KeyType', 'char', 'ValueType', 'double');
duree = containers.Map('KeyType', 'char', 'ValueType', 'double');
t_depart = tic;  t_point = tic;  periode = 300;  if mode_essai, periode = 30; end
while true
    if toc(t_point) >= periode   % progress report
        t_point = tic;
        fprintf('\n===== PROGRESS (%s, elapsed %s) - %d running, %g GB, %d cores, %d GPU =====\n', ...
            datestr(now, 'HH:MM'), datestr(toc(t_depart) / 86400, 'dd:HH:MM'), numel(futurs), mem_occ, c_occ, g_occ);
        cles = strcat([taches.type]', "_", string([taches.Nh]'));
        for gg = unique(cles, 'stable')'
            m = cles == gg;  ids = {taches(m).id};  etats = [taches(m).etat];
            d = cellfun(@(x) iif_duree(duree, x), ids);  d = d(isfinite(d));
            if isempty(d), dm = '-'; else, dm = sprintf('%.0f min', mean(d) / 60); end
            fprintf('  %-10s %4d/%-4d done, %3d running, %2d failed; mean duration %s\n', gg, sum(etats == "ok"), ...
                numel(etats), sum(etats == "encours"), sum(etats == "echec"), dm);
        end
    end
    for j = numel(futurs):-1:1   % finished tasks
        if strcmp(futurs(j).State, 'finished')
            k = idf(j);
            if isKey(debut, taches(k).id), duree(taches(k).id) = (now - debut(taches(k).id)) * 86400; end
            if isempty(futurs(j).Error)
                taches(k).etat = "ok";  journal(sprintf('end %s: %s', taches(k).id, fetchOutputs(futurs(j))));
            else
                taches(k).etat = "echec";  journal(sprintf('FAILED %s: %s', taches(k).id, futurs(j).Error.message));
            end
            mem_occ = mem_occ - taches(k).mem;  c_occ = c_occ - taches(k).coeurs;  g_occ = g_occ - taches(k).gpu;
            futurs(j) = [];  idf(j) = [];
        end
    end
    for q = 1:size(tailles, 1)   % selection complete -> setting -> E1
        Nh = tailles(q, 1);
        if isKey(reglages, Nh), continue; end
        ks = find([taches.type] == "sel" & [taches.Nh] == Nh);
        if numel(ks) == nsel && all([taches(ks).etat] == "ok")
            try
                reg = agreger2(dsel, Nh, foyers_dev, tarifs_sel, graines, lambdas, Ks);
                reglages(Nh) = reg;
                journal(sprintf('setting Nh %d: lambda %g, K %d, seed %d (rank %.3f, second %.3f; edge lambda %d, K %d)', ...
                    Nh, reg.lambda, reg.K, reg.seed, reg.rang, reg.rang_second, reg.bord_lambda, reg.bord_K));
                if strcmp(variante, 'futur'), dE1 = fullfile(sortie, sprintf('E1futur_Nh%d', Nh));
                else, dE1 = fullfile(sortie, sprintf('E1_Nh%d', Nh)); end
                if ~isfolder(dE1), mkdir(dE1); end
                opt = opt_base;  opt.gpu = logical(tailles(q, 6));
                for f = [foyers_E1, foyers_conf * strcmp(variante, 'futur')]
                    if f == 0, continue; end
                    dep = [arrayfun(@(z) sprintf('prev_000_siso_spot_%s', z{1}), zones, 'UniformOutput', false), ...
                           cellfun(@(m) sprintf('prev_%03d_%s', f, m), modeles_prev, 'UniformOutput', false)];
                    for t = 1:numel(tarifs_E1)
                        rg = struct('lambda', reg.lambda, 'K', reg.K, 'seed', reg.seed);
                        if strcmp(variante, 'futur')
                            dEf = dE1;  pre = 'E1futur';  dep = {};   % panel: forecasts of the campaign, checked at the start
                            if ismember(f, foyers_conf)   % confirmation: forecasts of the new homes
                                dEf = fullfile(sortie, sprintf('E1futurconf_Nh%d', Nh));  if ~isfolder(dEf), mkdir(dEf); end
                                dep = cellfun(@(m) sprintf('prev_%03d_%s', f, m), modeles_prev, 'UniformOutput', false);
                                pre = 'E1futurconf';
                            end
                            fn = @tache_E1_futur;  ar = {f, tarifs_E1{t}, Nh, rg, dEf, tailles(q, 4), opt, dprev};
                        else
                            fn = @tache_E1_2;  ar = {f, tarifs_E1{t}, Nh, rg, dE1, Nh ~= Nh_ref, tailles(q, 4), opt, dprev};  pre = 'E1';
                        end
                        taches(end+1) = tache(sprintf('%s_Nh%d_%03d_%s', pre, Nh, f, regexprep(tarifs_E1{t}, '/', '-')), "E1", Nh, ...
                            fn, ar, tailles(q, 3), tailles(q, 4), tailles(q, 6), tailles(q, 5) + 1, dep); %#ok<SAGROW>
                    end
                end
            catch e
                reglages(Nh) = struct();  journal(sprintf('AGGREGATION Nh %d FAILED: %s', Nh, e.message));
            end
        elseif any([taches(ks).etat] == "echec")
            reglages(Nh) = struct();  journal(sprintf('selection Nh %d incomplete (failures): no E1 at this size', Nh));
        end
    end
    att = find([taches.etat] == "attente");   % starts: priority, dependencies, budgets
    [~, o] = sort([taches(att).prio]);  att = att(o);
    faits = string({taches([taches.etat] == "ok").id});
    for k = att
        if numel(futurs) >= nW, break; end
        % a failed dependency is looked for BEFORE waiting for the others (otherwise endless wait)
        if any(ismember(string(taches(k).dep), string({taches([taches.etat] == "echec").id})))
            taches(k).etat = "echec";  journal(sprintf('DROPPED %s: a dependency failed', taches(k).id));  continue
        end
        if ~all(ismember(string(taches(k).dep), faits)), continue; end
        if mem_occ + taches(k).mem > budget_Go || c_occ + taches(k).coeurs > budget_coeurs, continue; end
        if taches(k).gpu && g_occ + 1 > gpu_max, continue; end
        futurs(end+1) = parfeval(p, taches(k).fn, 1, taches(k).args{:}); %#ok<SAGROW>
        idf(end+1) = k; %#ok<SAGROW>
        debut(taches(k).id) = now;
        taches(k).etat = "encours";
        mem_occ = mem_occ + taches(k).mem;  c_occ = c_occ + taches(k).coeurs;  g_occ = g_occ + taches(k).gpu;
        journal(sprintf('start %s (%d running, %g GB, %d cores, %d GPU)', taches(k).id, numel(futurs), ...
            mem_occ, c_occ, g_occ));
    end
    E = struct2table(rmfield(taches, {'args', 'fn', 'dep'}));
    try, writetable(E, fullfile(sortie, 'etat_taches.csv')); catch, end
    if isempty(futurs) && ~any([taches.etat] == "attente") && all(isKey(reglages, num2cell(Nhs))), break; end
    pause(20);
end
journal(sprintf('END: %d tasks ok, %d failed', sum([taches.etat] == "ok"), sum([taches.etat] == "echec")));
diary off;


function t = tache(id, type, Nh, fn, args, mem, coeurs, gpu, prio, dep)
t = struct('id', id, 'type', type, 'Nh', Nh, 'fn', fn, 'args', {args}, 'mem', mem, 'coeurs', coeurs, 'gpu', gpu, ...
           'prio', prio, 'dep', {dep}, 'etat', "attente");
end

function d = iif_duree(duree, id)
if isKey(duree, id), d = duree(id); else, d = NaN; end
end

function s = iif_txt(m)
if strlength(string(m)) > 0, s = sprintf(' (incomplete selection, groups removed: %s)', m); else, s = ''; end
end
