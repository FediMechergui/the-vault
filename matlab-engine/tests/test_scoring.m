function tests = test_scoring
tests = functiontests(localfunctions);
end

function testIdenticalDTW(testCase)
a = sin(linspace(0,6,64)');
verifyEqual(testCase,dtw_distance(a,a),0,'AbsTol',1e-12);
end

function testQuadraticSmoothingIncludesEndpoints(testCase)
t = (1:96)';
x = [2+3*t+0.5*t.^2,-t.^2];
verifyEqual(testCase,smooth_face_signal(x),x,'AbsTol',1e-9);
end

function testOneRecordingEnrollsBothChecks(testCase)
c = sample_capture();
template = enroll_template('face',{c});
verifyEqual(testCase,template.version,2);
verifyEqual(testCase,numel(template.samples),1);
verifyFalse(testCase,isfield(template.samples{1},'identity_frames'));
result = score_face(c,template);
verifyTrue(testCase,result.passed);
verifyTrue(testCase,result.details.identity_passed);
verifyTrue(testCase,result.details.expression_passed);
verifyEqual(testCase,result.score,1,'AbsTol',1e-12);
end

function testDifferentPersonFailsEvenWithMatchingExpressions(testCase)
c = sample_capture();
template = enroll_template('face',{c});
c.identity(:,1) = 0;
c.identity(:,2) = 1;
result = score_face(c,template);
verifyFalse(testCase,result.passed);
verifyFalse(testCase,result.details.identity_passed);
verifyTrue(testCase,result.details.expression_passed);
end

function testDifferentExpressionsFailEvenWithMatchingPerson(testCase)
c = sample_capture();
template = enroll_template('face',{c});
c.values(:,2:6) = 0.95;
result = score_face(c,template);
verifyFalse(testCase,result.passed);
verifyTrue(testCase,result.details.identity_passed);
verifyFalse(testCase,result.details.expression_passed);
end

function testReversedExpressionsRejected(testCase)
c = sample_capture();
c.values = flipud(c.values);
verifyError(testCase,@()prepare_face_capture(c),'vault:Quality');
end

function testNeutralOnlyRejected(testCase)
c = sample_capture();
c.values(:) = 0;
verifyError(testCase,@()prepare_face_capture(c),'vault:Quality');
end

function testPhoneTimingLimits(testCase)
offsets = [0,100,900:100:6400]';
c = sample_capture();
c.times = 1796820000000 + offsets;
c.identity = repmat(c.identity(1,:),numel(offsets),1);
c.values = zeros(numel(offsets),52);
c.values(offsets>=1400 & offsets<=1600,45:46) = 0.75;
c.values(offsets>=4000 & offsets<=5500,26) = 0.75;
prepared = prepare_face_capture(c);
verifyEqual(testCase,prepared.duration,6.4);

shortHold = c;
shortHold.times(offsets==1600) = shortHold.times(offsets==1600)-1;
verifyError(testCase,@()prepare_face_capture(shortHold),'vault:Quality');
c.times(2) = c.times(2)-1;
verifyError(testCase,@()prepare_face_capture(c),'vault:Quality');
end

function testOldTemplateRequiresEnrollment(testCase)
c = sample_capture();
template = enroll_template('face',{c});
template.version = 1;
verifyError(testCase,@()score_face(c,template),'vault:Template');
end

function testMissingIdentityRejected(testCase)
c = sample_capture();
c.identity(:) = 0;
verifyError(testCase,@()prepare_face_capture(c),'vault:Quality');
end

function testMixedEnrollmentCannotEnrollTwoPeople(testCase)
c = sample_capture();
c.identity(41:end,1) = 0;
c.identity(41:end,2) = 1;
verifyError(testCase,@()enroll_template('face',{c}),'vault:Quality');
end

function testPublicEngineRejectsBodyAndHand(testCase)
for layer = ["body","hand"]
    request = jsonencode(struct('operation','enroll','layer',layer,'captures',{{sample_capture()}}));
    verifyError(testCase,@()vaulte_engine(request),'vault:Layer');
end
end

function testJsonRoundTripKeepsIndependentGates(testCase)
c = sample_capture();
request = struct('operation','enroll','layer','face','captures',{{c}});
response = jsondecode(vaulte_engine(jsonencode(request)));
request = struct('operation','score','layer','face','capture',c, ...
    'template',response.template,'minimum_score',0.8);
result = jsondecode(vaulte_engine(jsonencode(request)));
verifyTrue(testCase,result.passed);
verifyTrue(testCase,result.details.identity_passed);
verifyTrue(testCase,result.details.expression_passed);
end

function capture = sample_capture()
t = linspace(0,6.5,80)';
x = zeros(80,52)+0.02;
x(t>=1.5 & t<3,45:46) = 0.75;
x(t>=4 & t<5.5,26) = 0.75;
identity = zeros(80,128);
identity(:,1) = 1;
contract = face_contract();
capture = struct('times',t*1000,'values',x,'identity',identity,'model',contract.model);
end
