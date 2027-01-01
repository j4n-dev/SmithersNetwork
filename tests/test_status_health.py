#!/usr/bin/env python3
"""Unit tests for the status page health report. Standard library only; no Docker and no network."""
import contextlib
import copy
import importlib.util
import io
import json
import pathlib
import tempfile
import unittest
from unittest import mock

ROOT = pathlib.Path(__file__).resolve().parent.parent
HEALTH = ROOT / 'infra/services/status-page/health'
spec = importlib.util.spec_from_file_location('send', HEALTH / 'send.py')
send = importlib.util.module_from_spec(spec)
spec.loader.exec_module(send)

EXAMPLE = json.loads((HEALTH / 'settings.example.json').read_text(encoding='utf-8'))
for number, example_check in enumerate(EXAMPLE['checks']):
    example_check['token'] = f'{number:064x}'


def container(service, running=True, health='healthy', project='smithers-prod', **changes):
    state = {'Running': running}
    if health:
        state['Health'] = {'Status': health}
    return {'Name': f'/{project}-{service}-1', 'State': state, 'HostConfig': {'PortBindings': {}},
            'Config': {'Labels': {'com.docker.compose.project': project, 'com.docker.compose.service': service}},
            'NetworkSettings': {'Networks': {project + '-web': {'IPAddress': '172.20.0.9'}}}} | changes


class Response:
    def __init__(self, status):
        self.status = status

    def __enter__(self):
        return self

    def __exit__(self, *args):
        return False


class SettingsTest(unittest.TestCase):
    def load(self, settings):
        with tempfile.TemporaryDirectory() as directory:
            path = pathlib.Path(directory, 'settings.json')
            path.write_text(json.dumps(settings), encoding='utf-8')
            return send.load(path)

    def test_example_with_real_tokens_is_valid(self):
        self.assertEqual(self.load(EXAMPLE), EXAMPLE)

    def test_unsafe_settings_are_refused(self):
        cases = {
            'placeholder token': {'token': 'REPLACE_WITH_TOKEN_1'},
            'shared token': {'token': EXAMPLE['checks'][1]['token']},
            'repeated key': {'key': EXAMPLE['checks'][1]['key']},
            'key with a path': {'key': '../x'},
            'service and url': {'url': 'http://127.0.0.1/'},
            'option as service': {'service': '--format'},
        }
        for name, change in cases.items():
            with self.subTest(name):
                settings = copy.deepcopy(EXAMPLE)
                settings['checks'][0].update(change)
                with self.assertRaises(ValueError):
                    self.load(settings)

    def test_only_loopback_urls(self):
        for url in ('http://192.0.2.1/', 'https://127.0.0.1/', 'http://127.0.0.1@example.com/', 'file:///etc/passwd'):
            with self.subTest(url):
                settings = copy.deepcopy(EXAMPLE)
                settings['checks'][1]['url'] = url
                with self.assertRaises(ValueError):
                    self.load(settings)


class HealthTest(unittest.TestCase):
    def check(self, value):
        output = mock.Mock(stdout=json.dumps([value]))
        with mock.patch.object(send.subprocess, 'run', return_value=output):
            return send.healthy('smithers-prod', {'service': 'gtnh'})

    def test_only_a_healthy_container_of_this_project_counts(self):
        self.assertTrue(self.check(container('gtnh')))
        for value in (container('gtnh', running=False), container('gtnh', health='starting'),
                      container('gtnh', health=None), container('atm10'), container('gtnh', project='other'),
                      container('gtnh', Name='/renamed')):
            self.assertFalse(self.check(value))

    def test_docker_failure_is_unhealthy(self):
        with mock.patch.object(send.subprocess, 'run', side_effect=OSError):
            self.assertFalse(send.healthy('smithers-prod', {'service': 'gtnh'}))

    def test_url(self):
        check = {'url': 'http://127.0.0.1:29898/'}
        for status, expected in ((200, True), (204, False)):
            with mock.patch.object(send.OPENER, 'open', return_value=Response(status)):
                self.assertEqual(send.healthy('smithers-prod', check), expected)
        with mock.patch.object(send.OPENER, 'open', side_effect=OSError):
            self.assertFalse(send.healthy('smithers-prod', check))

    def test_status_page_must_be_private(self):
        public = {'Networks': {'smithers-prod-web': {'IPAddress': '8.8.8.8'}}}
        for value in (container('status-page', HostConfig={'PortBindings': {'8080/tcp': [{}]}}),
                      container('status-page', running=False), container('status-page', NetworkSettings=public)):
            with mock.patch.object(send, 'inspect', return_value=value), self.assertRaises(RuntimeError):
                send.status_page_address('smithers-prod')


class ReportTest(unittest.TestCase):
    def report(self, answer):
        requests = []

        def inspect(project, service):
            return container(service, health='unhealthy' if service == 'gtnh' else 'healthy')

        def opened(request, timeout):
            if isinstance(request, str):
                return Response(200)
            requests.append(request)
            return answer(request)

        output = io.StringIO()
        with mock.patch.object(send, 'load', return_value=EXAMPLE), mock.patch.object(send, 'inspect', inspect), \
                mock.patch.object(send.OPENER, 'open', opened), \
                contextlib.redirect_stdout(output), contextlib.redirect_stderr(output):
            try:
                send.main()
                failed = False
            except RuntimeError:
                failed = True
        self.assertEqual(output.getvalue(), '')
        return requests, failed

    def test_sends_one_boolean_per_check(self):
        requests, failed = self.report(lambda request: Response(200))
        self.assertFalse(failed)
        self.assertEqual([request.full_url.rsplit('/endpoints/')[1] for request in requests], [
            'infrastructure_traefik/external?success=true',
            'infrastructure_backrest-interface/external?success=true',
            'reported-game-status_gt-new-horizons/external?success=false'])
        for request, check in zip(requests, EXAMPLE['checks']):
            self.assertEqual(request.get_method(), 'POST')
            self.assertIsNone(request.data)
            self.assertEqual(request.get_header('Authorization'), 'Bearer ' + check['token'])

    def test_one_refused_report_does_not_stop_the_others(self):
        requests, failed = self.report(lambda request: Response(401 if 'traefik' in request.full_url else 200))
        self.assertTrue(failed)
        self.assertEqual(len(requests), 3)


if __name__ == '__main__':
    unittest.main()
