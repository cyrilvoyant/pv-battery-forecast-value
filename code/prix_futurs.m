function D = prix_futurs(D, site, tarif, Pspot)
% PRIX_FUTURS  Prices of the next 48 steps as LP-pred sees them (state of ELM^Q-ahead).
% D.buy_fut, D.sell_fut (N x 48, column 1 = step i): published prices at their true value (day-ahead after
% 13:00, Tempo after 11:00, fixed tariffs); prices not published are replaced by the forecast spot price (Pspot,
% N x 48, same convention as elm_forecast) in the formula of the tariff, exactly as previsions_contrat does for
% LP-pred. The 'futur' state of ELM^Q (qelm_state) uses them IN PLACE OF the past 48 prices.
% Edges (first step, end of the data): price of the current step.
N = numel(site.pv);
Px = struct('pv', zeros(N, 48), 'load', zeros(N, 48));
if ~isempty(Pspot), Px.spot = Pspot; end
F = previsions_contrat(site, tarif, 'elm', Px);
for c = {'buy', 'sell'}
    M = F.(c{1});
    manque = ~isfinite(M);
    if any(manque(:))
        ref = repmat(D.(c{1})(:), 1, size(M, 2));
        M(manque) = ref(manque);
    end
    D.([c{1} '_fut']) = M;
end
end
