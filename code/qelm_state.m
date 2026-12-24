function X = qelm_state(D, I, soc, info)
% QELM_STATE  State vector of ELM^Q for the decision steps I.
%
%   X = qelm_state(D, I, soc, info)
%
%   D    : data of the home and of the tariff (see qelm_data)
%   I    : indices of the decision steps (column), I >= 49
%   soc  : state of charge (fraction), same size as I or scalar
%   info : 'embedded' | 'forecast' | 'perfect' | 'futur'
%
%   The decision at step i applies to the interval [i, i+30 min).
%   When deciding, the controller knows:
%     - the prices up to i included (fixed or day-ahead, published in advance),
%     - PV and demand measured up to i-1 (interval i has not happened yet).
%   'embedded' state (ELM^Q):
%     48 purchase prices, 48 export prices, 48 demands, 48 PV values, state of
%     charge, sin/cos of the hour, weekday and day of year
%     (+ 3 ordinal variables if they are enabled, see qelm_data).
%   Option D.soc_rep (qelm_data): the current state of charge is repeated
%   soc_rep times to give it more weight in the random layer (48 = same weight
%   as a block of 24 h, hence 246 inputs in the paper). The current value is
%   repeated, not its history: the training examples start from states of
%   charge drawn at random, without a real history.
%   'forecast' (ELM-pred) adds the forecast of PV and demand for interval i
%   (issued at i-1, 30-min horizon), and of the prices not published in advance;
%   'perfect' (ELM-perfect) adds their true values; 'futur' (ELM^Q-ahead)
%   replaces the past 48 prices by the next 48.

I = I(:);
lag1 = 1:48;   % measurements: i-1, ..., i-48
% prices: i, i-1, ..., i-47 if they are published in advance; otherwise
% (Australian spot price, known after the step) only up to i-1
lag_b = 0:47;  lag_s = 0:47;
if isfield(D, 'buy_i_connu')  && ~D.buy_i_connu,  lag_b = lag1; end
if isfield(D, 'sell_i_connu') && ~D.sell_i_connu, lag_s = lag1; end

n = numel(I);
retards = @(v, lags) reshape(v(I - lags), n, []);   % n x 48, even if n = 1

X = [retards(D.buy, lag_b), retards(D.sell, lag_s), ...
     retards(D.load, lag1), retards(D.pv, lag1), ...
     soc(:) .* ones(n, D.soc_rep), D.cal(I, :), D.ord(I, :)];

switch info
    case 'compact'
        % DIAGNOSTIC only: reduced state (state of charge, current prices, last
        % measurements, calendar), to test the role of the size of the state.
        X = [soc(:) .* ones(n, 1), D.buy(I), D.sell(I), D.load(I - 1), D.pv(I - 1), D.cal(I, :)];
    case 'embedded'
        % nothing more
    case 'futur'
        % the 48 purchase and export prices TO COME (column 1 = step i), as LP-pred sees them (published: true
        % value; otherwise forecast spot price; prix_futurs.m), IN PLACE OF the past 48 prices
        X(:, 1:96) = [D.buy_fut(I, :), D.sell_fut(I, :)];
    case 'forecast'
        % forecast of interval i (issued before i); prices only if they are not
        % published (otherwise the true price of i is already in the state)
        X = [X, D.pv_hat1(I), D.load_hat1(I)];
        if isfield(D, 'buy_i_connu')  && ~D.buy_i_connu,  X = [X, D.buy_hat1(I)];  end
        if isfield(D, 'sell_i_connu') && ~D.sell_i_connu, X = [X, D.sell_hat1(I)]; end
    case 'perfect'
        X = [X, D.pv(I), D.load(I)];
        if isfield(D, 'buy_i_connu')  && ~D.buy_i_connu,  X = [X, D.buy(I)];  end
        if isfield(D, 'sell_i_connu') && ~D.sell_i_connu, X = [X, D.sell(I)]; end
    otherwise
        error('qelm_state: unknown info (%s)', info);
end
end
