"""TEST BRANCH ONLY (test/classroom-real-models): serves probe.html with
COOP/COEP, Google's browser retrieval runtime and a real EmbeddingGemma 2
model, opens it in each Playwright browser and delegate asked for, and writes
every PROBE line to <out>/<browser>-<delegate>-<model>.jsonl.

  python3 run_probe.py --runtime <dir with retrieval_bundle.mjs and wasm/> \
      --models <dir> --fixture <reference.json> --out <dir> \
      --browsers chromium,webkit --delegates GPU,CPU [--model <file>] [--timeout 900]
"""
import argparse
import http.server
import json
import pathlib
import sys
import threading
import time

from playwright.sync_api import sync_playwright

HERE = pathlib.Path(__file__).resolve().parent


def serve(routes, port):
    class Handler(http.server.SimpleHTTPRequestHandler):
        def translate_path(self, path):
            path = path.split('?', 1)[0]
            for prefix, target in routes.items():
                if path == prefix or path.startswith(prefix.rstrip('/') + '/'):
                    rest = path[len(prefix.rstrip('/')):].lstrip('/')
                    t = pathlib.Path(target)
                    return str(t / rest) if t.is_dir() else str(t)
            return str(HERE / path.lstrip('/'))

        def end_headers(self):
            self.send_header('Cross-Origin-Opener-Policy', 'same-origin')
            self.send_header('Cross-Origin-Embedder-Policy', 'require-corp')
            self.send_header('Cross-Origin-Resource-Policy', 'same-origin')
            self.send_header('Cache-Control', 'no-store')
            super().end_headers()

        def log_message(self, *args):
            pass

    Handler.extensions_map = {**Handler.extensions_map, '.mjs': 'text/javascript',
                              '.js': 'text/javascript', '.wasm': 'application/wasm'}
    server = http.server.ThreadingHTTPServer(('127.0.0.1', port), Handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server


def main():
    p = argparse.ArgumentParser()
    p.add_argument('--runtime', required=True)
    p.add_argument('--models', required=True)
    p.add_argument('--fixture', required=True)
    p.add_argument('--out', required=True)
    p.add_argument('--browsers', default='chromium,webkit')
    p.add_argument('--delegates', default='GPU,CPU')
    p.add_argument('--model', default='embeddinggemma-2-text-vision-440m.litertlm')
    p.add_argument('--timeout', type=int, default=900)
    p.add_argument('--port', type=int, default=8977)
    a = p.parse_args()
    serve({'/rt': a.runtime, '/models': a.models, '/fixture.json': a.fixture}, a.port)
    out = pathlib.Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    summary = []
    with sync_playwright() as pw:
        for name in a.browsers.split(','):
            for delegate in a.delegates.split(','):
                tag = f'{name}-{delegate}-{a.model.split(".")[0]}'
                lines = []
                kwargs = {}
                if name == 'chromium':
                    kwargs['args'] = ['--enable-unsafe-webgpu', '--ignore-gpu-blocklist',
                                      '--enable-features=Vulkan,WebGPU']
                started = time.time()
                try:
                    browser = getattr(pw, name).launch(**kwargs)
                    page = browser.new_page()

                    def on_console(msg, lines=lines):
                        text = msg.text
                        if text.startswith('PROBE '):
                            lines.append(json.loads(text[6:]))
                            print(f'[{tag}] {text[6:][:400]}', flush=True)
                        elif msg.type in ('error', 'warning'):
                            lines.append({'event': 'console', 'type': msg.type, 'text': text[:500]})

                    page.on('console', on_console)
                    page.on('crash', lambda *_: lines.append({'event': 'crash'}))
                    page.on('pageerror', lambda e: lines.append({'event': 'pageerror', 'error': str(e)[:500]}))
                    page.goto(f'http://127.0.0.1:{a.port}/probe.html?delegate={delegate}&model={a.model}')
                    page.wait_for_function('window.__done === true', timeout=a.timeout * 1000)
                    browser.close()
                except Exception as e:  # noqa: BLE001 - recorded for the report
                    lines.append({'event': 'runner-error', 'error': str(e)[:800]})
                    try:
                        browser.close()
                    except Exception:  # noqa: BLE001
                        pass
                lines.append({'event': 'wall', 's': time.time() - started})
                (out / f'{tag}.jsonl').write_text(''.join(json.dumps(l) + '\n' for l in lines))
                events = {l.get('event'): l for l in lines}
                emb = events.get('embedded', {}).get('stats', {})
                summary.append({
                    'run': tag,
                    'adapter': {k: events.get('adapter', {}).get(k) for k in
                                ('present', 'isFallbackAdapter', 'vendor', 'architecture', 'description', 'error')},
                    'created': 'created' in events,
                    'createMs': events.get('created', {}).get('ms'),
                    'norms': sorted({round(s['norm'], 4) for s in emb.values()}) if emb else None,
                    'allZeroVectors': sum(1 for s in emb.values() if s['zeros'] == s['dims']) if emb else None,
                    'minCosToGoogleRef': min((s['cosToGoogleRef'] for s in emb.values()
                                              if s.get('cosToGoogleRef') is not None), default=None),
                    'closest': events.get('similarity', {}).get('closest'),
                    'retrieverCorrect': events.get('retrieval', {}).get('correct'),
                    'firstEmbedMs': events.get('embedded', {}).get('firstMs'),
                    'steadyMs': events.get('steady', {}).get('ms'),
                    'error': (events.get('error') or events.get('runner-error') or events.get('pageerror')
                              or ({'crash': True} if 'crash' in events else None)),
                })
    (out / 'summary.json').write_text(json.dumps(summary, indent=1))
    print(json.dumps(summary, indent=1))


if __name__ == '__main__':
    sys.exit(main())
