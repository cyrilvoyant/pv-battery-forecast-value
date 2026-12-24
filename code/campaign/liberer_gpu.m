function liberer_gpu()
% LIBERER_GPU  Gives back to the driver the GPU memory held in reserve by this worker; otherwise the card fills
% up with the reserves of the workers that ran earlier tasks.
% Called at the end of each GPU task (onCleanup), even after an error.
try
    if gpuDeviceCount > 0, gpuDevice([]); end
catch
end
end
