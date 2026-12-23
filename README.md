# Production-Style Deployment on AWS EKS — Portfolio Demo

> **Honest framing:** this is a portfolio/demo project by Tom, a DevOps and
> AWS cloud engineer based in Bengaluru with ~6.5 years of IT experience,
> built to show exactly how I would deploy a client's application. It is
> not a client engagement and carries no client metrics. The app is
> deliberately tiny — the point is the platform around it.

A small FastAPI service, containerised properly, deployed to Amazon EKS
with Helm, infrastructure defined in Terraform, and shipped by GitHub
Actions using OIDC — no long-lived AWS keys anywhere.

## The problem this solves

Startups often reach production with a setup that works until it doesn't:
one server, manual deploys, SSH access everywhere, no rollback plan, and
an AWS bill nobody can explain. When they ask for help, what they need is
a boring, reliable platform:

- Deploys that are automated, repeatable and reversible
- Infrastructure that is code, reviewed in pull requests, not console clicks
- Credentials that are short-lived and scoped, not shared access keys
- Costs that are understood before the invoice arrives

This demo is that platform in miniature, built the same way I would build
it for a client, at demo scale.

## Architecture

```mermaid
flowchart LR
    Dev[Developer] -->|git push| GH[GitHub]
    GH -->|OIDC token, no static keys| Role[AWS IAM role<br/>scoped to repo + main]
    Role --> ECR[(Amazon ECR<br/>immutable SHA tags)]
    Role -->|helm upgrade| EKS

    subgraph VPC["VPC 10.0.0.0/16 — 2 AZs"]
        ALB[Application Load Balancer<br/>public subnets]
        subgraph Private["Private subnets"]
            EKS[EKS cluster]
            Pods[demo-api pods x2-6<br/>HPA, probes, non-root]
            EKS --- Pods
        end
        NAT[NAT gateway]
    end

    Users[Users] --> ALB --> Pods
    Pods -->|egress via| NAT
    Pods -.->|IRSA: scoped, short-lived creds| AWS[AWS APIs]
    TF[Terraform] -.->|provisions| VPC
    TF -.->|provisions| ECR
```

```text
Internet ──► ALB (public subnets) ──► pods (private subnets, 2 AZs)
GitHub Actions ──OIDC──► IAM role ──► ECR push + Helm deploy to EKS
Terraform ──► VPC, EKS, node group, ECR, IAM (IRSA + GitHub OIDC)
```

## What was built

| Layer | What's here | Why |
|---|---|---|
| App | FastAPI service with `/healthz`, `/readyz`, `/api/info`, env-based config, unit tests | Health/readiness endpoints are what make rolling deploys and autoscaling safe |
| Container | Multi-stage Dockerfile, non-root user (UID 10001), healthcheck, slim base | Small image, no build tools in production, no root in the container |
| Kubernetes | Helm chart: Deployment (rolling update, `maxUnavailable: 0`), Service, ALB Ingress, ConfigMap, HPA (2–6 replicas), resource requests/limits, probes, topology spread, read-only root filesystem, dropped capabilities | Production defaults, parameterised per environment |
| AWS infrastructure | Terraform: VPC with public/private subnets across 2 AZs, EKS cluster + managed node group (Graviton), ECR with immutable tags + scan-on-push + lifecycle policy, IRSA role for pods, GitHub OIDC role for CI | Everything reproducible from code; nothing clicked together in the console |
| CI/CD | GitHub Actions: tests + Terraform validation on PRs; on merge to `main`, multi-arch image build, push to ECR tagged with the git SHA, Helm deploy with `--wait`, rollout verification, automatic rollback on failure | Every production change is traceable to a commit and reversible in one command |

## Security decisions

- **No static AWS keys.** CI assumes an IAM role via GitHub OIDC, pinned
  to one repository and the `main` branch. Pods get AWS credentials via
  IRSA, scoped to one service account in one namespace.
- **Least privilege.** The CI role can push to one ECR repository,
  describe one cluster, and edit resources in one Kubernetes namespace
  (via an EKS access entry) — nothing else. The app role has *no* AWS
  permissions attached, because the demo app needs none.
- **Private nodes.** Worker nodes sit in private subnets with no public
  IPs; only the ALB is internet-facing.
- **Hardened pods.** Non-root, read-only root filesystem, all Linux
  capabilities dropped, seccomp `RuntimeDefault`, resource limits set.
- **Supply chain basics.** Immutable image tags (no silent overwrites),
  ECR scan-on-push, images tagged by commit SHA, never `latest` in prod.
- **Secrets stay out of git and ConfigMaps.** This demo has no secrets;
  for a client I would add External Secrets Operator backed by AWS
  Secrets Manager.

## Cost decisions (and what this actually costs)

EKS is not the cheapest way to run a tiny app, and a good consultant says
so. Approximate on-demand cost in `us-east-1` if left running 24/7
(prices checked December 2026; always verify before budgeting):

| Item | Approx. monthly |
|---|---|
| EKS control plane ($0.10/hr, standard support) | $73 |
| 2 × t4g.medium nodes (Graviton) | $49 |
| NAT gateway (1, demo choice) + public IPv4 | $37 |
| Application Load Balancer + IPv4 addresses | $29 |
| EBS volumes, ECR, logs | ~$5 |
| **Total** | **~$190/month** |

Cost choices made deliberately:

- **Graviton (ARM) nodes + multi-arch images** — cheaper per vCPU than x86.
- **One NAT gateway instead of one per AZ** — saves ~$33/month at demo
  scale; for production I would run one per AZ for availability and say
  why. (VPC endpoints are another lever when NAT data charges grow.)
- **Kubernetes version kept in standard support** — letting a version age
  into extended support multiplies the control-plane fee by 6 ($0.60/hr).
  Upgrades are scheduled work, not a surprise.
- **Right-sized requests/limits + HPA** — scale pods on demand instead of
  over-provisioning nodes.
- **Demo discipline:** spin it up, show it, `terraform destroy` it. A
  weekend of demo costs roughly $13, not $190. The expensive EKS cluster
  is the forgotten one.

For a client whose real need is "run one small API cheaply", I would
honestly compare ECS Fargate or a single well-managed instance against
EKS first. Kubernetes earns its cost when there are multiple services,
a team deploying independently, or a platform to grow into.

## Run it locally

```bash
cd app
python -m venv .venv && source .venv/bin/activate
pip install -r requirements-dev.txt
python -m pytest -q          # tests
uvicorn main:app --reload    # http://127.0.0.1:8000/healthz
```

Or with Docker:

```bash
docker build -t demo-api app
docker run --rm -p 8000:8000 demo-api
curl localhost:8000/api/info
```

## Deploy it to AWS

> This creates real, billable AWS resources (~$190/month if left
> running). Deploy it to learn or demo, then destroy it (below).

Prerequisites: AWS account, Terraform ≥ 1.6, AWS CLI, kubectl, Helm, and
the [AWS Load Balancer Controller](https://kubernetes-sigs.github.io/aws-load-balancer-controller/)
plus metrics-server installed in the cluster (for the ALB Ingress and HPA).

```bash
# 1. Provision infrastructure
cd terraform
cp terraform.tfvars.example terraform.tfvars   # set github_repository
terraform init
terraform plan
terraform apply

# 2. Point kubectl at the cluster (command is also a Terraform output)
aws eks update-kubeconfig --name demo-api --region us-east-1
kubectl create namespace demo

# 3. Build and push the image
aws ecr get-login-password --region us-east-1 \
  | docker login --username AWS --password-stdin <account-id>.dkr.ecr.us-east-1.amazonaws.com
docker buildx build --platform linux/amd64,linux/arm64 \
  -t "$(terraform output -raw ecr_repository_url):v0.1.0" --push ../app

# 4. Deploy with Helm
helm upgrade --install demo ../helm/demo-app \
  --namespace demo \
  --set image.repository="$(terraform output -raw ecr_repository_url)" \
  --set image.tag=v0.1.0 \
  --set serviceAccount.roleArn="$(terraform output -raw app_irsa_role_arn)" \
  --wait

kubectl -n demo get pods,svc,ingress,hpa
```

After that, CI/CD takes over: set the repository variables listed at the
top of `.github/workflows/ci-cd.yml` from the Terraform outputs, and
every merge to `main` tests, builds, pushes and deploys automatically.

### Roll back

```bash
helm -n demo history demo     # see revisions
helm -n demo rollback demo    # back to the previous revision
```

CI also rolls back automatically if a deploy fails verification.

### Destroy it (stop paying)

```bash
# Delete the Ingress first so the ALB is removed cleanly
helm -n demo uninstall demo
cd terraform && terraform destroy
```

Then confirm in the AWS console that the ALB, NAT gateway and EBS volumes
are gone — those are the items that quietly keep billing.

## Repository layout

```text
app/                  FastAPI service, tests, Dockerfile
helm/demo-app/        Helm chart (deployment, service, ingress, HPA, ...)
terraform/            VPC, EKS, ECR, IAM (IRSA + GitHub OIDC)
.github/workflows/    CI/CD pipeline
```

## What I would do next for a real client

1. **TLS + custom domain** via ACM and Route 53, HTTP→HTTPS redirect.
2. **Staging environment** with the same chart and smaller values, plus
   promotion by image tag — build once, promote the same artefact.
3. **Observability:** Prometheus/Grafana or CloudWatch Container Insights,
   log aggregation, alerting on error rate and saturation, SLO dashboards.
4. **Secrets management** with External Secrets Operator + AWS Secrets
   Manager, and image signing/vulnerability gates in CI.
5. **Node autoscaling** with Karpenter (including Spot where safe) and a
   PodDisruptionBudget, so scaling and node churn never take the app down.
6. **Cost guardrails:** AWS Budgets with alerts, cost allocation tags
   enforced by policy, and a monthly cost review — the same discipline as
   my fixed-price AWS cost audit.
7. **Progressive delivery** (Argo Rollouts / canary) once traffic justifies
   it, and backups/DR runbooks for anything stateful.

---

*Built by Tom — DevOps / platform engineer, Bengaluru. I help startups
ship to production on AWS safely and stop overpaying for it: AWS cost
audits, EKS + CI/CD launches, and fractional platform engineering.*


## Templates

Production-ready kits based on this platform, available on Gumroad:

- [EKS Launch Kit](https://dharagha.gumroad.com/l/bmnrzq) — $39
- [GitHub Actions to EKS Deploy Kit](https://dharagha.gumroad.com/l/nrowow) — $39
- [AWS Cost Audit Kit](https://dharagha.gumroad.com/l/vtefyd) — $29
- [EKS Upgrade Runbook Kit](https://dharagha.gumroad.com/l/rnwmwa) — $29
- [Kubernetes Production Readiness Kit](https://dharagha.gumroad.com/l/ytmsms) — $29
