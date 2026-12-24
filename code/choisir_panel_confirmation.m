% CHOISIR_PANEL_CONFIRMATION  Draws the 12 confirmation homes, never used before, with the protocol of the panel:
% homes kept by the quality control, home 1 excluded, NO value of the first year copied from the other year
% (code 1 of gapfill); 4 classes (PV-to-demand ratio and annual demand, split at their medians over the eligible
% homes); 3 homes per class; the panel (12) and the development homes (70, 131) are excluded; seed 2027 (seed 2026
% for the panel). Checks first that the panel falls back into its classes.
% Output: data/qc/panel_confirmation.csv (same columns as panel_propose.csv).
ici = fileparts(mfilename('fullpath'));
racine = fileparts(ici);
q = readtable(fullfile(racine, 'data', 'qc', 'ausgrid_qc.csv'));
q = q(strcmpi(string(q.kept), 'true') & q.customer ~= 1, :);   % kept is read as text (True/False)
imp = nan(height(q), 1);
for k = 1:height(q)
    f = fullfile(racine, 'data', 'processed', 'ausgrid', sprintf('cust_%03d.csv.gz', q.customer(k)));
    o = detectImportOptions(f, 'Delimiter', ',');  o = setvartype(o, 'time', 'char');
    m = readtable(f, o);
    t = datetime(extractBefore(string(m.time), 20), 'InputFormat', 'yyyy-MM-dd HH:mm:ss');
    a1 = t < t(1) + calyears(1);
    imp(k) = sum(a1 & (m.pv_code == 1 | m.load_code == 1));
end
q.imp_y1 = imp;
e = q(q.imp_y1 == 0, :);
e.rho = e.pv_kwh_y ./ e.load_kwh_y;
mr = median(e.rho);  ml = median(e.load_kwh_y);
e.strate = (e.rho >= mr) * 2 + (e.load_kwh_y >= ml);
fprintf('eligible homes: %d; medians: PV/demand %.3f, demand %.0f kWh/year\n', height(e), mr, ml);
P = readtable(fullfile(racine, 'data', 'qc', 'panel_propose.csv'));
[ok, ie] = ismember(P.customer, e.customer);
assert(all(ok), 'a home of the panel is not eligible');
assert(all(e.strate(ie) == P.strate), 'classes of the panel not reproduced: different protocol');
fprintf('panel: 12 eligible homes, classes reproduced\n');
exclus = [P.customer; 70; 131];
flux = RandStream('mt19937ar', 'Seed', 2027);
choix = [];
for s = 0:3
    c = e.customer(e.strate == s & ~ismember(e.customer, exclus));
    c = c(randperm(flux, numel(c), 3));
    choix = [choix; sort(c)]; %#ok<AGROW>
    fprintf('class %d: %d candidates, drawn %s\n', s, sum(e.strate == s & ~ismember(e.customer, exclus)), mat2str(sort(c)'));
end
C = e(ismember(e.customer, choix), {'customer', 'imp_y1', 'capacity_kwp', 'pv_kwh_y', 'load_kwh_y', 'rho', 'strate'});
C = sortrows(C, {'strate', 'customer'});
writetable(C, fullfile(racine, 'data', 'qc', 'panel_confirmation.csv'));
disp(C);
