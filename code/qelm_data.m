function D = qelm_data(site, tarif, P_pv, P_load, opts)
% QELM_DATA  Gathers what the controllers need for a home and a tariff.
%
%   D = qelm_data(site, tarif)                        no forecast
%   D = qelm_data(site, tarif, Fc, [], opts)          with the forecasts of previsions_contrat
%   D = qelm_data(site, tarif, P_pv, P_load, opts)    (older form)
%
%   Fc : struct of previsions_contrat (pv, load, buy, sell, N x H); only
%        column 1 is used = step i, forecast issued before i.
%   P_pv, P_load : N x H matrices of elm_forecast (origin o, target o + h);
%        D.pv_hat1(i) = P(i-1, 1).
%   opts.soc_rep : number of copies of the state of charge in the state (48 in the paper)
%   opts.ordinal : true to add 3 ordinal variables (default false, not used
%                  in the paper)
%   opts.pool    : steps used for the thresholds of the ordinal variables
%                  (default: first year). In cross-validation, give the training
%                  pool so that the validated block has no influence.

if nargin < 5, opts = struct(); end
if ~isfield(opts, 'ordinal'), opts.ordinal = false; end
if ~isfield(opts, 'pool'), opts.pool = site.idx1; end
if ~isfield(opts, 'soc_rep'), opts.soc_rep = 1; end
D.soc_rep = opts.soc_rep;   % number of copies of the state of charge in the state (qelm_state)

D.pv   = site.pv(:);
D.load = site.load(:);
D.buy  = tarif.buy(:);
D.sell = tarif.sell(:);
% is the price of the current step known at the decision? (no for the Australian
% spot price, known only after the step)
D.buy_i_connu  = ~(isfield(tarif, 'pub_achat')   && strcmp(tarif.pub_achat, 'temps_reel'));
D.sell_i_connu = ~(isfield(tarif, 'pub_revente') && strcmp(tarif.pub_revente, 'temps_reel'));
% rule "negative price -> no discharge" on the price KNOWN at the decision:
% price of i if it is published, otherwise that of i-1
bc = D.buy;  if ~D.buy_i_connu,  bc = [D.buy(1); D.buy(1:end-1)];  end
sc = D.sell; if ~D.sell_i_connu, sc = [D.sell(1); D.sell(1:end-1)]; end
D.regle = bc < 0 | sc < 0;
N = numel(D.pv);

% calendar variables (6)
t  = site.t(:);
hh = hour(t) + minute(t) / 60;
dw = weekday(t);   % 1 = Sunday ... 7 = Saturday
dy = day(t, 'dayofyear');
D.cal = [sin(2*pi*hh/24),   cos(2*pi*hh/24), ...
         sin(2*pi*dw/7),    cos(2*pi*dw/7), ...
         sin(2*pi*dy/365.25), cos(2*pi*dy/365.25)];

% ordinal variables with 3 levels (1 low, 2 medium, 3 high), optional
% at decision step i: PV and demand of step i-1 (last measured), price of step i
D.ord = zeros(N, 0);
if opts.ordinal
    q_pv   = terciles(D.pv(opts.pool));
    q_load = terciles(D.load(opts.pool));
    q_buy  = terciles(D.buy(opts.pool));
    niveau = @(x, q) 1 + (x > q(1)) + (x > q(2));
    D.ord = ones(N, 3);
    D.ord(2:N, 1) = niveau(D.pv(1:N-1),   q_pv);
    D.ord(2:N, 2) = niveau(D.load(1:N-1), q_load);
    D.ord(:, 3)   = niveau(D.buy, q_buy);
    D.seuils = struct('pv', q_pv, 'load', q_load, 'buy', q_buy);
end

% forecast of step i, issued before i
D.pv_hat1   = nan(N, 1);
D.load_hat1 = nan(N, 1);
D.buy_hat1  = nan(N, 1);
D.sell_hat1 = nan(N, 1);
if nargin >= 3 && isstruct(P_pv)
    % forecasts of previsions_contrat: column 1 = step i
    D.pv_hat1 = P_pv.pv(:, 1);    D.load_hat1 = P_pv.load(:, 1);
    D.buy_hat1 = P_pv.buy(:, 1);  D.sell_hat1 = P_pv.sell(:, 1);
elseif nargin >= 4 && ~isempty(P_pv)
    % older form: matrices of elm_forecast (origin o, target o + h)
    D.pv_hat1(2:N)   = P_pv(1:N-1, 1);
    D.load_hat1(2:N) = P_load(1:N-1, 1);
end
end


function q = terciles(x)
% Empirical terciles without toolbox: values at ranks n/3 and 2n/3.
x = sort(x(isfinite(x)));
n = numel(x);
q = x(max(1, round([n/3, 2*n/3])))';
end
