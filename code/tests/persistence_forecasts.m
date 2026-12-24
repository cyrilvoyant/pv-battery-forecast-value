function F = persistence_forecasts(D, H)
% PERSISTENCE_FORECASTS  Repeats the last completed observation, without leakage.
% At decision i, the history stops at i-1, prices included. Row 1 is not available.
if nargin<2, H=48; end
for champ={'pv','load','buy','sell'}
    v=D.(champ{1})(:);
    F.(champ{1})=repmat([NaN;v(1:end-1)],1,H);
end
end
