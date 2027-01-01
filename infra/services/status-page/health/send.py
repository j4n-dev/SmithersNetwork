#!/usr/bin/env python3
"""Report container and loopback health to the status page as plain booleans.

Runs on the host, because the status page has no Docker socket and cannot reach loopback-only services.
Only true or false leaves the host; responses, tokens and error details are never printed.
Without a report, the heartbeat in the status page configuration marks the entry as unhealthy.
"""
import ipaddress
import json
import pathlib
import re
import subprocess
import sys
import urllib.parse
import urllib.request

SETTINGS = pathlib.Path('/etc/smithers-status-health/settings.json')
NAME = re.compile(r'[a-z0-9][a-z0-9_-]*')
TOKEN = re.compile(r'[0-9a-f]{64}')


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


OPENER = urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect())


def load(path):
    settings = json.loads(path.read_text(encoding='utf-8'))
    checks = settings['checks']
    if not NAME.fullmatch(settings['project']) or not checks:
        raise ValueError('settings')
    for check in checks:
        if not NAME.fullmatch(check['key']) or not TOKEN.fullmatch(check['token']):
            raise ValueError('check')
        if ('service' in check) == ('url' in check):
            raise ValueError('check needs either service or url')
        if 'service' in check and not NAME.fullmatch(check['service']):
            raise ValueError('service')
        if 'url' in check:
            url = urllib.parse.urlsplit(check['url'])
            if url.scheme != 'http' or url.hostname != '127.0.0.1' or url.username is not None:
                raise ValueError('only loopback URLs are checked')
    for field in ('key', 'token'):
        if len({check[field] for check in checks}) != len(checks):
            raise ValueError('duplicate ' + field)
    return settings


def inspect(project, service):
    """The container of exactly this Compose project and service."""
    name = f'{project}-{service}-1'
    result = subprocess.run(['docker', 'inspect', '--type', 'container', name],
                            capture_output=True, text=True, timeout=10, check=True)
    container = json.loads(result.stdout)[0]
    labels = container['Config']['Labels']
    if (container['Name'] != '/' + name or labels.get('com.docker.compose.project') != project
            or labels.get('com.docker.compose.service') != service):
        raise RuntimeError('unexpected container')
    return container


def healthy(project, check):
    """Anything that cannot be confirmed counts as unhealthy, also a container without a health check."""
    try:
        if 'service' in check:
            state = inspect(project, check['service'])['State']
            return state['Running'] is True and state.get('Health', {}).get('Status') == 'healthy'
        with OPENER.open(check['url'], timeout=5) as response:
            return response.status == 200
    except Exception:
        return False


def status_page_address(project):
    container = inspect(project, 'status-page')
    if not container['State']['Running'] or container['HostConfig'].get('PortBindings'):
        raise RuntimeError('unexpected status page')
    address = ipaddress.IPv4Address(container['NetworkSettings']['Networks'][project + '-web']['IPAddress'])
    if not address.is_private or address.is_loopback or address.is_link_local:
        raise RuntimeError('unexpected address')
    return address


def main(path=SETTINGS):
    settings = load(path)
    project = settings['project']
    address = status_page_address(project)
    refused = 0
    for check in settings['checks']:
        success = str(healthy(project, check)).lower()
        request = urllib.request.Request(
            f'http://{address}:8080/api/v1/endpoints/{check["key"]}/external?success={success}',
            method='POST', headers={'Authorization': 'Bearer ' + check['token']})
        try:
            with OPENER.open(request, timeout=5) as response:
                refused += response.status != 200
        except Exception:
            refused += 1
    if refused:
        raise RuntimeError('reports refused')


if __name__ == '__main__':
    try:
        main()
    except Exception:
        sys.exit('The health report failed. Details are withheld; check settings.json and the status page.')
