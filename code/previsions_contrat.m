function F = previsions_contrat(site, tarif, source, Px, H)
% PREVISIONS_CONTRAT  Forecasts in the format expected by lp_pred.
%
%   F = previsions_contrat(site, tarif, source)          'parfait' (perfect) or 'persistance'
%   F = previsions_contrat(site, tarif, 'elm', Px)       ELM forecasts
%
%   Output: F.pv, F.load, F.buy, F.sell, N x H (H = 48 by default).
%   Row i = forecast issued BEFORE step i; column h = step
%   j = i + h - 1 (column 1 = step i). NaN beyond the end of the data.
%
%   PV and demand: 'parfait' = measurements; 'persistance' = last completed
%   measurement (i-1); 'elm' = Px.pv(i-1, h), Px.load(i-1, h), where Px.x(o, h)
%   is the forecast of x(o + h) issued at origin o (elm_forecast).
%
%   Prices: a published price is the TRUE value, never a forecast.
%     fixe       : always published
%     dayahead   : day j published if j is today, or tomorrow after 13:00
%     tempo      : same, with the color announced at 11:00
%     temps_reel : never published in advance (Australian spot price)
%   Price not published:
%     - if it follows the spot price (tarif.a_achat / a_revente > 0), the forecast
%       spot price replaces the real one in the formula of the tariff (same source
%       as PV and demand; Px.spot for 'elm');
%     - otherwise (Tempo color of the next day before 11:00), price of the same
%       half-hour 24 h earlier, for 'persistance' and 'elm'.
%   Option tarif.sans_publication = true (not used in the paper): day-ahead and Tempo prices are known for
%   the current step only; all the next steps of the horizon are forecast as above.

if nargin < 5, H = 48; end
N = numel(site.pv);
i = (1:N)';
J = i + (0:H-1);   % target step
horsJ = J > N;
J(horsJ) = N;

% ---------- PV and demand ----------
switch source
    case 'parfait'
        F.pv = site.pv(J);  F.load = site.load(J);
    case 'persistance'
        F.pv = repmat([NaN; site.pv(1:N-1)], 1, H);
        F.load = repmat([NaN; site.load(1:N-1)], 1, H);
    case 'elm'
        F.pv = [nan(1, H); Px.pv(1:N-1, 1:H)];
        F.load = [nan(1, H); Px.load(1:N-1, 1:H)];
    otherwise
        error('previsions_contrat: unknown source (%s)', source);
end

% ---------- forecast spot price (for the unpublished prices that follow it) ----------
spot = [];
if ~isempty(tarif.zone) && isfield(site.price, ['spot_' tarif.zone])
    s = site.price.(['spot_' tarif.zone]);
    switch source
        case 'parfait',     spot = s(J);
        case 'persistance', spot = repmat([NaN; s(1:N-1)], 1, H);
        case 'elm'
            if isfield(Px, 'spot'), spot = [nan(1, H); Px.spot(1:N-1, 1:H)];
            else, spot = repmat([NaN; s(1:N-1)], 1, H); end
    end
    s_vrai = s(J);
end

% ---------- prices ----------
t = site.t(:);
jour_i = floor(datenum(t)) .* ones(1, H);
jour_j = floor(datenum(t(J)));
heure_i = (hour(t) + minute(t) / 60) .* ones(1, H);
F.buy  = prix(tarif.buy,  tarif.pub_achat,   tarif.a_achat,   false);
F.sell = prix(tarif.sell, tarif.pub_revente, tarif.a_revente, ...
              tarif.a_revente > 0 && ~contains(tarif.nom, 'brut_'));

champs = {'pv', 'load', 'buy', 'sell'};
for k = 1:4, F.(champs{k})(horsJ) = NaN; end


    function Pp = prix(p, pub, a, ecrete)
        vrai = p(J);
        switch pub
            case 'fixe',       connu = true(N, H);
            case 'dayahead',   connu = jour_j <= jour_i | (jour_j == jour_i + 1 & heure_i >= 13);
            case 'tempo',      connu = jour_j <= jour_i | (jour_j == jour_i + 1 & heure_i >= 11);
            case 'temps_reel', connu = false(N, H);
        end
        % Option sans_publication: NO price published in advance is used; only the current step and the fixed
        % calendars are known, the rest is forecast.
        if isfield(tarif, 'sans_publication') && tarif.sans_publication && any(strcmp(pub, {'dayahead', 'tempo'}))
            connu = false(N, H);  connu(:, 1) = true;
        end
        if strcmp(source, 'parfait'), connu = true(N, H); end
        Pp = vrai;
        inconnu = ~connu;
        if ~any(inconnu(:)), return; end
        if a > 0 && ~isempty(spot)
            if ecrete
                prevu = max(spot, 0);   % export at the spot price, floored at zero
            else
                prevu = vrai - a * s_vrai + a * spot;   % same formula with the forecast spot price
            end
        else
            prevu = p(max(1, J - 48));   % same half-hour, 24 h earlier
        end
        Pp(inconnu) = prevu(inconnu);
    end
end
