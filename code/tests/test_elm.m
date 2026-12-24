% TEST_ELM  Basic checks of the extreme learning machine (elm_fit / elm_predict).
%   1. the computation by blocks gives the same solution as the direct one
%   2. a smooth function is well learned
%   3. the number of parameters is right

clearvars;
addpath(fullfile(fileparts(mfilename('fullpath')), '..'));
rng(0);
N = 5000;  d = 6;  Nh = 80;  lambda = 1e-3;
X = randn(N, d);
Y = [sin(X(:,1)) + 0.3*X(:,2), tanh(X(:,3))];

M = elm_fit(X, Y, Nh, lambda, 7);

% 1. direct solution
H = elm_hidden(M, X);
beta_direct = (H'*H + lambda*eye(Nh)) \ (H'*Y);
ecart = max(abs(beta_direct(:) - M.beta(:)));
assert(ecart < 1e-8, 'blocks vs direct: difference %g', ecart);

% 2. quality of the fit (out of sample)
Xt = randn(2000, d);
Yt = [sin(Xt(:,1)) + 0.3*Xt(:,2), tanh(Xt(:,3))];
err = sqrt(mean((elm_predict(M, Xt) - Yt).^2)) ./ std(Yt);
assert(all(err < 0.2), 'relative error too large: %s', mat2str(err, 3));

% 3. number of parameters
assert(M.n_fitted == Nh*2);
assert(M.n_stored == d*Nh + Nh + Nh*2 + 2*d);

% same seed -> same model
M2 = elm_fit(X, Y, Nh, lambda, 7);
assert(isequal(M.W, M2.W) && isequal(M.beta, M2.beta));

fprintf('test_elm: OK (difference blocks/direct %.1e, errors %.3f %.3f)\n', ecart, err);
