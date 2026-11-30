function output = vault_engine_check()
% Exercise the actual face-only primitives. Base MATLAB is sufficient.
x = (1:9)';
filtered = smooth_face_signal(x);
aligned = resample_signal([x,x.^2]);
d = dtw_distance(aligned,aligned);
assert(all(isfinite(filtered)) && max(abs(filtered-x))<1e-9 && d<1e-9, ...
    'vault:Setup','MATLAB face scoring preflight failed');
output = jsonencode(struct('release',version('-release'),'license_source','current-user', ...
    'workflow','face-person-expression-v2','required_toolboxes',{{}}));
end
