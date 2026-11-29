{{- define "paperless-ngx.fullname" -}}
{{- printf "%s-paperless-ngx" .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "paperless-ngx.labels" -}}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/name: paperless-ngx
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
helm.sh/chart: {{ .Chart.Name }}-{{ .Chart.Version }}
{{- end -}}
