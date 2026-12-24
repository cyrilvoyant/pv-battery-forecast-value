function Yh = elm_predict(M, X, l)
% ELM_PREDICT  Prediction of an extreme learning machine trained by elm_fit.
%
%   Yh = elm_predict(M, X)        X: N x d_in,  Yh: N x d_out
%   Yh = elm_predict(M, X, l)     model with a grid of lambda (elm_fit, opts.multi): l-th lambda
%   The constant term M.c (elm_fit, opts.centrer) is added if it exists.
if nargin == 3
    Yh = elm_hidden(M, X) * M.betas{l} + M.cs{l};
    return
end
Yh = elm_hidden(M, X) * M.beta;
if isfield(M, 'c'), Yh = Yh + M.c; end
end
