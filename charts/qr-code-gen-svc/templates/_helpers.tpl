{{/*
Expand the name of the chart.
*/}}
{{- define "qrcgs.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
A default fully qualified app name, truncated at 63 characters for DNS.
If the release name contains the chart name, it is used as the full name.
*/}}
{{- define "qrcgs.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{- define "qrcgs.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "qrcgs.labels" -}}
helm.sh/chart: {{ include "qrcgs.chart" . }}
{{ include "qrcgs.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{- define "qrcgs.selectorLabels" -}}
app.kubernetes.io/name: {{ include "qrcgs.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{- define "qrcgs.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "qrcgs.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{/*
The image, pinned by digest.
*/}}
{{- define "qrcgs.image" -}}
{{- $digest := required "image.digest is required (sha256:...)" .Values.image.digest -}}
{{- if not (hasPrefix "sha256:" $digest) -}}
{{- fail "image.digest must start with sha256:" -}}
{{- end -}}
{{- printf "%s@%s" .Values.image.repository $digest -}}
{{- end }}

{{- define "qrcgs.host" -}}
{{- required "host is required, e.g. --set host=qrcgs.stochastica.xyz" .Values.host -}}
{{- end }}

{{/*
The Secret holding secret-key-base: the user's own, or the chart's.
*/}}
{{- define "qrcgs.secretName" -}}
{{- default (include "qrcgs.fullname" .) .Values.app.existingSecret -}}
{{- end }}

{{- define "qrcgs.secretData" -}}
secret-key-base: {{ required "app.secretKeyBase is required (mix phx.gen.secret), or set app.existingSecret" .Values.app.secretKeyBase | b64enc | quote }}
{{- end }}
