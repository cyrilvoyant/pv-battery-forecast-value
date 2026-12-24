function M = elm_fit(X, Y, Nh, lambda, seed, opts)
% ELM_FIT  Trains an extreme learning machine with several outputs, by ridge regression.
%
%   M = elm_fit(X, Y, Nh, lambda, seed)
%   M = elm_fit(X, Y, Nh, lambda, seed, opts)
%
%   X      : N x d_in, one row per example
%   Y      : N x d_out, all outputs at once (e.g. the 48 horizons)
%   Nh     : number of hidden neurons
%   lambda : ridge parameter (scalar); with opts, also a 1 x d_out vector (one lambda per output,
%            SISO mode) or, with opts.multi = true, a grid: M.betas{l}, M.cs{l} for each lambda
%   seed   : seed of the random draw of the hidden layer
%   opts   : (optional)
%            .sans_norm : inputs already scaled (per type of series, in [-1, 1]): no
%                         column-wise standardization
%            .centrer   : H and Y centered, constant term M.c not penalized (Yh = H beta + c)
%            .multi     : lambda is a grid; one fit per value, H'H computed once
%
%   Derived from hms_elm.m (C. Voyant, github.com/cyrilvoyant/cell-vs-field-irradiance):
%   tanh hidden layer drawn once, output weights by ridge regression. H'H and H'Y
%   are accumulated over blocks of examples: the result is exactly that of a
%   single computation, only the memory is bounded.
if nargin < 6, opts = struct(); end
sans_norm = isfield(opts, 'sans_norm') && opts.sans_norm;
centrer = isfield(opts, 'centrer') && opts.centrer;
multi = isfield(opts, 'multi') && opts.multi;
N = size(X, 1);
d_out = size(Y, 2);
M = elm_init(X, Nh, seed);
if sans_norm, M.mu = zeros(1, M.d_in);  M.sd = ones(1, M.d_in); end
% accumulation of H'H and H'Y over blocks (about 160 MB of H per block)
blk = max(1, floor(2e7 / (M.d_in + d_out + Nh)));
HtH = zeros(Nh, Nh);
HtY = zeros(Nh, d_out);
hs = zeros(1, Nh);
for i0 = 1:blk:N
    i1 = min(N, i0 + blk - 1);
    H = elm_hidden(M, X(i0:i1, :));
    HtH = HtH + H' * H;
    HtY = HtY + H' * Y(i0:i1, :);
    hs = hs + sum(H, 1);
end
hbar = hs / N;  ybar = mean(Y, 1);
if centrer
    HtH = HtH - N * (hbar' * hbar);
    HtY = HtY - N * (hbar' * ybar);
end
if multi
    M.betas = cell(1, numel(lambda));  M.cs = cell(1, numel(lambda));
    for l = 1:numel(lambda)
        b = (HtH + lambda(l) * eye(Nh)) \ HtY;
        M.betas{l} = b;
        if centrer, M.cs{l} = ybar - hbar * b; else, M.cs{l} = zeros(1, d_out); end
    end
    M.beta = M.betas{1};  M.c = M.cs{1};
elseif isscalar(lambda)
    M.beta = (HtH + lambda * eye(Nh)) \ HtY;
else   % one lambda per output (SISO)
    M.beta = zeros(Nh, d_out);
    for l = unique(lambda(:))'
        j = lambda == l;
        M.beta(:, j) = (HtH + l * eye(Nh)) \ HtY(:, j);
    end
end
if centrer && ~multi, M.c = ybar - hbar * M.beta; end
M.lambda = lambda;
M.d_out = d_out;
% number of parameters
% stored: W, b, beta, mu, sd (all that a prediction needs)
% fitted: beta only (the rest is drawn at random or computed)
M = elm_count(M);
end
