function tarif = tarif_paire(site, nom)
% TARIF_PAIRE  Tariff = pair of prices named 'purchase/export'.
%
%   tarif = tarif_paire(site, 'dyn_DE/spot_DE')
%
%   purchase: flat_DE, flat_FR, flat_ES, hphc_FR, tempo_FR, dyn_DE, dyn_FR,
%             dyn_ES, tou_AU, dyn_AU, spot_DE, spot_FR, spot_ES, spot_AU
%   export:   fr2026, spot_DE, spot_FR, spot_ES, spot_AU (floored at zero), fit_AU,
%             kappa<x> (x times the mean purchase price of the first year),
%             brut_<zone> (spot price NOT floored, for the spot-only tariffs)
%   The columns come from data/processed/prices (EUR/kWh, purchase prices with taxes).
%
%   Tariffs of the paper: dynamic = dyn_<zone>/spot_<zone>, spot only = spot_<zone>/brut_<zone>;
%   tempo_FR/fr2026 is used for development only.
%
%   Publication (when the price of a step is known), for each side:
%     'fixe'       : always (flat, peak and off-peak hours, network + mean spot price)
%     'tempo'      : color of the next day announced at 11:00
%     'dayahead'   : prices of the next day published at 13:00
%     'temps_reel' : Australian spot price, known only after the step
%   a_achat, a_revente: weight of the spot price in the tariff (to rebuild a forecast
%   price from a forecast spot price); zone: zone of the spot price.

parts = strsplit(nom, '/');
a = parts{1};  v = parts{2};
P = site.price;

% ---------- purchase ----------
if startsWith(a, 'spot_')
    buy = P.(a);   % spot price alone, no network charge, no tax
    a_achat = 1;
else
    buy = P.(['buy_' a]);
    a_achat = 0;
    if startsWith(a, 'dyn_'), a_achat = 1; end   % spot price + constant (Europe)
    if strcmp(a, 'dyn_AU'), a_achat = 1.10; end   % (network + spot price) x GST
end
pub_achat = publication(a);

% ---------- export ----------
a_revente = 0;
if startsWith(v, 'kappa')
    % mean purchase price over the first year only (nothing from the test year)
    sell = str2double(extractAfter(v, 'kappa')) * mean(buy(site.idx1)) * ones(size(buy));
    pub_revente = 'fixe';
elseif startsWith(v, 'brut_')
    sell = P.(['spot_' extractAfter(v, 'brut_')]);
    a_revente = 1;
    pub_revente = publication(['spot_' extractAfter(v, 'brut_')]);
else
    sell = P.(['sell_' v]);
    if startsWith(v, 'spot_'), a_revente = 1; end   % max(spot, 0)
    pub_revente = publication(v);
end

zone = regexp(nom, '(DE|FR|ES|AU)', 'match', 'once');
tarif = struct('buy', buy(:), 'sell', sell(:), 'nom', nom, 'zone', zone, ...
               'pub_achat', pub_achat, 'pub_revente', pub_revente, ...
               'a_achat', a_achat, 'a_revente', a_revente);
end


function p = publication(nom)
if any(strcmp(nom, {'dyn_AU', 'spot_AU'}))
    p = 'temps_reel';
elseif contains(nom, 'tempo')
    p = 'tempo';
elseif startsWith(nom, 'dyn_') || startsWith(nom, 'spot_') || strcmp(nom, 'fr2026')
    p = 'dayahead';
else
    p = 'fixe';   % flat, hphc, tou_AU, fit_AU, kappa
end
end
