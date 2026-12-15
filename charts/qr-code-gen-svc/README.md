# qr-code-gen-svc Helm chart

Deploys the QR Code Generation Service: a stateless Phoenix JSON API that
renders QR codes as SVG. It has no database, so the chart is a Deployment,
a Service, an optional Ingress with a cert-manager Certificate, an optional
HorizontalPodAutoscaler and a Secret for `SECRET_KEY_BASE`.

## Prerequisites

- An ingress controller (the defaults assume Traefik) and cert-manager with
  the `letsencrypt-dns` ClusterIssuer, unless you turn them off with
  `--set ingress.enabled=false` or `--set certificate.enabled=false`.
- DNS for `qrcgs.stochastica.xyz` pointing at the ingress.
- An image digest from the *Build and sign image* workflow. The ghcr package
  is public, so no pull secret is needed.

## Install or upgrade a release

Each GitHub Release has `qr-code-gen-svc-X.Y.Z.tgz`: this chart with that
release's image digest already set, so `image.digest` isn't needed.

```bash
source ~/.config/devenvs/secret-key-bases.env

gh release download v0.2.0 -R ciroque/qr-code-generator-service -p 'qr-code-gen-svc-*.tgz'

helm upgrade --install qr-code-gen-svc ./qr-code-gen-svc-0.2.0.tgz \
  --set app.secretKeyBase="$QRCGS_SECRET_KEY_BASE" \
  -n qrcgs \
  --create-namespace
```

Don't add `--reuse-values`: it would carry over an `image.digest` set by an
earlier `--set` and replace the release's own.

Generate a secret key base once with `mix phx.gen.secret` and keep it with
the others (`QRCGS_SECRET_KEY_BASE` above is a suggested name). The API keeps
no sessions, so changing it later does no harm.

To roll back, deploy an earlier release's package the same way, or
`helm rollback qr-code-gen-svc -n qrcgs`.

## Install or upgrade from a checkout

For an image that isn't in a release, such as one built from `main`, pass
its digest:

```bash
source ~/.config/devenvs/secret-key-bases.env

export DIGEST=<sha256:... from a Build and sign image run's summary>

helm upgrade --install qr-code-gen-svc ./charts/qr-code-gen-svc \
  --set image.digest="$DIGEST" \
  --set app.secretKeyBase="$QRCGS_SECRET_KEY_BASE" \
  -n qrcgs \
  --create-namespace
```

### Managing the Secret yourself

For Argo CD or another tool that renders the chart, create a Secret with the
key `secret-key-base` and pass its name instead of the value:

```bash
kubectl -n qrcgs create secret generic qrcgs-secret-key-base \
  --from-literal=secret-key-base="$QRCGS_SECRET_KEY_BASE"

helm upgrade --install qr-code-gen-svc ./charts/qr-code-gen-svc \
  --set image.digest="$DIGEST" \
  --set app.existingSecret=qrcgs-secret-key-base \
  -n qrcgs --create-namespace
```

## Values

| Value | Default | |
|---|---|---|
| `image.digest` | *(required; set in release packages)* | `sha256:...` |
| `app.secretKeyBase` | *(required unless `app.existingSecret`)* | |
| `app.existingSecret` | `""` | Secret with key `secret-key-base` |
| `host` | `qrcgs.stochastica.xyz` | Ingress rule, certificate and `QCGS_PHX_HOST` |
| `replicaCount` | `2` | Ignored when autoscaling is on |
| `autoscaling.enabled` | `false` | CPU-based, 2 to 5 pods |
| `ingress.enabled` | `true` | Traefik, entrypoints `web,websecure` |
| `ingress.redirectToHttps` | `true` | Traefik Middleware that redirects `http://` to `https://` |
| `certificate.enabled` | `true` | cert-manager, `letsencrypt-dns` ClusterIssuer |
| `service.targetPort` | `7117` | Passed to the app as `QCGS_PORT` |

## Probes

The app has a route for each kind of probe, under `/api/probez`:
`startz` (startup), `livez` (liveness) and `readyz` (readiness).

## Security

Pods run as the image's `app` user (UID/GID 1001) with a read-only root
filesystem, no privilege escalation, all capabilities dropped and the
RuntimeDefault seccomp profile. `/tmp` is an `emptyDir`, and
`RELEASE_TMP` points there. No service account token is mounted.

Erlang distribution is off (`RELEASE_DISTRIBUTION=none`): the release cookie
is baked into the public image, so a listening node would give a remote shell
to any pod that can reach it. The pods never cluster. As a result,
`bin/qr_code_gen_svc remote`, `rpc` and `pid` don't work in the pods; use
`kubectl logs` and the probe routes instead.

Plain-HTTP requests are redirected to HTTPS by a Traefik Middleware, since
the cluster's `web` entrypoint doesn't redirect on its own.

## Checking

```bash
kubectl -n qrcgs rollout status deployment/qr-code-gen-svc
kubectl -n qrcgs logs -l app.kubernetes.io/instance=qr-code-gen-svc
curl -s https://qrcgs.stochastica.xyz/api/probez/readyz
```
