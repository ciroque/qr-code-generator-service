# QR Code Generation Service

A stateless Phoenix JSON API that turns data into QR codes, as SVG or PNG,
with a web form for using it from a browser. Deployed at
`https://qrcgs.stochastica.xyz` with the Helm chart in
[`charts/qr-code-gen-svc`](charts/qr-code-gen-svc/README.md).

## Web form

`https://qrcgs.stochastica.xyz/` is a form for the API: enter text or a
link, an optional caption, SVG or PNG, and a style (shape, corners,
colours and a logo), and it shows the QR code with a Download button. It's a static page (`priv/static/index.html` and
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
| `data` | required | What to encode: a string, number, or any JSON value (objects and arrays are encoded as JSON text). At most 1,663 bytes, or 1,273 with a logo. |
| `format` | optional | `"svg"` (default) or `"png"` |
| `caption` | optional | A line of text printed under the code. Up to 100 characters, no line breaks; long captions wrap onto up to three lines. |
| `font` | optional | The caption's font: `"sans"` (DejaVu Sans, default), `"serif"` (DejaVu Serif), `"mono"` (DejaVu Sans Mono), `"inter"` (Inter), `"oswald"` (Oswald, condensed) or `"pacifico"` (Pacifico, script). Has no effect without a caption. |
| `style` | optional | How the code looks: an object with the fields below, all optional. |

`style` fields:

| Field | Values | Default |
|---|---|---|
| `shape` | How data modules are drawn: `"square"`, `"dots"`, `"rounded"`, or `"connected"` (neighbouring modules join into smooth shapes) | `"square"` |
| `eyes` | How the three corner finder patterns are drawn: `"square"`, `"rounded"` or `"circle"` | `"square"` |
| `color` | The code's colour, `"#rrggbb"` | `"#000000"` |
| `gradient` | Instead of `color`, two colours, `["#rrggbb", "#rrggbb"]`, for a gradient from the top-left corner to the bottom-right | none |
| `background` | `"#rrggbb"` | `"#ffffff"` |
| `logo` | A PNG or JPEG, base64-encoded, at most 64 KiB, shown in the middle of the code | none |

So codes still scan, each code colour must be darker than the background
with a [WCAG contrast ratio](https://www.w3.org/TR/WCAG21/#dfn-contrast-ratio)
of at least 4.5:1. A logo covers about a fifth of the code's width. The
code then uses the highest error correction (about 30% can be lost and
still scan), so it holds less data. A caption takes the code's colour (a
gradient's first) and background.

A PNG caption is drawn in the chosen font exactly. An SVG caption only
names the font, followed by a generic family (`'Pacifico', cursive`), so a
viewer without that font installed shows a similar one of its own. Oswald
and Pacifico lack Greek and some accented Latin letters; a PNG caption
that needs them is drawn in DejaVu Sans. Wherever a caption may be drawn
in a wider font than the one chosen (in SVG, or with such letters), it is
sized to fit DejaVu Sans, so it is never cut off.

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
| 400 | `data` missing or empty; unknown `format`; `format` conflicts with `Accept`; invalid `caption`; invalid `style` (the message names the field) |
| 406 | `Accept` names nothing the API can return (e.g. `text/html` alone) |
| 413 | `data` over 1,663 bytes (1,273 with a logo), or a request body over 96 KiB |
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

# PNG with a caption in a script font
curl -s -X POST https://qrcgs.stochastica.xyz/api/qr-code \
  -H 'content-type: application/json' -H 'accept: image/png' \
  -d '{"data":"https://example.com","caption":"Scan for the menu","font":"pacifico"}' -o qr.png

# Styled SVG: connected modules, round corners, a gradient and a logo
curl -s -X POST https://qrcgs.stochastica.xyz/api/qr-code \
  -H 'content-type: application/json' -H 'accept: image/svg+xml' \
  -d "{\"data\":\"https://example.com\",\"style\":{\"shape\":\"connected\",\"eyes\":\"circle\",
       \"gradient\":[\"#1a237e\",\"#880e4f\"],\"logo\":\"$(base64 -w0 logo.png)\"}}" -o qr.svg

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

Building needs a Rust toolchain (1.87 or later, with `cargo`) as well as
Elixir: `mix compile` builds the PNG renderer's NIF from `native/qrcgs_png`.
The first build takes about a minute.

```bash
mix setup          # fetch dependencies
mix phx.server     # http://localhost:4000 (the form is at /)
mix test
mix credo --all
mix dialyzer
```

`mix test` includes scan tests, which render codes in every style, as SVG
and PNG, and decode them with real tools. They run only where
`rsvg-convert` (librsvg), `zbarimg` (zbar) and `magick` (ImageMagick) are
installed. Otherwise they are skipped, as in CI.

### How codes are drawn

- `QrCodeGenSvc.Encoder` is a behaviour. Its adapter,
  `QrCodeGenSvc.Encoder.Builtin`, is the service's own encoder (byte mode,
  versions 1–40). It produces our own `QrCodeGenSvc.Matrix`.
  - It replaced the [`qr_code`](https://hex.pm/packages/qr_code) library,
    which was 10–20× slower. It makes the same codes module for module, but
    draws two timing modules, (6, 8) and (8, 6), dark as the standard says.
  - The tests keep the library as a reference, so it is a test-only
    dependency.
- `QrCodeGenSvc.Render.Svg` draws that matrix. Each module shape is a
  `QrCodeGenSvc.Render.Shape` strategy.
  `Render.Eyes`, `Render.Fill` and `Render.Logo` add the corners, colours
  and logo on top of any shape.
- To add a shape, implement the behaviour and list it in
  `Render.Shape`. The API and the scan tests pick it up from there, and a
  page test fails until the web form offers it too.
- A PNG is the finished SVG, caption included, rasterised by
  [resvg](https://github.com/linebender/resvg) in `QrCodeGenSvc.Render.Png`.
  So both formats look the same.
  - resvg is called through our own small NIF in `native/qrcgs_png`
    (`Render.Png.Native`). It runs on dirty CPU schedulers: a large render
    takes hundreds of milliseconds, and on a normal scheduler it would hold
    up every other process queued there, health probes included.
  - Text uses only the fonts bundled in `priv/fonts`, because the runtime
    image has no fonts. `QrCodeGenSvc.Font` lists them, with the
    measurements the caption layout uses. To add a font, put its file and
    licence in `priv/fonts` and an entry in `Font`; a page test fails until
    the web form offers it too.
  - resvg will read any file an `href` names, so `Render.Png` refuses any
    SVG whose references aren't an inline PNG or JPEG.

In production the app reads `SECRET_KEY_BASE`, `QCGS_PHX_HOST` (default
`qcgs.ciroque.solutions`) and `QCGS_PORT` (default `7117`); see
`config/runtime.exs`.
