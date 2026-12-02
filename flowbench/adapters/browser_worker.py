"""JSON-line browser worker in a dedicated, internal-network-only container.

No evaluate, request, filesystem, shell, upload or arbitrary URL tools. Only
ordinary page interaction is exposed. The trusted controller owns the process.
"""
import argparse
import base64
import json
import sys
from urllib.parse import urlsplit


def origin(url):
    parsed = urlsplit(url)
    return parsed.scheme, parsed.hostname, parsed.port or {'http': 80, 'https': 443}.get(parsed.scheme)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--apps', required=True)
    args = parser.parse_args()
    apps = json.loads(args.apps)
    allowed = {origin(url) for url in apps.values()}
    from playwright.sync_api import sync_playwright
    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(executable_path='/usr/bin/chromium', args=['--no-sandbox', '--disable-dev-shm-usage'])
        context = browser.new_context(accept_downloads=False, viewport={'width': 1440, 'height': 1000})
        context.route('**/*', lambda route: route.continue_() if origin(route.request.url) in allowed else route.abort())
        page = context.new_page()
        page.set_default_timeout(15000)
        for line in sys.stdin:
            try:
                request = json.loads(line)
                name, args = request['name'], request['arguments']
                if name == 'browser_apps':
                    result = apps
                elif name == 'browser_open':
                    app = args['app']
                    path = args.get('path', '/')
                    url = apps[app].rstrip('/') + '/' + path.lstrip('/')
                    if origin(url) not in allowed:
                        raise ValueError('unapproved origin')
                    page.goto(url, wait_until='domcontentloaded')
                    result = {'url': page.url}
                elif name == 'browser_snapshot':
                    controls = page.locator('input:visible,button:visible,select:visible,textarea:visible')
                    fields = []
                    for index in range(min(controls.count(), 150)):
                        control = controls.nth(index)
                        if control.is_visible():
                            fields.append({key: control.get_attribute(key) for key in ['id', 'name', 'type', 'placeholder', 'aria-label']})
                    result = {'url': page.url, 'title': page.title(), 'tree': page.locator('body').aria_snapshot()[:100000], 'controls': fields}
                elif name == 'browser_screenshot':
                    result = {'mime': 'image/png', 'base64': base64.b64encode(page.screenshot()).decode()}
                elif name in {'browser_click', 'browser_fill', 'browser_press', 'browser_select'}:
                    selector = args['selector']
                    if len(selector) > 1000:
                        raise ValueError('selector too long')
                    target = page.locator(selector)
                    if name == 'browser_click': target.click()
                    elif name == 'browser_fill': target.fill(args['value'])
                    elif name == 'browser_press': target.press(args['key'])
                    else: target.select_option(args['value'])
                    result = {'url': page.url}
                else:
                    raise ValueError('browser operation unavailable')
                print(json.dumps({'result': result}), flush=True)
            except Exception as error:
                print(json.dumps({'error': type(error).__name__ + ': ' + str(error)}), flush=True)
        browser.close()


if __name__ == '__main__':
    main()
