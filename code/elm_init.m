function M = elm_init(X, Nh, seed)
% ELM_INIT  Random hidden layer and scaling of the inputs.
%
%   M = elm_init(X, Nh, seed)
%
%   Weights W ~ N(0, 1/d_in), biases b ~ N(0, 0.1^2).
%   mu and sd are computed on X (training data only).
%   Generator: Threefry, the one of the parallel workers, so that a PC and a compute node draw the same layer.

d_in = size(X, 2);
M.mu = mean(X, 1);
M.sd = std(X, 1, 1);
M.sd(M.sd < eps) = 1;

rng(seed, 'threefry');
M.W = randn(d_in, Nh) / sqrt(d_in);
M.b = randn(1, Nh) * 0.1;
M.Nh = Nh;
M.seed = seed;
M.d_in = d_in;
end
