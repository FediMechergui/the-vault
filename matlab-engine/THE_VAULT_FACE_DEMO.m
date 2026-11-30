% THE VAULT: the same person AND expression models used by the phone app.
% Run scripts/setup.ps1 (or the README setup) once before running this script.
% Then paste this ENTIRE script into MATLAB's Command Window, or open and Run.
% Requires desktop MATLAB R2023b or newer, the project Python 3.11 .venv, downloaded
% models, and a PC webcam. No MATLAB add-on toolbox or server is required.
% AI inference uses the project's shared Python/OpenCV/MediaPipe implementation;
% preparation, identity gates and expression DTW run natively in MATLAB.
% This is a local demonstration, not certified anti-spoof authentication.

vaultRoot = uigetdir(pwd,'Select THE VAULT folder containing vault_core and .venv');
assert(~isequal(vaultRoot,0),'vault:Cancelled','Folder selection cancelled');
assert(isfolder(fullfile(vaultRoot,'vault_core')) && isfolder(fullfile(vaultRoot,'matlab-engine','src')), ...
    'vault:Setup','Choose the project root, not the matlab-engine subfolder');
if ispc
    vaultPythonPath = fullfile(vaultRoot,'.venv','Scripts','python.exe');
else
    vaultPythonPath = fullfile(vaultRoot,'.venv','bin','python');
end
assert(isfile(vaultPythonPath),'vault:Setup', ...
    'Project Python is missing. Complete README installation and model download first');
vaultPython = pyenv;
if string(vaultPython.Status)=="Loaded"
    assert(strcmpi(string(vaultPython.Executable),string(vaultPythonPath)), ...
        'vault:Python','MATLAB already loaded another Python. Restart MATLAB and run this script first');
    assert(string(vaultPython.ExecutionMode)=="OutOfProcess",'vault:Python', ...
        'Python is loaded inside MATLAB. Restart MATLAB and run this script first for isolated camera inference');
else
    pyenv('Version',vaultPythonPath,'ExecutionMode','OutOfProcess');
end
vaultVersion = py.sys.version_info;
assert(double(vaultVersion.major)==3 && double(vaultVersion.minor)==11, ...
    'vault:Python','Use the project Python 3.11 environment');
if int64(py.sys.path.count(vaultRoot))==0
    insert(py.sys.path,int32(0),vaultRoot);
end
vaultModule = py.importlib.import_module('vault_core.face_runtime');
vaultModuleFile = string(py.os.path.realpath(py.getattr(vaultModule,'__file__')));
vaultExpectedFile = string(py.os.path.realpath(fullfile(vaultRoot,'vault_core','face_runtime.py')));
assert(strcmpi(vaultModuleFile,vaultExpectedFile),'vault:Python', ...
    'Another checkout is already imported. Restart MATLAB and select this project again');
addpath(fullfile(vaultRoot,'matlab-engine','src'));
disp(jsondecode(vault_engine_check()));
vaultCameraIndex = int32(0); % Change to 1 if your external webcam is camera 1.
try
    fprintf('\nENROLL: follow the webcam prompts once.\n');
    fprintf('Relax -> smile -> relax -> open mouth -> relax. Press Q to cancel.\n');
    vaultEnrollment = jsondecode(char(vaultModule.capture_webcam_json(pyargs( ...
        'camera_index',vaultCameraIndex,'duration_ms',int32(6500),'liveness',false))));
    vaultRequest = struct('operation','enroll','layer','face','captures',{{vaultEnrollment}});
    vaultEnrollmentResponse = jsondecode(vaulte_engine(jsonencode(vaultRequest)));
    vaultTemplate = vaultEnrollmentResponse.template;
    clear vaultEnrollment vaultEnrollmentResponse vaultRequest
    input('Face and expressions recorded in memory. Press Enter to try unlocking: ','s');
    fprintf('\nCHECK: complete the random liveness prompt, then repeat the sequence.\n');
    vaultCandidate = jsondecode(char(vaultModule.capture_webcam_json(pyargs( ...
        'camera_index',vaultCameraIndex,'duration_ms',int32(6500),'liveness',true))));
    vaultRequest = struct('operation','score','layer','face','capture',vaultCandidate, ...
        'template',vaultTemplate,'minimum_score',0.8);
    vaultResult = jsondecode(vaulte_engine(jsonencode(vaultRequest)));
    clear vaultCandidate vaultRequest vaultTemplate
    if vaultResult.passed
        fprintf('\nVAULT UNLOCKED: person AND recorded expressions matched.\n');
    else
        fprintf('\nVAULT REMAINS LOCKED: both checks must pass.\n');
    end
    fprintf('Person match: %d | Expression match: %d | Combined score: %.3f\n', ...
        vaultResult.details.identity_passed,vaultResult.details.expression_passed,vaultResult.score);
    disp(vaultResult.details);
catch vaultError
    % The Python capture function releases the camera even on failure/cancel.
    clear vaultEnrollment vaultCandidate vaultTemplate vaultEnrollmentResponse vaultRequest
    rethrow(vaultError)
end
% Frames and biometric templates are not saved to disk. vaultResult contains
% scalar diagnostics only. Rerun this script for another enrollment/check.
