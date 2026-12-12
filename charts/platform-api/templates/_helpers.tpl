{{- define "platform-api.labels" -}}
app.kubernetes.io/part-of: tenant-platform
app.kubernetes.io/instance: {{ .Release.Name }}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version }}
{{- end -}}

{{/* One API deployment; called for the stable and the canary version. */}}
{{- define "platform-api.deployment" -}}
{{- $v := .version -}}
{{- with .root -}}
apiVersion: apps/v1
kind: Deployment
metadata:
  name: platform-api{{ if eq $v "canary" }}-canary{{ end }}
  namespace: {{ .Release.Namespace }}
  labels: {{- include "platform-api.labels" . | nindent 4 }}
spec:
  replicas: 1
  selector:
    matchLabels: {app: platform-api, version: {{ $v }}}
  template:
    metadata:
      labels:
        app: platform-api
        version: {{ $v }}
      annotations:
        {{- toYaml .Values.sidecar | nindent 8 }}
    spec:
      serviceAccountName: platform-api
      securityContext: {runAsNonRoot: true}
      containers:
        - name: api
          image: "{{ .Values.api.image.repository }}:{{ .Values.api.image.tag }}"
          imagePullPolicy: {{ .Values.api.image.pullPolicy }}
          env:
            - {name: API_VERSION, value: {{ $v }}}
            - {name: AWS_REGION, value: {{ .Values.aws.region | quote }}}
            - {name: EXPORT_BUCKET, value: {{ .Values.aws.exportBucket | quote }}}
            {{- with .Values.aws.s3Endpoint }}
            - {name: S3_ENDPOINT, value: {{ . | quote }}}
            {{- end }}
            {{- with .Values.aws.localAccessKey }}
            - {name: AWS_ACCESS_KEY_ID, value: {{ . | quote }}}
            - {name: AWS_SECRET_ACCESS_KEY, value: {{ . | quote }}}
            {{- end }}
          ports:
            - {name: http, containerPort: 8080}
          readinessProbe:
            httpGet: {path: /healthz, port: http}
          resources: {{- toYaml .Values.resources | nindent 12 }}
          securityContext: {allowPrivilegeEscalation: false, readOnlyRootFilesystem: true, capabilities: {drop: [ALL]}}
{{- end -}}
{{- end -}}
