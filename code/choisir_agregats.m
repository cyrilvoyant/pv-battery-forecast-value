% CHOISIR_AGREGATS  Draws the groups of the pooling experiment among the 24 homes of the evaluation
% (panel + confirmation). k = 2, 3, 4, 6, 8, 12: 8 distinct groups drawn without replacement (seed 2028);
% k = 24: one group; k = 1: the 24 homes themselves. Each group gets an identifier >= 1000, which charger_site
% recognizes (PV and demand added up, same prices). Output: data/qc/agregats.csv (id, k, members 'a;b;c').
racine = fileparts(fileparts(mfilename('fullpath')));
pan = readtable(fullfile(racine, 'data', 'qc', 'panel_propose.csv'));
con = readtable(fullfile(racine, 'data', 'qc', 'panel_confirmation.csv'));
reservoir = sort([pan.customer; con.customer])';
assert(numel(reservoir) == 24 && numel(unique(reservoir)) == 24);
rng(2028, 'twister');
ks = [2 3 4 6 8 12];  R = 8;
id = [];  k = [];  membres = strings(0);
n = 1000;
for kk = ks
    vus = strings(0);
    while nnz(k == kk) < R
        g = sort(reservoir(randperm(24, kk)));
        cle = strjoin(string(g), ';');
        if any(vus == cle), continue; end
        vus(end+1) = cle; %#ok<SAGROW>
        n = n + 1;  id(end+1) = n;  k(end+1) = kk;  membres(end+1) = cle; %#ok<SAGROW>
    end
end
n = n + 1;  id(end+1) = n;  k(end+1) = 24;  membres(end+1) = strjoin(string(reservoir), ';');
T = table(id', k', membres', 'VariableNames', {'id', 'k', 'membres'});
writetable(T, fullfile(racine, 'data', 'qc', 'agregats.csv'));
fprintf('%d groups (k = %s), identifiers %d to %d\n', height(T), mat2str(unique(k)), min(id), max(id));
