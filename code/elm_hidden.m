function H = elm_hidden(M, X)
% ELM_HIDDEN  Outputs of the hidden layer: H = tanh(((X - mu)./sd) W + b).
%
%   Used by elm_predict and by ELM^Q (which reuses H from one iteration
%   to the next).

Z = (X - M.mu) ./ M.sd;
if isfield(M, 'borne') && M.borne, Z = min(max(Z, -1), 1); end   % inputs bounded to [-1, 1] (option)
H = tanh(Z * M.W + M.b);
end
