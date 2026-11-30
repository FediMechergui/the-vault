function result = smooth_face_signal(values)
% Quadratic least squares over seven samples, including endpoint fits.
% Same operation as scipy.signal.savgol_filter(values,7,2,mode='interp').
% Base MATLAB only: no Signal Processing Toolbox dependency.
n = size(values,1);
assert(n>=7 && all(isfinite(values(:))),'vault:Quality','Insufficient finite samples');
result = zeros(size(values));
for i=1:n
    first = min(max(i-3,1),n-6);
    positions = (first:first+6)'-i;
    design = [ones(7,1),positions,positions.^2];
    coefficients = design\values(first:first+6,:);
    result(i,:) = coefficients(1,:);
end
end
