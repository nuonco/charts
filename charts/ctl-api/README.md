# ctl-api

![Version: 0.14.0](https://img.shields.io/badge/Version-0.14.0-informational?style=flat-square) ![Type: application](https://img.shields.io/badge/Type-application-informational?style=flat-square) ![AppVersion: 0.0.1](https://img.shields.io/badge/AppVersion-0.0.1-informational?style=flat-square)

A helm chart for deploying the ctl-api (api and workers).

## Overview

This chart deploys the ctl-api, which consists of:

- **API servers** — admin, auth, public, runner, slack, and mcp endpoints, each behind their own ingress/ALB
- **Workers** — Temporal worker deployments, dynamically created from `worker.instances`

The chart supports both AWS (ALB-based ingress) and GCP (Gateway API) deployments.

## Installing the Chart

```bash
helm install ctl-api oci://ghcr.io/nuonco/charts/ctl-api --version <version>
```

## Isolated control-plane builds

`controlPlaneBuilds.enabled: true` runs control-plane builds that execute customer code (terraform, helm, kubernetes
manifest, pulumi and sandbox builds) as one-off Jobs in `controlPlaneBuilds.namespace` instead of inside the worker. A
build pod gets only a token scoped to its job: no service account token, no cloud role, and none of the worker's
environment. The chart creates the namespace with the `restricted` Pod Security level, an executor service account
with no permissions, a Role that lets the worker create Jobs and their token Secrets there, and a NetworkPolicy that
allows DNS, the runner API, and public addresses only. The NetworkPolicy needs a CNI that enforces it; on EKS, turn
on `enableNetworkPolicy` in the VPC CNI. Set `runtimeClassName` (for example `gvisor`), `nodeSelector` and
`tolerations` to run builds on a dedicated node pool. `warm.enabled` keeps capacity and the executor image ready on
those nodes so builds do not wait for a node or an image pull.

## GCP standalone NEGs

When the load balancer is managed outside the cluster (for example by the install's Terraform), set
`api.<service>.neg.enabled: true`. The chart then renders a second ClusterIP Service, `<fullname>-<service>-neg`,
with the same selector and ports as the regular one and a `cloud.google.com/neg` annotation, so GKE creates a
zonal NEG with a fixed name in every zone that has nodes. The regular Service is left untouched. The load
balancer owner attaches to the NEGs by name and owns health checks, Cloud Armor, certificates and DNS; `gcp.enabled`
can then stay `false`.

The NEG name defaults to the regular Service name and can be overridden with `api.<service>.neg.name`. Health
checks must use the serving port: NEG endpoints are pod IPs, so for the port-80 Services that is the pod port.

| Service / NEG         | Service port         | Pod port             | Health check |
| --------------------- | -------------------- | -------------------- | ------------ |
| `<fullname>-public`   | `api.public.port`    | `api.public.port`    | `/readyz`    |
| `<fullname>-runner`   | `api.runner.port`    | `api.runner.port`    | `/readyz`    |
| `<fullname>-auth`     | 80                   | `api.auth.port`      | `/readyz`    |
| `<fullname>-mcp`      | 80                   | `api.mcp.port`       | `/readyz`    |
| `<fullname>-slack`    | 80                   | `api.slack.port`     | `/readyz`    |

Tell the load balancer owner before a release adds, renames or removes one of these Services or a routed path, so
the routing can be updated first. Delete a `-neg` Service only after its NEG has been detached from every backend
service, or GKE cannot garbage-collect the NEG.

## OpenTelemetry export

Disabled by default. To export metrics to an existing OTLP/HTTP collector:

```yaml
environment: production
otel:
  enabled: true
  endpoint: http://otel-collector.observability.svc.cluster.local:4318
  additional_resource_attributes:
    nuon.control_plane.id: cp-example
```

Use a base URL without `/v1/metrics` and an image with OTLP metrics support.
`environment` sets `deployment.environment.name`; pod UID supplies the instance ID.

## Environment Variables

The `env` map is passed directly into the ConfigMap consumed by all API and worker pods. The following variables are supported by the ctl-api application:

| Variable                                          | Required | Description                                         |
| ------------------------------------------------- | -------- | --------------------------------------------------- |
| **General**                                       |          |                                                     |
| `ENV`                                             | yes      | Environment name (e.g. `prod`, `staging`)           |
| `LOG_LEVEL`                                       | no       | Log level (`DEBUG`, `INFO`, `WARN`, `ERROR`)        |
| `GIN_MODE`                                        | no       | Gin framework mode (`release`, `debug`)             |
| `ROOT_DOMAIN`                                     | yes      | Root domain for the deployment                      |
| `APP_URL`                                         | yes      | Full URL of the dashboard UI                        |
| `PUBLIC_API_URL`                                  | yes      | Full URL of the public API                          |
| `RUNNER_API_URL`                                  | yes      | Full URL of the runner API                          |
| `ADMIN_API_URL`                                   | yes      | Full URL of the admin API                           |
| **HTTP**                                          |          |                                                     |
| `HTTP_PORT`                                       | no       | Public API listen port                              |
| `INTERNAL_HTTP_PORT`                              | no       | Internal/admin API listen port                      |
| `RUNNER_HTTP_PORT`                                | no       | Runner API listen port                              |
| `MCP_HTTP_PORT`                                   | no       | MCP API listen port                                 |
| `GRACEFUL_SHUTDOWN_TIMEOUT`                       | no       | Graceful shutdown duration (e.g. `10s`)             |
| `MIDDLEWARES`                                     | yes      | Comma-separated middleware chain for the public API |
| `RUNNER_MIDDLEWARES`                              | yes      | Comma-separated middleware chain for the runner API |
| `INTERNAL_MIDDLEWARES`                            | yes      | Comma-separated middleware chain for the admin API  |
| **Database (PostgreSQL)**                         |          |                                                     |
| `DB_HOST`                                         | yes      | PostgreSQL host                                     |
| `DB_NAME`                                         | yes      | PostgreSQL database name                            |
| `DB_USER`                                         | yes      | PostgreSQL user                                     |
| `DB_REGION`                                       | yes      | AWS region for IAM auth                             |
| `DB_USE_SSL`                                      | no       | Enable TLS (`true`/`false`)                         |
| `DB_SSL_MODE`                                     | no       | TLS mode (e.g. `verify-full`)                       |
| `DB_USE_ZAP`                                      | no       | Use Zap logger for DB queries                       |
| `DB_USE_IAM`                                      | no       | Use IAM authentication for RDS                      |
| `DB_MIGRATIONS_PATH`                              | no       | Path to migration files                             |
| **ClickHouse**                                    |          |                                                     |
| `CLICKHOUSE_DB_HOST`                              | yes      | ClickHouse host                                     |
| `CLICKHOUSE_DB_PORT`                              | yes      | ClickHouse native port                              |
| `CLICKHOUSE_DB_NAME`                              | yes      | ClickHouse database name                            |
| `CLICKHOUSE_DB_USER`                              | yes      | ClickHouse user                                     |
| `CLICKHOUSE_DB_PASSWORD`                          | yes      | ClickHouse password (via `envSecrets`)              |
| `CLICKHOUSE_DB_USE_TLS`                           | no       | Enable TLS for ClickHouse                           |
| **Auth / OIDC**                                   |          |                                                     |
| `NUON_AUTH_PROVIDER_TYPE`                         | yes      | Auth provider type (e.g. `google`, `oidc`)          |
| `NUON_AUTH_CLIENT_ID`                             | yes      | OIDC client ID                                      |
| `NUON_AUTH_CLIENT_SECRET`                         | yes      | OIDC client secret (via `envSecrets`)               |
| `NUON_AUTH_ISSUER_URL`                            | yes      | OIDC issuer URL                                     |
| `NUON_AUTH_REDIRECT_URL`                          | yes      | OIDC redirect URL                                   |
| `NUON_AUTH_SESSION_KEY`                           | yes      | Session encryption key (via `envSecrets`)           |
| `NUON_AUTH_ALLOWED_DOMAINS`                       | no       | Comma-separated allowed email domains               |
| `NUON_AUTH_ALLOW_ALL_USERS`                       | no       | Allow any authenticated user (`true`/`false`)       |
| **Temporal**                                      |          |                                                     |
| `TEMPORAL_HOST`                                   | yes      | Temporal frontend address (host:port)               |
| `TEMPORAL_MAX_CONCURRENT_ACTIVITIES`              | no       | Max concurrent Temporal activities                  |
| `TEMPORAL_STICKY_WORKFLOW_CACHE_SIZE`             | no       | Sticky workflow cache size                          |
| `TEMPORAL_UI_URL`                                 | no       | Temporal UI URL                                     |
| `TEMPORAL_WORKFLOW_FAILURE_PANIC`                 | no       | Panic on workflow failure (`true`/`false`)          |
| `SANDBOX_MODE_SLEEP`                              | no       | Sleep duration in sandbox mode                      |
| **Runner**                                        |          |                                                     |
| `RUNNER_CONTAINER_IMAGE_URL`                      | yes      | Container image URL for runners                     |
| `RUNNER_CONTAINER_IMAGE_TAG`                      | yes      | Container image tag for runners                     |
| `APP_REGION`                                      | yes      | AWS region for the application                      |
| **Management / Infrastructure**                   |          |                                                     |
| `MANAGEMENT_ACCOUNT_ID`                           | yes      | AWS account ID for the management account           |
| `MANAGEMENT_ECR_REGISTRY_ARN`                     | yes      | ECR registry ARN                                    |
| `MANAGEMENT_ECR_REGISTRY_ID`                      | yes      | ECR registry ID                                     |
| `MANAGEMENT_IAM_ROLE_ARN`                         | yes      | IAM role ARN for org access                         |
| **DNS**                                           |          |                                                     |
| `DNS_MANAGEMENT_IAM_ROLE_ARN`                     | yes      | IAM role ARN for DNS management                     |
| `DNS_ROOT_DOMAIN`                                 | yes      | Route 53 root domain                                |
| `DNS_ZONE_ID`                                     | yes      | Route 53 hosted zone ID                             |
| **Org Runner (K8s)**                              |          |                                                     |
| `ORG_RUNNER_K8S_CA_DATA`                          | yes      | Cluster CA certificate data                         |
| `ORG_RUNNER_K8S_CLUSTER_ID`                       | yes      | EKS cluster name                                    |
| `ORG_RUNNER_K8S_IAM_ROLE_ARN`                     | yes      | IAM role ARN for cluster access                     |
| `ORG_RUNNER_K8S_PUBLIC_ENDPOINT`                  | yes      | EKS cluster API endpoint                            |
| `ORG_RUNNER_OIDC_PROVIDER_ARN`                    | yes      | EKS OIDC provider ARN                               |
| `ORG_RUNNER_OIDC_PROVIDER_URL`                    | yes      | EKS OIDC provider URL                               |
| `ORG_RUNNER_REGION`                               | yes      | AWS region for the runner cluster                   |
| `ORG_RUNNER_K8S_USE_DEFAULT_CREDS`                | no       | Use default credentials for K8s auth                |
| `ORG_RUNNER_SUPPORT_ROLE_ARN`                     | no       | IAM role ARN for internal support access            |
| `RUNNER_DEFAULT_SUPPORT_IAM_ROLE_ARN`             | no       | Default support IAM role ARN                        |
| **CloudFormation**                                |          |                                                     |
| `AWS_CLOUDFORMATION_STACK_TEMPLATE_BASE_URL`      | yes      | S3 base URL for CloudFormation templates            |
| `AWS_CLOUDFORMATION_STACK_TEMPLATE_BUCKET`        | yes      | S3 bucket name for CloudFormation templates         |
| `AWS_CLOUDFORMATION_STACK_TEMPLATE_BUCKET_REGION` | yes      | S3 bucket region                                    |
| **GitHub**                                        |          |                                                     |
| `GITHUB_APP_ID`                                   | yes      | GitHub App ID                                       |
| `GITHUB_APP_KEY`                                  | yes      | GitHub App private key (via `envSecrets`)           |
| `INTEGRATION_GITHUB_INSTALL_ID`                   | no       | GitHub App installation ID                          |
| **Misc**                                          |          |                                                     |
| `EVALUATION_JOURNEY_ENABLED`                      | no       | Enable evaluation journey feature                   |
| `INTERNAL_SLACK_WEBHOOK_URL`                      | no       | Slack webhook URL for internal notifications        |
| `SEGMENT_WRITE_KEY`                               | no       | Segment analytics write key (deprecated)            |
| `LOOPS_API_KEY`                                   | no       | Loops API key                                       |

## Values

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| api.admin.autoscaling.maxReplicas | int | `3` | Maximum replicas for admin API |
| api.admin.autoscaling.minReplicas | int | `1` | Minimum replicas for admin API |
| api.admin.autoscaling.targetCPUUtilizationPercentage | int | `80` | Target CPU utilization for admin API autoscaling |
| api.admin.autoscaling.targetMemoryUtilizationPercentage | int | `80` | Target memory utilization for admin API autoscaling |
| api.admin.domain | string | `""` | Admin API domain |
| api.admin.enabled | bool | `false` | Run the admin API workload (Deployment, Service, PDB, HPA, and ALB / GCP route) |
| api.admin.port | int | `8080` | Admin API container port |
| api.auth.autoscaling.maxReplicas | int | `3` | Maximum replicas for auth API |
| api.auth.autoscaling.minReplicas | int | `1` | Minimum replicas for auth API |
| api.auth.autoscaling.targetCPUUtilizationPercentage | int | `80` | Target CPU utilization for auth API autoscaling |
| api.auth.autoscaling.targetMemoryUtilizationPercentage | int | `80` | Target memory utilization for auth API autoscaling |
| api.auth.domain | string | `""` | Auth API domain |
| api.auth.domain_certificate | string | `""` | Auth API TLS certificate ARN (AWS) or name (GCP) |
| api.auth.neg.enabled | bool | `false` | Create `<fullname>-auth-neg`, a second ClusterIP Service annotated `cloud.google.com/neg` so GKE creates a standalone zonal NEG for a load balancer managed outside the cluster. See "GCP standalone NEGs". |
| api.auth.neg.name | string | `""` | NEG name. Defaults to the regular Service name (`<fullname>-auth`). |
| api.auth.port | int | `8080` | Auth API container port |
| api.dashboard_admin.alb | object | `{"domain":"","domain_certificate":"","enabled":false}` | Expose dashboard-admin via a dedicated internet-facing ALB. Set `enabled: false` to keep it reachable only inside the cluster (e.g. proxied by the dashboard-ui service). |
| api.dashboard_admin.alb.domain | string | `""` | Public domain for the ALB (external-dns hostname) |
| api.dashboard_admin.alb.domain_certificate | string | `""` | TLS certificate ARN (AWS) or name (GCP) for the ALB |
| api.dashboard_admin.alb.enabled | bool | `false` | Whether to create the internet-facing ALB ingress |
| api.dashboard_admin.autoscaling.maxReplicas | int | `1` |  |
| api.dashboard_admin.autoscaling.minReplicas | int | `1` |  |
| api.dashboard_admin.autoscaling.targetCPUUtilizationPercentage | int | `75` |  |
| api.dashboard_admin.autoscaling.targetMemoryUtilizationPercentage | int | `75` |  |
| api.dashboard_admin.enabled | bool | `false` | Run the dashboard-admin workload (Deployment + ClusterIP Service + HPA). The Service is always cluster-internal, so the dashboard-ui chart can proxy to it regardless of whether the ALB below is enabled. |
| api.dashboard_admin.port | int | `8085` | Dashboard admin container port |
| api.liveness_probe | object | `{}` | Liveness probe configuration for API deployments |
| api.mcp.autoscaling.maxReplicas | int | `2` | Maximum replicas for MCP API |
| api.mcp.autoscaling.minReplicas | int | `1` | Minimum replicas for MCP API |
| api.mcp.autoscaling.targetCPUUtilizationPercentage | int | `60` | Target CPU utilization for MCP API autoscaling |
| api.mcp.autoscaling.targetMemoryUtilizationPercentage | int | `75` | Target memory utilization for MCP API autoscaling |
| api.mcp.domain | string | `""` | MCP API domain (e.g. mcp.<root_domain>) |
| api.mcp.domain_certificate | string | `""` | MCP API TLS certificate ARN (AWS) or name (GCP) |
| api.mcp.enabled | bool | `true` | Run the MCP API workload (Deployment + Service + ALB/Ingress). Defaults to true so existing installs keep the MCP API; set false to omit it. |
| api.mcp.neg.enabled | bool | `false` | Create `<fullname>-mcp-neg`, a second ClusterIP Service annotated `cloud.google.com/neg` so GKE creates a standalone zonal NEG for a load balancer managed outside the cluster. See "GCP standalone NEGs". |
| api.mcp.neg.name | string | `""` | NEG name. Defaults to the regular Service name (`<fullname>-mcp`). |
| api.mcp.port | int | `8088` | MCP API container port |
| api.nodeSelector | object | `{}` | Node selector for API pods |
| api.public.autoscaling.maxReplicas | int | `3` | Maximum replicas for public API |
| api.public.autoscaling.minReplicas | int | `1` | Minimum replicas for public API |
| api.public.autoscaling.targetCPUUtilizationPercentage | int | `80` | Target CPU utilization for public API autoscaling |
| api.public.autoscaling.targetMemoryUtilizationPercentage | int | `80` | Target memory utilization for public API autoscaling |
| api.public.domain | string | `""` | Public API domain |
| api.public.domain_certificate | string | `""` | Public API TLS certificate ARN (AWS) or name (GCP) |
| api.public.neg.enabled | bool | `false` | Create `<fullname>-public-neg`, a second ClusterIP Service annotated `cloud.google.com/neg` so GKE creates a standalone zonal NEG for a load balancer managed outside the cluster. See "GCP standalone NEGs". |
| api.public.neg.name | string | `""` | NEG name. Defaults to the regular Service name (`<fullname>-public`). |
| api.public.port | int | `8080` | Public API container port |
| api.readiness_probe | object | `{}` | Readiness probe configuration for API deployments |
| api.resources | object | `{"requests":{"cpu":"100m","memory":"128Mi"}}` | Default resources for every api deployment. Each api.<service> (public, admin, runner, auth, dashboard_admin, slack, mcp) can override this block — individual fields deep-merge over these defaults. `limits` is optional and can be omitted globally or per service. |
| api.resources.requests.cpu | string | `"100m"` | CPU request for API containers |
| api.resources.requests.memory | string | `"128Mi"` | Memory request for API containers |
| api.runner.autoscaling.maxReplicas | int | `3` | Maximum replicas for runner API |
| api.runner.autoscaling.minReplicas | int | `1` | Minimum replicas for runner API |
| api.runner.autoscaling.targetCPUUtilizationPercentage | int | `80` | Target CPU utilization for runner API autoscaling |
| api.runner.autoscaling.targetMemoryUtilizationPercentage | int | `80` | Target memory utilization for runner API autoscaling |
| api.runner.domain | string | `""` | Runner API domain |
| api.runner.domain_certificate | string | `""` | Runner API TLS certificate ARN (AWS) or name (GCP) |
| api.runner.neg.enabled | bool | `false` | Create `<fullname>-runner-neg`, a second ClusterIP Service annotated `cloud.google.com/neg` so GKE creates a standalone zonal NEG for a load balancer managed outside the cluster. See "GCP standalone NEGs". |
| api.runner.neg.name | string | `""` | NEG name. Defaults to the regular Service name (`<fullname>-runner`). |
| api.runner.port | int | `8080` | Runner API container port |
| api.slack.autoscaling.maxReplicas | int | `2` |  |
| api.slack.autoscaling.minReplicas | int | `2` |  |
| api.slack.autoscaling.targetCPUUtilizationPercentage | int | `75` |  |
| api.slack.autoscaling.targetMemoryUtilizationPercentage | int | `75` |  |
| api.slack.domain | string | `""` | Slack listener domain (e.g. slack.<root_domain>) |
| api.slack.domain_certificate | string | `""` | Slack listener TLS certificate ARN (AWS) or name (GCP) |
| api.slack.enabled | bool | `false` | Enable the Slack integration listener (deployment, service, ALB) |
| api.slack.neg.enabled | bool | `false` | Create `<fullname>-slack-neg`, a second ClusterIP Service annotated `cloud.google.com/neg` so GKE creates a standalone zonal NEG for a load balancer managed outside the cluster. See "GCP standalone NEGs". |
| api.slack.neg.name | string | `""` | NEG name. Defaults to the regular Service name (`<fullname>-slack`). |
| api.slack.port | int | `8089` | Slack listener container port |
| api.tolerations | list | `[]` | Tolerations for API pods |
| api.topologySpreadConstraints | list | `[]` | Topology spread constraints for API pods (applied to admin, auth, public, runner, startup) |
| auth.enabled | bool | `false` | Enable the auth API endpoint |
| auth.envSecrets | list | `[]` | Secrets specific to the auth API |
| controlPlaneBuilds.createNamespace | bool | `true` | Create the namespace. Set to `false` when it is managed outside the chart. |
| controlPlaneBuilds.enabled | bool | `false` | Run control-plane builds that execute customer code (terraform, helm, kubernetes manifest, pulumi and sandbox builds) as one-off pods in their own namespace instead of inside the worker. Sets `CONTROL_PLANE_BUILD_ISOLATION=pod` on the workers. Sandbox-mode orgs and GCP control planes stay in-process. |
| controlPlaneBuilds.image.repository | string | `""` | Executor image repository. Defaults to `image.repository`; the executor is the ctl-api binary run as `build-executor`. |
| controlPlaneBuilds.image.tag | string | `""` | Executor image tag. Defaults to `image.tag`. |
| controlPlaneBuilds.namespace | string | `"ctl-api-builds"` | Namespace the build pods run in. |
| controlPlaneBuilds.networkPolicy.deniedCIDRs | list | `["0.0.0.0/8","10.0.0.0/8","172.16.0.0/12","192.168.0.0/16","100.64.0.0/10","169.254.0.0/16"]` | Ranges build pods may not reach: private networks, carrier-grade NAT, link-local (which includes instance metadata), and `0.0.0.0/8`. |
| controlPlaneBuilds.networkPolicy.enabled | bool | `true` | Deny ingress to the builds namespace and limit egress to DNS, the runner API, and addresses outside `deniedCIDRs`. Needs a CNI that enforces NetworkPolicy; on EKS, the VPC CNI with `enableNetworkPolicy`. A build pod refuses to run when it can reach instance metadata or the Kubernetes API, so disable this only if you supply your own. |
| controlPlaneBuilds.nodeSelector | object | `{}` | Node selector for build pods. |
| controlPlaneBuilds.resources.cpu | string | `"2"` | CPU request and limit per build pod. |
| controlPlaneBuilds.resources.ephemeralStorage | string | `"20Gi"` | Size of the build pod's `/tmp` workspace. |
| controlPlaneBuilds.resources.memory | string | `"4Gi"` | Memory request and limit per build pod. |
| controlPlaneBuilds.runnerAPIURL | string | `""` | Runner API URL the build pods call. Defaults to the in-cluster runner Service. |
| controlPlaneBuilds.runtimeClassName | string | `""` | RuntimeClass for build pods, e.g. `gvisor`. |
| controlPlaneBuilds.serviceAccountName | string | `"ctl-api-build-executor"` | Service account the build pods run as. It has no RBAC, no cloud role, and its token is never mounted. |
| controlPlaneBuilds.tolerations | list | `[]` | Tolerations for build pods. Only `key`, `value` and `effect` are used; a toleration without a value matches any value. |
| controlPlaneBuilds.warm.enabled | bool | `false` | Keep build capacity ready so builds skip node provisioning and image pulls. Runs low-priority placeholder pods that real builds preempt, and a DaemonSet that keeps the executor image cached on build nodes. |
| controlPlaneBuilds.warm.pauseImage | string | `"registry.k8s.io/pause:3.10"` | Image for the placeholder and cache-holding containers. |
| controlPlaneBuilds.warm.placeholders | int | `1` | Placeholder pods, each reserving one build's `resources`. |
| env | object | `{}` | Environment variables set via the ConfigMap (key/value pairs) |
| envSecrets | list | `[]` | Secrets to inject as environment variables Example: ```yaml envSecrets:   - name: SECRET_KEY     valueFrom:       name: my-secret       key: secret-key ``` |
| environment | string | `""` | Deployment environment name (e.g. `production`, `staging`) |
| fullnameOverride | string | `""` | Override the full release name |
| gcp | object | disabled | GCP-specific configuration. When enabled, GCP Gateway/HTTPRoute/HealthCheckPolicy resources are created instead of AWS ALBs. |
| gcp.certMap | string | `""` | Certificate Manager certificate map name. Required when `scope: global`. |
| gcp.certificates | list | `[]` | Regional Certificate Manager certificate names (must be in the cluster's region). Required when `scope: regional`. |
| gcp.enabled | bool | `false` | Enable GCP ingress resources (Gateway API). Requires the Gateway API and `networking.gke.io` CRDs to be installed on the cluster. |
| gcp.externalRoutes | list | `["public","runner","auth","mcp","slack","dashboard_admin"]` | Routes attached to `external-gateway`. Valid keys: `public`, `runner`, `auth`, `mcp`, `slack`, `dashboard_admin`. A route listed here and in `psc.routes` gets one HTTPRoute per gateway (`<name>` and `<name>-psc`); a route in neither gets no HTTPRoute. The admin API (`ctl-api-admin`) is rejected here and in `psc.routes`; it is only ever served on `internal-gateway`. |
| gcp.logging | object | `{"enabled":true,"sampleRate":1000000}` | Backend service access logging, set on each backend's GCPBackendPolicy |
| gcp.logging.enabled | bool | `true` | Enable LB access logging for the backends |
| gcp.logging.sampleRate | int | `1000000` | Fraction of requests logged, in millionths (`1000000` logs every request) |
| gcp.psc | object | `{"addressName":"","allowedNamespaces":["dashboard-ui"],"certificates":[],"enabled":false,"globalAccess":true,"routes":["public","auth","mcp"]}` | Internal `gke-l7-rilb` gateway (`psc-gateway`) meant to be published as a Private Service Connect service attachment. The service attachment and PSC NAT subnet are created outside the chart. Requires the proxy-only subnet. |
| gcp.psc.addressName | string | `""` | Name of a pre-created regional static internal IP for the gateway, so its forwarding rule has a known address |
| gcp.psc.allowedNamespaces | list | `["dashboard-ui"]` | Namespaces (besides the release namespace) whose HTTPRoutes may attach to `psc-gateway`. Add `grafana-lgtm` if it is deployed and its route should be reachable over PSC. |
| gcp.psc.certificates | list | `[]` | Regional Certificate Manager certificate names attached to the HTTPS listener (must be in the cluster's region) |
| gcp.psc.enabled | bool | `false` | Create `psc-gateway` |
| gcp.psc.globalAccess | bool | `true` | Enable global access on the gateway's forwarding rule (GCPGatewayPolicy). It can't be added after a PSC service attachment references the forwarding rule, so leave it on unless you're sure. |
| gcp.psc.routes | list | `["public","auth","mcp"]` | Routes attached to `psc-gateway`, each as its own `<name>-psc` HTTPRoute annotated `external-dns.alpha.kubernetes.io/controller: none` so the gateway's internal VIP never reaches public DNS. Same keys as `externalRoutes`, except `dashboard_admin`: a PSC consumer can send any Host header, so it and the admin API are rejected (validated even when `enabled: false`). |
| gcp.scope | string | `"global"` | Scope of the external gateway and its certificate: `global` (global external Application LB, certificate attached via a Certificate Manager certificate map) or `regional` (regional external Application LB, regional Certificate Manager certificates attached to the HTTPS listener). Regional requires a proxy-only subnet in the cluster's region. |
| gcp.securityPolicy | string | `""` | Cloud Armor security policy name attached via GCPBackendPolicy (omit to skip Cloud Armor; the GCPBackendPolicy is always created for `logging`) |
| image.repository | string | `""` | Container image repository |
| image.tag | string | `""` | Container image tag |
| ingress.enabled | bool | `true` | Render ingress resources: the AWS ALB Ingresses, or the GKE Gateways, HTTPRoutes and backend policies when `gcp.enabled`. Set to `false` when the load balancer is managed outside the cluster and reaches the pods through standalone NEGs (`api.<service>.neg`). The admin API then has no route at all and is reachable only in-cluster. |
| ingressGroups | object | `{"internal":{"name":"","tags":""},"public":{"name":"","tags":""}}` | Share one ALB across ingresses. An empty name keeps a separate ALB per ingress. Members of a group must use the same scheme, and the controller rejects a group whose members disagree on tags. |
| ingressGroups.internal.name | string | `""` | `alb.ingress.kubernetes.io/group.name` for the internal admin ingress. |
| ingressGroups.internal.tags | string | `""` | `alb.ingress.kubernetes.io/tags` applied to every internal member, replacing the per-service tags. |
| ingressGroups.public.name | string | `""` | `alb.ingress.kubernetes.io/group.name` for the internet-facing ingresses. |
| ingressGroups.public.tags | string | `""` | `alb.ingress.kubernetes.io/tags` applied to every public member, replacing the per-service tags. |
| nameOverride | string | `""` | Override the chart name |
| otel.additional_resource_attributes | object | `{}` | Additional OTEL resource attributes, overriding defaults. |
| otel.enabled | bool | `false` | Enable control-plane OTLP export (currently metrics). |
| otel.endpoint | string | `""` | HTTP(S) collector base URL, required when enabled. Uses HTTP/protobuf; omit /v1/metrics. |
| serviceAccount.annotations | object | `{}` | Annotations to add to the service account |
| serviceAccount.enabled | bool | `true` | Whether to create and use a service account |
| serviceAccount.name | string | `""` | Service account name |
| worker.autoscaling.targetCPUUtilizationPercentage | int | `80` | Target CPU utilization for worker autoscaling |
| worker.autoscaling.targetMemoryUtilizationPercentage | int | `80` | Target memory utilization for worker autoscaling |
| worker.instances | list | `[]` | Worker instance definitions. Each entry creates a separate Deployment. Example: ```yaml instances:   - namespace: my-temporal-ns     command: ["./worker", "--namespace", "my-temporal-ns"]     resources:       requests:         cpu: "200m"         memory: "256Mi" ``` |
| worker.nodeSelector | object | `{}` | Node selector for worker pods |
| worker.resources | object | `{}` | Default resource requests/limits for all workers (can be overridden per instance) |
| worker.tolerations | list | `[]` | Tolerations for worker pods |
| worker.topologySpreadConstraints | list | `[]` | Topology spread constraints for worker pods |

----------------------------------------------
Autogenerated from chart metadata using [helm-docs v1.14.2](https://github.com/norwoodj/helm-docs/releases/v1.14.2)
