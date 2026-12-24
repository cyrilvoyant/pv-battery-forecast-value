function M = elm_count(M)
% ELM_COUNT  Number of parameters and cost of one prediction.
%
%   n_stored : W (d_in x Nh) + b (Nh) + beta (Nh x d_out) + mu, sd (2 d_in)
%   n_fitted : beta only, the only weights that are learned
%   mac      : multiply-accumulate operations per prediction (tanh excluded)

M.n_stored = M.d_in * M.Nh + M.Nh + M.Nh * M.d_out + 2 * M.d_in;
M.n_fitted = M.Nh * M.d_out;
M.mac = M.d_in * M.Nh + M.Nh * M.d_out;
end
