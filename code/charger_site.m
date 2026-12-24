function site = charger_site(jeu, id)
% CHARGER_SITE  Reads a home at 30-min steps, with its price series.
%
%   site = charger_site('ausgrid', 54)
%
%   Fields: t, pv, load (kW), price (struct of the price columns, EUR/kWh),
%           idx1, idx2 (first and second year), fold (0, or 1..4 = seasonal blocks
%           of the first year), nom.
%   Files written by data/scripts (prep_ausgrid.py, build_prices.py).
%   The 'cossmic' dataset served in early tests; it is not used in the paper.

racine = fullfile(fileparts(mfilename('fullpath')), '..', 'data', 'processed');
switch lower(jeu)
    case 'ausgrid'
        if id >= 1000   % group of homes (pooling): data/qc/agregats.csv, PV and demand added up
            G = readtable(fullfile(racine, '..', 'qc', 'agregats.csv'), 'TextType', 'string');
            mb = str2double(split(G.membres(G.id == id), ';'))';
            assert(~isempty(mb) && all(isfinite(mb)), 'charger_site: unknown group %d', id);
            m = lire_csv(fullfile(racine, 'ausgrid', sprintf('cust_%03d.csv.gz', mb(1))));
            for j = mb(2:end)
                mj = lire_csv(fullfile(racine, 'ausgrid', sprintf('cust_%03d.csv.gz', j)));
                assert(isequal(mj.time, m.time), 'charger_site: different time stamps in group %d', id);
                m.pv_kw = m.pv_kw + mj.pv_kw;  m.load_kw = m.load_kw + mj.load_kw;
            end
            site.membres = mb;
        else
            m = lire_csv(fullfile(racine, 'ausgrid', sprintf('cust_%03d.csv.gz', id)));
        end
        p = lire_csv(fullfile(racine, 'prices', 'ausgrid_30min.csv.gz'));
        site.nom = sprintf('ausgrid_%03d', id);
    case 'cossmic'
        m = lire_csv(fullfile(racine, 'cossmic', sprintf('%s_30min.csv.gz', id)));
        p = lire_csv(fullfile(racine, 'prices', sprintf('cossmic_%s_30min.csv.gz', id)));
        site.nom = ['cossmic_' id];
    otherwise
        error('charger_site: unknown dataset (%s)', jeu);
end
assert(height(m) == height(p), 'measurements and prices of different lengths');
% regular 30-min step, same time stamps for measurements and prices
assert(all(diff(m.time) == minutes(30)), 'charger_site: irregular time step (%s)', jeu);
assert(isequal(m.time, p.time), 'charger_site: time stamps of measurements and prices differ');

site.t = m.time;
site.pv = m.pv_kw;
site.load = m.load_kw;
site.price = table2struct(p(:, 2:end), 'ToScalar', true);

N = numel(site.t);
site.idx1 = site.t < site.t(1) + calyears(1);
site.idx2 = ~site.idx1;
n1 = nnz(site.idx1);
site.fold = zeros(N, 1);
site.fold(1:n1) = min(4, 1 + floor((0:n1-1)' / (n1 / 4)));
end


function T = lire_csv(f)
% Time stamps read as text, then converted: CoSSMic appends a time zone (+00:00, UTC)
% that readtable took for a separator.
o = detectImportOptions(f, 'Delimiter', ',');
o = setvartype(o, 'time', 'char');
T = readtable(f, o);
T.time = datetime(extractBefore(string(T.time), 20), 'InputFormat', 'yyyy-MM-dd HH:mm:ss');
end
