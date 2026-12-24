function site = charger_test(id)
% CHARGER_TEST  Minimal reading of an Ausgrid home for the tests.
%
%   site = charger_test(id)
%
%   Same fields as charger_site: t, pv, load, price, idx1, idx2, fold.
%   Validation blocks: the first year cut into 4 contiguous quarters.

racine = fullfile(fileparts(mfilename('fullpath')), '..', '..', 'data', 'processed');
m = readtable(fullfile(racine, 'ausgrid', sprintf('cust_%03d.csv.gz', id)));
p = readtable(fullfile(racine, 'prices', 'ausgrid_30min.csv.gz'));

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
