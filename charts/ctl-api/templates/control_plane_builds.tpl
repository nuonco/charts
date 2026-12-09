{{- if .Values.controlPlaneBuilds.enabled }}
{{- $b := .Values.controlPlaneBuilds }}
{{- if $b.createNamespace }}
---
apiVersion: v1
kind: Namespace
metadata:
  name: {{ $b.namespace }}
  labels:
    {{- include "controlPlaneBuilds.labels" . | nindent 4 }}
    pod-security.kubernetes.io/enforce: restricted
    pod-security.kubernetes.io/enforce-version: latest
{{- end }}
---
apiVersion: v1
kind: ServiceAccount
metadata:
  name: {{ $b.serviceAccountName }}
  namespace: {{ $b.namespace }}
  labels:
    {{- include "controlPlaneBuilds.labels" . | nindent 4 }}
automountServiceAccountToken: false
---
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: {{ include "common.fullname" . }}-build-dispatcher
  namespace: {{ $b.namespace }}
  labels:
    {{- include "controlPlaneBuilds.labels" . | nindent 4 }}
rules:
  - apiGroups: ["batch"]
    resources: ["jobs"]
    verbs: ["create", "get", "delete"]
  - apiGroups: [""]
    resources: ["pods"]
    verbs: ["list"]
  - apiGroups: [""]
    resources: ["secrets"]
    verbs: ["create", "get", "update", "delete"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: {{ include "common.fullname" . }}-build-dispatcher
  namespace: {{ $b.namespace }}
  labels:
    {{- include "controlPlaneBuilds.labels" . | nindent 4 }}
roleRef:
  kind: Role
  name: {{ include "common.fullname" . }}-build-dispatcher
  apiGroup: rbac.authorization.k8s.io
subjects:
  - kind: ServiceAccount
    name: {{ .Values.serviceAccount.name }}
    namespace: {{ .Release.Namespace }}
{{- if $b.networkPolicy.enabled }}
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: {{ include "common.fullname" . }}-builds
  namespace: {{ $b.namespace }}
  labels:
    {{- include "controlPlaneBuilds.labels" . | nindent 4 }}
spec:
  podSelector: {}
  policyTypes: ["Ingress", "Egress"]
  egress:
    - to:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: kube-system
          podSelector:
            matchLabels:
              k8s-app: kube-dns
      ports:
        - protocol: UDP
          port: 53
        - protocol: TCP
          port: 53
    - to:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: {{ .Release.Namespace }}
          podSelector:
            matchLabels:
              {{- include "common.apiSelectorLabels" . | nindent 14 }}
              app.nuon.co/name: {{ include "common.fullname" . }}-runner
      ports:
        - protocol: TCP
          port: {{ .Values.api.runner.port }}
    - to:
        - ipBlock:
            cidr: 0.0.0.0/0
            except:
              {{- toYaml $b.networkPolicy.deniedCIDRs | nindent 14 }}
{{- end }}
{{- if $b.warm.enabled }}
---
apiVersion: scheduling.k8s.io/v1
kind: PriorityClass
metadata:
  name: {{ include "common.fullname" . }}-build-placeholder
  labels:
    {{- include "controlPlaneBuilds.labels" . | nindent 4 }}
value: -10
globalDefault: false
preemptionPolicy: Never
description: Holds room on build nodes; any build pod preempts it.
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: {{ include "common.fullname" . }}-build-placeholder
  namespace: {{ $b.namespace }}
  labels:
    {{- include "controlPlaneBuilds.labels" . | nindent 4 }}
spec:
  replicas: {{ $b.warm.placeholders }}
  selector:
    matchLabels:
      {{- include "controlPlaneBuilds.warmSelectorLabels" (merge (dict "component" "placeholder") .) | nindent 6 }}
  template:
    metadata:
      labels:
        {{- include "controlPlaneBuilds.warmSelectorLabels" (merge (dict "component" "placeholder") .) | nindent 8 }}
    spec:
      priorityClassName: {{ include "common.fullname" . }}-build-placeholder
      serviceAccountName: {{ $b.serviceAccountName }}
      automountServiceAccountToken: false
      enableServiceLinks: false
      terminationGracePeriodSeconds: 0
      {{- with $b.runtimeClassName }}
      runtimeClassName: {{ . }}
      {{- end }}
      {{- with $b.nodeSelector }}
      nodeSelector:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      {{- with $b.tolerations }}
      tolerations:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      containers:
        - name: placeholder
          image: {{ $b.warm.pauseImage | quote }}
          resources:
            requests:
              cpu: {{ $b.resources.cpu | quote }}
              memory: {{ $b.resources.memory | quote }}
            limits:
              cpu: {{ $b.resources.cpu | quote }}
              memory: {{ $b.resources.memory | quote }}
          securityContext:
            {{- include "controlPlaneBuilds.pauseSecurityContext" . | nindent 12 }}
---
apiVersion: apps/v1
kind: DaemonSet
metadata:
  name: {{ include "common.fullname" . }}-build-image-cache
  namespace: {{ $b.namespace }}
  labels:
    {{- include "controlPlaneBuilds.labels" . | nindent 4 }}
spec:
  selector:
    matchLabels:
      {{- include "controlPlaneBuilds.warmSelectorLabels" (merge (dict "component" "image-cache") .) | nindent 6 }}
  template:
    metadata:
      labels:
        {{- include "controlPlaneBuilds.warmSelectorLabels" (merge (dict "component" "image-cache") .) | nindent 8 }}
    spec:
      serviceAccountName: {{ $b.serviceAccountName }}
      automountServiceAccountToken: false
      enableServiceLinks: false
      terminationGracePeriodSeconds: 0
      {{- with $b.nodeSelector }}
      nodeSelector:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      {{- with $b.tolerations }}
      tolerations:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      initContainers:
        - name: pull-executor
          image: {{ include "controlPlaneBuilds.image" . | quote }}
          imagePullPolicy: IfNotPresent
          args: ["--help"]
          resources:
            requests:
              cpu: 10m
              memory: 64Mi
            limits:
              memory: 256Mi
          securityContext:
            {{- include "controlPlaneBuilds.pauseSecurityContext" . | nindent 12 }}
      containers:
        - name: hold
          image: {{ $b.warm.pauseImage | quote }}
          resources:
            requests:
              cpu: 1m
              memory: 8Mi
            limits:
              memory: 32Mi
          securityContext:
            {{- include "controlPlaneBuilds.pauseSecurityContext" . | nindent 12 }}
{{- end }}
{{- end }}
