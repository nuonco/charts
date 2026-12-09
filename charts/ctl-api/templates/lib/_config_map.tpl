{{- define "common.config-map" -}}
ENVIRONMENT: {{ .Values.environment | quote }}
ENV: {{ .Values.environment | quote }}
CONTAINER_PLATFORM: "EKS"
SERVICE_NAME: {{ .Chart.Name }}
SERVICE_VERSION: {{ .Chart.Version }}
DD_ENV: byoc
DD_SERVICE: ctl-api
{{- if .Values.controlPlaneBuilds.enabled }}
{{ include "controlPlaneBuilds.config-map" . }}
{{- end }}
{{- end -}}
