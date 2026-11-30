from gateway.app.storage import Template, User
from vault_core.scoring import enroll
from .test_gateway import env, user, insert_capture, enroll_face
from .samples import capture


def test_face_unlock_cannot_skip_liveness(env):
    client, app, _ = env
    account, headers = user(client)
    enroll_face(client, app, account, headers)
    session = client.post('/api/v1/auth/start', json={'user_id': account['id']}).json()
    sid, secret = session['session_id'], session['session_token']
    assert session['challenge']['workflow'] == 'face-person-expression-v2'
    assert session['challenge']['total'] == 1
    insert_capture(client, app, sid, 'face', 1)
    state = client.portal.call(app.state.sessions.get, sid)
    state['live_done'] = False
    client.portal.call(app.state.sessions.put, sid, state)
    assert client.post(f'/api/v1/auth/{sid}/next', headers={'X-Session-Token': secret}).status_code == 409
    state['live_done'] = True
    client.portal.call(app.state.sessions.put, sid, state)
    result = client.post(f'/api/v1/auth/{sid}/next', headers={'X-Session-Token': secret}).json()
    assert result['status'] == 'unlocked'
    assert result['result']['details']['identity_passed']
    assert result['result']['details']['expression_passed']


def test_old_templates_require_reenrollment_but_preserve_account(env):
    client, app, _ = env
    account, headers = user(client)
    with app.state.database.session.begin() as db:
        old = {'version': 1, 'layer': 'face', 'samples': []}
        db.add(Template(user_id=account['id'], layer='face', features=app.state.database.encrypt(account['id'], 'face', old)))
        db.get(User, account['id']).sequence = ['face', 'body', 'hand']
        db.get(User, account['id']).randomized = 1
    profile = client.get('/api/v1/users/me', headers=headers).json()
    assert profile['needs_reenrollment'] and profile['enrolled'] == []
    assert profile['sequence'] == ['face'] and not profile['randomized']
    assert client.post('/api/v1/auth/start', json={'user_id':account['id']}).status_code == 409
    enroll_face(client, app, account, headers)
    profile = client.get('/api/v1/users/me', headers=headers).json()
    assert profile['id'] == account['id'] and not profile['needs_reenrollment']


def test_removed_layers_rejected_at_api(env):
    client, app, _ = env
    account, headers = user(client)
    for layer in ['body', 'hand']:
        assert client.post(f'/api/v1/enroll/{layer}/start', headers=headers, json={'user_id':account['id']}).status_code == 422
        assert client.put(f"/api/v1/users/{account['id']}/sequence", headers=headers, json={'layers':[layer]}).status_code == 422
