{{/*
  templates/_helpers.tpl
  Shared template helpers for lis-chart
*/}}

{{/*
Expand the name of the chart.
*/}}
{{- define "lis-chart.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
*/}}
{{- define "lis-chart.fullname" -}}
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

{{/*
Create chart label.
*/}}
{{- define "lis-chart.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "lis-chart.labels" -}}
helm.sh/chart: {{ include "lis-chart.chart" . }}
{{ include "lis-chart.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/environment: {{ .Values.global.environment }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "lis-chart.selectorLabels" -}}
app.kubernetes.io/name: {{ include "lis-chart.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
ServiceAccount name
*/}}
{{- define "lis-chart.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "lis-chart.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{/*
RabbitMQ host
*/}}
{{- define "lis-chart.rabbitmqHost" -}}
{{- printf "%s-rabbitmq" (include "lis-chart.fullname" .) }}
{{- end }}

{{/*
Redis host
*/}}
{{- define "lis-chart.redisHost" -}}
{{- printf "%s-redis-master" (include "lis-chart.fullname" .) }}
{{- end }}

{{/*
Image pull policy based on environment
*/}}
{{- define "lis-chart.imagePullPolicy" -}}
{{- if eq .Values.global.environment "dev" }}Always
{{- else }}IfNotPresent
{{- end }}
{{- end }}
