function m = metrics_forecast(y, yhat, yref)
% METRICS_FORECAST  Usual forecast scores, for a given horizon.
%
%   m = metrics_forecast(y, yhat, yref)
%
%   y    : measurements
%   yhat : forecasts of the model
%   yref : reference forecasts (simple persistence)
%
%   nRMSE, nMAE, nMBE: divided by the mean of the measurements
%   NICE_k = L_k(model) / L_k(reference), k = 1, 2, 3, and NICE_S their mean
%   (Voyant et al., 2025, doi:10.1016/j.seta.2025.104588). NICE < 1: better
%   than persistence.
%   A day/night filter, if any, is applied before the call.

ok = isfinite(y) & isfinite(yhat) & isfinite(yref);
y = y(ok);  yhat = yhat(ok);  yref = yref(ok);

e = yhat - y;
my = mean(y);
m.n     = numel(y);
m.nRMSE = sqrt(mean(e.^2)) / my;
m.nMAE  = mean(abs(e)) / my;
m.nMBE  = mean(e) / my;

Lk = @(a, b, k) mean(abs(a - b).^k)^(1/k);
m.NICE1 = Lk(y, yhat, 1) / Lk(y, yref, 1);
m.NICE2 = Lk(y, yhat, 2) / Lk(y, yref, 2);
m.NICE3 = Lk(y, yhat, 3) / Lk(y, yref, 3);
m.NICES = (m.NICE1 + m.NICE2 + m.NICE3) / 3;
end
