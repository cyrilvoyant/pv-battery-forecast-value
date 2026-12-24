function [D, b] = ecreter_prix(D, I, p)
% ECRETER_PRIX  Purchase and export prices clipped to TRAIN ELM^Q.
% Price spikes (Australian spot price: kurtosis of about 670) dominated the ridge regression of the Q values.
% The prices are clipped at the 1st and 99th percentiles of the training year, in the state and in the reward
% only: the cost of every controller is always computed with the true prices.
%
%   [D, b] = ecreter_prix(D, I, [1 99])   bounds computed on the steps I (percentiles), D clipped
%   D = ecreter_prix(D, [], b)            bounds b already computed (use at the decision)
% Fields: buy, sell and, if present, buy_hat1, sell_hat1, buy_fut, sell_fut. The rule on negative prices
% (D.regle) still uses the true prices.
if isstruct(p)
    b = p;
else
    b = struct();
    for c = {'buy', 'sell'}
        v = sort(D.(c{1})(I));  n = numel(v);
        b.(c{1}) = [v(max(1, round(p(1) / 100 * n))), v(min(n, round(p(2) / 100 * n)))];
    end
end
for c = {'buy', 'sell'}
    lo = b.(c{1})(1);  hi = b.(c{1})(2);
    D.(c{1}) = min(max(D.(c{1}), lo), hi);
    h = [c{1} '_hat1'];
    if isfield(D, h), D.(h) = min(max(D.(h), lo), hi); end
    h = [c{1} '_fut'];   % next prices of the 'futur' state
    if isfield(D, h), D.(h) = min(max(D.(h), lo), hi); end
end
end
