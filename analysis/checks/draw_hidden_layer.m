function draw_hidden_layer(folder)
% DRAW_HIDDEN_LAYER  Exports the random hidden layers of the forecasts for rebuild_forecasts.py.
% 5k neurons, seed 1; 54 inputs (one series) or 150 inputs (PV, demand and Australian price). The parallel workers of the
% campaign use the Threefry generator with one thread.
maxNumCompThreads(1);
if ~isfolder(folder), mkdir(folder); end
for d = [54 150]
    rng(1, 'threefry');  W = randn(d, 5000) / sqrt(d);  b = randn(1, 5000) * 0.1;
    save(fullfile(folder, sprintf('hidden_layer_%d.mat', d)), 'W', 'b', '-v7');
end
end
