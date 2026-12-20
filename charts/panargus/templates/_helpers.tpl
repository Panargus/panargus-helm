{{/* Name helpers. */}}
{{- define "panargus.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "panargus.fullname" -}}
{{- if .Values.fullnameOverride -}}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- $name := default .Chart.Name .Values.nameOverride -}}
{{- if contains $name .Release.Name -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{- define "panargus.labels" -}}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" }}
{{ include "panargus.selectorLabels" . }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end -}}

{{- define "panargus.selectorLabels" -}}
app.kubernetes.io/name: {{ include "panargus.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{- define "panargus.serviceAccountName" -}}
{{- if .Values.serviceAccount.create -}}
{{- default (include "panargus.fullname" .) .Values.serviceAccount.name -}}
{{- else -}}
{{- default "default" .Values.serviceAccount.name -}}
{{- end -}}
{{- end -}}

{{- define "panargus.image" -}}
{{- if .Values.image.digest -}}
{{- printf "%s@%s" .Values.image.repository .Values.image.digest -}}
{{- else -}}
{{- printf "%s:%s" .Values.image.repository (default .Chart.AppVersion .Values.image.tag) -}}
{{- end -}}
{{- end -}}

{{- define "panargus.secretName" -}}
{{- default (printf "%s-auth" (include "panargus.fullname" .)) .Values.auth.existingSecret -}}
{{- end -}}

{{/*
The admin password. Generated once and then read back from the live Secret on
upgrade, so `helm upgrade` does not silently rotate the credential and lock
every client out. A user-supplied password always wins.
*/}}
{{- define "panargus.adminPassword" -}}
{{- if .Values.auth.adminPassword -}}
{{- .Values.auth.adminPassword -}}
{{- else -}}
{{- $existing := lookup "v1" "Secret" .Release.Namespace (printf "%s-auth" (include "panargus.fullname" .)) -}}
{{- if and $existing (index (default dict $existing.data) "admin-password") -}}
{{- index $existing.data "admin-password" | b64dec -}}
{{- else -}}
{{- randAlphaNum 24 -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Convert a Kubernetes quantity to plain bytes. The server's segment_size setting
takes a number, not `16Mi`, and passing the suffix through makes it fail to
parse its own configuration at startup.
*/}}
{{- define "panargus.toBytes" -}}
{{- $v := . | toString -}}
{{- if regexMatch "^[0-9]+Ki$" $v -}}
{{- mul ($v | trimSuffix "Ki" | atoi) 1024 -}}
{{- else if regexMatch "^[0-9]+Mi$" $v -}}
{{- mul ($v | trimSuffix "Mi" | atoi) 1048576 -}}
{{- else if regexMatch "^[0-9]+Gi$" $v -}}
{{- mul ($v | trimSuffix "Gi" | atoi) 1073741824 -}}
{{- else if regexMatch "^[0-9]+$" $v -}}
{{- $v -}}
{{- else -}}
{{- fail (printf "wal.segmentSize %q is not a size this chart understands - use bytes, or a Ki/Mi/Gi quantity such as 16Mi." $v) -}}
{{- end -}}
{{- end -}}

{{/*
Refuse an installation whose volume cannot hold the write-ahead log.

This is the single most common way a first install fails: the server reserves
its WAL up front, so an undersized volume makes it exit with
`Available space: 0.00 B` - which reads like a broken image, not a sizing
mistake. Only plain `<n>Gi`/`<n>Mi` sizes are checked; anything else (Ti, a
quantity with a suffix we do not parse) is assumed to be large enough.
*/}}
{{- define "panargus.validateStorage" -}}
{{- if and .Values.storage.enabled (not .Values.wal.segmentSize) -}}
{{- $size := .Values.storage.size | toString -}}
{{- $gi := regexFind "^[0-9]+Gi$" $size -}}
{{- $mi := regexFind "^[0-9]+Mi$" $size -}}
{{- if $mi -}}
{{- fail (printf "storage.size is %s, far too small for the write-ahead log. Set wal.segmentSize (e.g. 16Mi) and storage.size to at least 4Gi, or raise storage.size to 200Gi." $size) -}}
{{- else if $gi -}}
{{- $n := $gi | trimSuffix "Gi" | atoi -}}
{{- if lt $n 64 -}}
{{- fail (printf "storage.size is %s but the server preallocates its write-ahead log with 2 GiB segments and needs room to grow. Either raise storage.size to 200Gi, or set wal.segmentSize=16Mi to shrink the reservation (then %s is fine)." $size $size) -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}
