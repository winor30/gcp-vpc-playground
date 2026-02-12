# gcp-vpc-playground (script-based PoC)

Script-based PoC for the following architecture:

- Shared VPC mode (organization/folder環境):
  - 3 GCP projects (1 Shared VPC host + 2 service projects)
  - Shared VPC with 2 subnets (A/B split)
  - Cloud Run service in each service project
- Single-project mode (personal account環境):
  - 1 GCP project
  - 2 subnets (A/B split)
  - Cloud Run service 2つを同一project内で作成
- Cloud Run ingress: `internal-and-cloud-load-balancing`
- Cloud Run egress: Direct VPC, `all-traffic`
- Private Google Access enabled on both subnets
- External HTTP Load Balancer for each Cloud Run (internet access path)
- Service-to-service communication via each peer's `run.app` URL (no Internal LB)

## Prerequisites

- `gcloud` CLI installed and authenticated.
- Billing account ID.
- Shared VPC modeを使う場合は organization/folder 配下で project 作成できる権限。

## Directory

- `scripts/setup.sh`: create/update PoC resources
- `scripts/verify.sh`: verify external LB and Cloud Run peer calls
- `scripts/cleanup.sh`: delete cost-heavy resources only
- `services/runner/`: minimal Go app container source
- `artifacts/state.env`: generated state for verify/cleanup

## Environment variables

Required:

- `BILLING_ACCOUNT_ID`

Optional:

- `FOLDER_ID` (organization/folder運用時のみ)
- `REGION` (default: `us-central1`)
- `PREFIX` (default: `gcp-vpc-poc`)
- `SUFFIX` (default: auto-generated)
- `NETWORK_NAME` (default: `shared-main`)
- `SUBNET_A_NAME` (default: `shared-subnet-a`)
- `SUBNET_B_NAME` (default: `shared-subnet-b`)
- `SUBNET_A_CIDR` (default: `10.10.0.0/24`)
- `SUBNET_B_CIDR` (default: `10.10.1.0/24`)
- `TOPOLOGY_MODE` (`auto` | `shared-vpc` | `single-project`, default: `auto`)

## Setup

```bash
export BILLING_ACCOUNT_ID="000000-000000-000000"
# organization環境なら指定
# export FOLDER_ID="123456789012"

./scripts/setup.sh
```

This writes `artifacts/state.env` and `artifacts/setup-summary.txt`.
`TOPOLOGY_MODE=auto` の場合:
- `FOLDER_ID` あり or organization検出あり: `shared-vpc` で構築
- それ以外: `single-project` で構築

## Verify

```bash
./scripts/verify.sh
```

Verification checks:

1. External access to Service A via LB
2. External access to Service B via LB
3. Service A `/call-peer` -> Service B `run.app`
4. Service B `/call-peer` -> Service A `run.app`

## Cleanup (cost-heavy resources only)

```bash
./scripts/cleanup.sh
```

Cleanup intentionally deletes only high-cost/active resources:

- External LB stack (forwarding rule, proxy, url-map, backend, NEG, IP)
- Cloud Run services
- Runtime service accounts created by setup

Cleanup intentionally preserves:

- Projects
- Enabled APIs
- VPCネットワークとサブネット

## Notes

- Service-to-service path is `run.app` based and requires:
  - `ingress=internal-and-cloud-load-balancing`
  - Direct VPC egress with `all-traffic`
  - Private Google Access on source subnets
- Internal HTTPS LB is intentionally not used in this PoC.
- 個人アカウント（organizationなし）では Shared VPC を有効化できないため、`single-project` モードで実装されます。
