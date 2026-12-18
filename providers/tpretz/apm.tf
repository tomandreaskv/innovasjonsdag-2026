# APM-proxy (plan 04, steg 2). Kjør i samme workspace som kubernetes.tf (f.eks. "kind").
# Provideren har ingen felter for APM-fanen (data collection, rate limit, resource attributes).
# De settes i UI eller API, se plans/04-apm.md.
resource "zabbix_proxy" "apm" {
  name           = "apm-proxy"
  operating_mode = "active"
}

# Host for Telemetry query-items (zabbix_item_telemetry, fra forken av provideren).
# Overvåkes av apm-proxy, som har datakilden og telemetry query pollers.
resource "zabbix_host" "otel_demo" {
  host    = "otel-demo"
  name    = "OpenTelemetry demo"
  groups  = [zabbix_hostgroup.app.id]
  proxyid = zabbix_proxy.apm.id
}

# Resultatet er JSON (verdi per alias og tidsintervall), derfor valuetype "text".
# StatusCode må stemme med ClickHouse: SELECT DISTINCT StatusCode FROM otel.otel_traces
resource "zabbix_item_telemetry" "span_errors" {
  hostid      = zabbix_host.otel_demo.id
  name        = "Spans med feil"
  key         = "telemetry.spans.errors"
  signal_type = "traces"
  valuetype   = "text"
  delay       = "1m"

  aggregated_column {
    function = "count"
    alias    = "errors"
  }

  condition {
    column   = "StatusCode"
    operator = "equals"
    value    = "Error"
  }
}

resource "zabbix_item_telemetry" "span_latency_p95" {
  hostid      = zabbix_host.otel_demo.id
  name        = "Span-latens p95"
  key         = "telemetry.spans.latency.p95"
  signal_type = "traces"
  valuetype   = "text"
  delay       = "1m"

  aggregated_column {
    function   = "percentile"
    column     = "Duration"
    percentile = "95"
    alias      = "p95"
  }
}

resource "zabbix_item_telemetry" "error_logs" {
  hostid      = zabbix_host.otel_demo.id
  name        = "Feillogger"
  key         = "telemetry.logs.errors"
  signal_type = "logs"
  valuetype   = "text"
  delay       = "1m"

  aggregated_column {
    function = "count"
    alias    = "errors"
  }

  # Appene skriver alvorlighet med ulik case (ERROR og error)
  filter_type = "or"

  condition {
    column   = "SeverityText"
    operator = "equals"
    value    = "ERROR"
  }

  condition {
    column   = "SeverityText"
    operator = "equals"
    value    = "error"
  }
}

# Tall ut av JSON-en. Resultatet er en liste med 15s-bøtter, tom liste når det
# ikke er noen treff, så summen/maks over bøttene gir 0 i stedet for feil.
resource "zabbix_item_dependent" "span_errors_count" {
  hostid        = zabbix_host.otel_demo.id
  master_itemid = zabbix_item_telemetry.span_errors.id
  name          = "Spans med feil (antall)"
  key           = "telemetry.spans.errors.count"
  valuetype     = "unsigned"

  preprocessor {
    type   = "javascript"
    params = ["return JSON.parse(value).reduce(function (s, b) { return s + b.errors; }, 0);"]
  }
}

resource "zabbix_item_dependent" "span_latency_p95_ms" {
  hostid        = zabbix_host.otel_demo.id
  master_itemid = zabbix_item_telemetry.span_latency_p95.id
  name          = "Span-latens p95 (ms)"
  key           = "telemetry.spans.latency.p95.ms"
  valuetype     = "float"
  units         = "ms"

  preprocessor {
    type   = "javascript"
    params = ["return Math.max.apply(null, JSON.parse(value).map(function (b) { return b.p95 / 1e6; }).concat([0]));"]
  }
}

resource "zabbix_item_dependent" "error_logs_count" {
  hostid        = zabbix_host.otel_demo.id
  master_itemid = zabbix_item_telemetry.error_logs.id
  name          = "Feillogger (antall)"
  key           = "telemetry.logs.errors.count"
  valuetype     = "unsigned"

  preprocessor {
    type   = "javascript"
    params = ["return JSON.parse(value).reduce(function (s, b) { return s + b.errors; }, 0);"]
  }
}

resource "zabbix_trigger" "span_errors" {
  name       = "Feilende spans på {HOST.NAME}"
  expression = "min(/${zabbix_host.otel_demo.host}/${zabbix_item_dependent.span_errors_count.key},3m)>0"
  priority   = "warn"
  comments   = "Opprettet av Terraform (plan 04). Spans med StatusCode=Error de siste 3 minuttene."

  tag {
    key   = "scope"
    value = "apm"
  }
}

resource "zabbix_trigger" "span_latency_high" {
  name       = "Høy span-latens (p95) på {HOST.NAME}"
  expression = "avg(/${zabbix_host.otel_demo.host}/${zabbix_item_dependent.span_latency_p95_ms.key},5m)>${var.apm_latency_max_ms}"
  priority   = "average"
  comments   = "Opprettet av Terraform (plan 04). Terskel i ms: var.apm_latency_max_ms."

  tag {
    key   = "scope"
    value = "apm"
  }
}
