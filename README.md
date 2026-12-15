# QR Code Generation Service

A stateless Phoenix JSON API that turns data into QR codes, as SVG or PNG,
with a web form for using it from a browser. Deployed at
`https://qrcgs.stochastica.xyz` with the Helm chart in
[`charts/qr-code-gen-svc`](charts/qr-code-gen-svc/README.md).

## Web form

`https://qrcgs.stochastica.xyz/` is a form for the API: enter text or a
link, an optional caption and SVG or PNG, and it shows the QR code with a
Download button. It's a static page (`priv/static/index.html` and
`priv/static/assets/`) whose script calls `POST /api/qr-code` on the same
origin, so it needs no CORS. It's served with a strict
Content-Security-Policy: no inline script or style, and the image is shown
from a `blob:` URL in an `<img>`, where an SVG can't run scripts. The rate
limit applies to it like any other client.

## API

### `POST /api/qr-code`

Request body (JSON):

| Field | | |
|---|---|---|
| `data` | required | What to encode: a string, number, or any JSON value (objects and arrays are encoded as JSON text). At most 1,663 bytes. |
| `format` | optional | `"svg"` (default) or `"png"` |
| `caption` | optional | A line of text printed under the code, SVG only. Up to 100 characters, no line breaks; long captions wrap onto up to three lines. |

The `Accept` header decides the shape of the response:

| `Accept` | Response body |
|---|---|
| `application/json`, `*/*` or none | `{"format": "svg", "qr_code": "<svg …>", "version": "0.1.0"}`, or for PNG `{"format": "png", "qr_code": "<base64>", "version": …}` |
| `image/png` | the PNG itself |
| `image/svg+xml` | the SVG itself |

`format` and an image `Accept` header may both be given if they agree.
Responses carry `Vary: Accept`.

`version` is the service's version (from `mix.exs`). Every API response,
raw images and errors included, also carries it in an `x-app-version`
header. `GET /api/qr-code` returns `{"status": "ok", "version": …}`.

Errors are JSON, `{"error": "…"}`:

| Status | When |
|---|---|
| 400 | `data` missing or empty; unknown `format`; `format` conflicts with `Accept`; invalid `caption`, or `caption` with PNG |
| 406 | `Accept` names nothing the API can return (e.g. `text/html` alone) |
| 413 | `data` over 1,663 bytes, or a request body over 16 KB |
| 422 | `data` couldn't be encoded |
| 429 | Rate limit: creating QR codes is limited to 3 a minute per client (from Traefik, plain text, not JSON) |

### Examples

```bash
# PNG file
curl -s -X POST https://qrcgs.stochastica.xyz/api/qr-code \
  -H 'content-type: application/json' -H 'accept: image/png' \
  -d '{"data":"https://example.com"}' -o qr.png

# SVG file
curl -s -X POST https://qrcgs.stochastica.xyz/api/qr-code \
  -H 'content-type: application/json' -H 'accept: image/svg+xml' \
  -d '{"data":"https://example.com"}' -o qr.svg

# SVG with a caption under the code
curl -s -X POST https://qrcgs.stochastica.xyz/api/qr-code \
  -H 'content-type: application/json' -H 'accept: image/svg+xml' \
  -d '{"data":"https://example.com","caption":"Scan for the menu"}' -o qr.svg

# JSON with a base64 PNG
curl -s -X POST https://qrcgs.stochastica.xyz/api/qr-code \
  -H 'content-type: application/json' \
  -d '{"data":"https://example.com","format":"png"}' \
  | jq -r .qr_code | base64 -d > qr.png
```

### Probes

`GET /api/probez/startz`, `/api/probez/livez` and `/api/probez/readyz`
return `{"status": "OK"}`.

## Releasing

Versions live in `mix.exs` and the chart's `Chart.yaml` (`version` and
`appVersion`); `mix qrcgs.version` keeps the three in step:

```bash
mix qrcgs.version            # print the current version
mix qrcgs.version minor      # or patch, major, or e.g. 0.3.0-rc.1
```

Bump the version in a PR, merge it, then tag the merge commit on `main`:

```bash
git tag -a v0.3.0 -m "qr-code-gen-svc 0.3.0" && git push origin v0.3.0
```

The Release workflow checks the tag against the files, runs the tests,
Credo and Dialyzer, builds, signs and scans the image, and publishes a
GitHub Release whose `qr-code-gen-svc-X.Y.Z.tgz` is the Helm chart with
that image's digest built in. A tag like `v0.3.0-rc.1` makes a
prerelease. See the chart's README to deploy one.

## Development

```bash
mix setup          # fetch dependencies
mix phx.server     # http://localhost:4000 (the form is at /)
mix test
mix credo --all
mix dialyzer
```

In production the app reads `SECRET_KEY_BASE`, `QCGS_PHX_HOST` (default
`qcgs.ciroque.solutions`) and `QCGS_PORT` (default `7117`); see
`config/runtime.exs`.
