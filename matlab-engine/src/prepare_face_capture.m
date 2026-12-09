function result = prepare_face_capture(capture)
% Native MATLAB counterpart of vault_core.face.prepare_face.
contract = face_contract();
assert(isfield(capture,'model') && string(capture.model)==string(contract.model), ...
    'vault:Template','Face model changed; record your face again');
timesMs = capture.times(:);
x = capture.values;
assert(ismatrix(x) && size(x,1)>=20 && all(isfinite(x(:))), ...
    'vault:Quality','Expected at least 20 finite samples');
assert(length(timesMs)==size(x,1) && all(isfinite(timesMs)) && all(diff(timesMs)>0), ...
    'vault:Timing','Invalid capture timing');
% Compare phone timestamps in milliseconds to preserve exact hold and gap limits.
timesMs = timesMs - timesMs(1);
duration = timesMs(end)/1000;
assert(duration>=5 && duration<=8,'vault:Quality', ...
    'Keep your face visible for the whole 6.5-second recording');
assert(max(diff(timesMs))<=800,'vault:Quality','Tracking lost for too long; please retry');
assert(size(x,2)==52 && all(x(:)>=0 & x(:)<=1), ...
    'vault:Quality','Invalid facial expressions');
embeddings = capture.identity;
assert(isequal(size(embeddings),[length(timesMs),128]) && all(isfinite(embeddings(:))), ...
    'vault:Quality','Invalid face identity samples');
norms = vecnorm(embeddings,2,2);
assert(all(norms>=1e-8),'vault:Quality','Face identity is not clear; move closer');
embeddings = embeddings./norms;
center = mean(embeddings,1);
centerNorm = norm(center);
assert(centerNorm>=1e-8,'vault:Quality','Keep the same person in frame throughout the recording');
center = center/centerNorm;
assert(min(embeddings*center')>=contract.identity_threshold, ...
    'vault:Quality','Keep the same person in frame throughout the recording');

smile = (x(:,45)+x(:,46))/2;
mouth = x(:,26);
labels = -ones(length(timesMs),1);
labels(smile<0.25 & mouth<0.25) = 0;
labels(smile>=0.4 & mouth<0.35) = 1;
labels(mouth>=0.4) = 2;
stable = [];
first = 1;
for last=2:length(labels)+1
    if last>length(labels) || labels(last)~=labels(first)
        if labels(first)>=0 && timesMs(last-1)-timesMs(first)>=200
            if isempty(stable) || stable(end)~=labels(first)
                stable(end+1) = labels(first); %#ok<AGROW>
            end
        end
        first = last;
    end
end
assert(isequal(stable,[0,1,0,2,0]),'vault:Quality', ...
    'Follow the expressions: relax, smile, relax, open mouth, relax');
signal = resample_signal(smooth_face_signal(resample_signal(x(:,contract.columns),96,timesMs)));
result = struct('signal',signal,'identity',center,'identity_frames',embeddings,'duration',duration);
end
