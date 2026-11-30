function output = vaulte_engine(requestJson)
% Stable JSON boundary for Python Engine and Compiler SDK / MATLAB Runtime.
r = jsondecode(requestJson);
if string(r.operation)=="enroll" || string(r.operation)=="score"
    assert(string(r.layer)=="face",'vault:Layer','Only face and expression recognition is supported');
end
switch string(r.operation)
    case "enroll"
        result = struct('template', enroll_template(r.layer, r.captures));
    case "score"
        result = score_face(r.capture, r.template, r.minimum_score);
    case "fuse"
        result = fuse_scores(r.results);
    otherwise
        error('vault:Operation', 'Unknown operation');
end
output = jsonencode(result);
end
