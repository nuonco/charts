{{- define "controlPlaneBuilds.image" -}}
{{- $b := .Values.controlPlaneBuilds -}}
{{- $repository := required "controlPlaneBuilds needs controlPlaneBuilds.image.repository or image.repository" (default .Values.image.repository $b.image.repository) -}}
{{- $tag := required "controlPlaneBuilds needs controlPlaneBuilds.image.tag or image.tag" (default .Values.image.tag $b.image.tag) -}}
{{- printf "%s:%s" $repository $tag -}}
{{- end -}}

{{- define "controlPlaneBuilds.runnerAPIURL" -}}
{{- default (printf "http://%s-runner.%s.svc.cluster.local:%v" (include "common.fullname" .) .Release.Namespace .Values.api.runner.port) .Values.controlPlaneBuilds.runnerAPIURL -}}
{{- end -}}

{{- define "controlPlaneBuilds.nodeSelector" -}}
{{- $pairs := list -}}
{{- range $k, $v := .Values.controlPlaneBuilds.nodeSelector -}}
{{- $pairs = append $pairs (printf "%s=%s" $k $v) -}}
{{- end -}}
{{- join "," $pairs -}}
{{- end -}}

{{- define "controlPlaneBuilds.tolerations" -}}
{{- $entries := list -}}
{{- range .Values.controlPlaneBuilds.tolerations -}}
{{- $selector := .key -}}
{{- if .value }}{{ $selector = printf "%s=%s" .key .value }}{{ end -}}
{{- $entries = append $entries (printf "%s:%s" $selector .effect) -}}
{{- end -}}
{{- join "," $entries -}}
{{- end -}}

{{- define "controlPlaneBuilds.config-map" -}}
{{- $b := .Values.controlPlaneBuilds -}}
CONTROL_PLANE_BUILD_ISOLATION: pod
CONTROL_PLANE_BUILD_IMAGE: {{ include "controlPlaneBuilds.image" . | quote }}
CONTROL_PLANE_BUILD_NAMESPACE: {{ $b.namespace | quote }}
CONTROL_PLANE_BUILD_SERVICE_ACCOUNT: {{ $b.serviceAccountName | quote }}
CONTROL_PLANE_BUILD_RUNTIME_CLASS: {{ $b.runtimeClassName | quote }}
CONTROL_PLANE_BUILD_NODE_SELECTOR: {{ include "controlPlaneBuilds.nodeSelector" . | quote }}
CONTROL_PLANE_BUILD_TOLERATIONS: {{ include "controlPlaneBuilds.tolerations" . | quote }}
CONTROL_PLANE_BUILD_CPU: {{ $b.resources.cpu | quote }}
CONTROL_PLANE_BUILD_MEMORY: {{ $b.resources.memory | quote }}
CONTROL_PLANE_BUILD_EPHEMERAL_STORAGE: {{ $b.resources.ephemeralStorage | quote }}
CONTROL_PLANE_BUILD_RUNNER_API_URL: {{ include "controlPlaneBuilds.runnerAPIURL" . | quote }}
{{- end -}}

{{- define "controlPlaneBuilds.labels" -}}
app: {{ .Release.Name | quote }}
helm.sh/chart: {{ include "common.chart" . }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: {{ include "common.name" . }}
{{- end -}}

{{- define "controlPlaneBuilds.warmSelectorLabels" -}}
app.kubernetes.io/name: {{ include "common.name" . }}-build-{{ .component }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{- define "controlPlaneBuilds.pauseSecurityContext" -}}
allowPrivilegeEscalation: false
readOnlyRootFilesystem: true
runAsNonRoot: true
runAsUser: 65532
runAsGroup: 65532
capabilities:
  drop: ["ALL"]
seccompProfile:
  type: RuntimeDefault
{{- end -}}
