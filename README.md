# OPA Gatekeeper on EKS — Policy-as-Code for Kubernetes

Enforces organizational policies on Kubernetes resources using Open Policy Agent
(OPA) Gatekeeper. Prevents non-compliant workloads from being admitted to the
cluster at deploy time.

---

## Table of Contents

- [Overview](#overview)
- [Architecture](#architecture)
- [What You Will Learn](#what-you-will-learn)
- [Prerequisites](#prerequisites)
- [Quick Start](#quick-start)
- [Project Structure](#project-structure)
- [How Gatekeeper Works](#how-gatekeeper-works)
- [Policies Included](#policies-included)
- [Writing Custom Policies](#writing-custom-policies)
- [Dry Run and Audit](#dry-run-and-audit)
- [Cost Estimate](#cost-estimate)
- [Destroy Everything](#destroy-everything)
- [Troubleshooting](#troubleshooting)
- [References](#references)

---

## Overview

OPA Gatekeeper is a Kubernetes admission controller that evaluates every resource
creation/update request against a set of policies (constraints). If a resource
violates a policy, Gatekeeper rejects the API request before it reaches etcd.

This project demonstrates:

- Deploying Gatekeeper on EKS via Helm
- Writing ConstraintTemplates (policy logic in Rego)
- Creating Constraints (applying policies to specific resources)
- Audit mode (report violations without blocking)
- Enforce mode (block non-compliant resources)
- Common enterprise policies: no privileged containers, resource limits required,
  approved registries only, labels required, no latest tag

---

## Architecture

```
kubectl apply / ArgoCD sync / CI deploy
        |
        v
Kubernetes API Server
        |
        v
Admission Webhook (Gatekeeper)
        |
  +-----+------+
  |            |
PASS         DENY
  |            |
  v            v
Resource     Error returned
stored in    to the user:
etcd         "Policy violation: ..."
```

Gatekeeper runs as a ValidatingAdmissionWebhook. Every CREATE and UPDATE request
passes through it before being persisted.

---

## What You Will Learn

- Admission controllers and how they intercept K8s API requests
- Policy-as-code philosophy (policies in Git, versioned, reviewed)
- Rego language basics (OPA's policy language)
- ConstraintTemplate (reusable policy logic)
- Constraint (where and how the policy is applied)
- Audit mode vs enforce mode
- Mutation policies (modify resources to comply)
- Integrating policy checks into CI pipelines

---

## Prerequisites

- **terraform-aws-foundation** applied (EKS running)
- kubectl configured
- Helm 3.14+

---

## Quick Start

```bash
cd opa-gatekeeper-eks

# Deploy Gatekeeper
bash scripts/deploy.sh

# Apply sample policies
kubectl apply -f policies/templates/
kubectl apply -f policies/constraints/

# Test: try deploying a privileged container (should be rejected)
kubectl apply -f tests/privileged-pod.yaml
# Expected: Error — admission webhook denied the request
```

---

## Project Structure

```
opa-gatekeeper-eks/
├── terraform/
│   ├── main.tf
│   ├── variables.tf
│   ├── outputs.tf
│   ├── providers.tf
│   ├── versions.tf
│   └── values/
│       └── gatekeeper.yaml
├── policies/
│   ├── templates/                    # ConstraintTemplates (Rego logic)
│   │   ├── k8s-required-labels.yaml
│   │   ├── k8s-container-limits.yaml
│   │   ├── k8s-allowed-repos.yaml
│   │   ├── k8s-block-privileged.yaml
│   │   ├── k8s-block-latest-tag.yaml
│   │   └── k8s-required-probes.yaml
│   └── constraints/                  # Constraints (policy application)
│       ├── require-labels.yaml
│       ├── require-limits.yaml
│       ├── allowed-repos.yaml
│       ├── block-privileged.yaml
│       ├── block-latest-tag.yaml
│       └── require-probes.yaml
├── tests/
│   ├── privileged-pod.yaml           # Should be REJECTED
│   ├── no-limits-pod.yaml            # Should be REJECTED
│   ├── latest-tag-pod.yaml           # Should be REJECTED
│   └── compliant-pod.yaml            # Should be ACCEPTED
├── scripts/
│   ├── deploy.sh
│   ├── audit.sh                      # Check existing violations
│   └── destroy.sh
├── .gitignore
└── README.md
```

---

## How Gatekeeper Works

### Step 1: ConstraintTemplate

Defines the policy logic in Rego. Reusable across multiple constraints.

```yaml
apiVersion: templates.gatekeeper.sh/v1
kind: ConstraintTemplate
metadata:
  name: k8sblockprivileged
spec:
  crd:
    spec:
      names:
        kind: K8sBlockPrivileged
  targets:
    - target: admission.k8s.gatekeeper.sh
      rego: |
        package k8sblockprivileged
        violation[{"msg": msg}] {
          container := input.review.object.spec.containers[_]
          container.securityContext.privileged == true
          msg := sprintf("Privileged container not allowed: %v", [container.name])
        }
```

### Step 2: Constraint

Applies the template to specific resources, namespaces, or labels.

```yaml
apiVersion: constraints.gatekeeper.sh/v1beta1
kind: K8sBlockPrivileged
metadata:
  name: block-privileged-containers
spec:
  enforcementAction: deny    # or "dryrun" for audit-only
  match:
    kinds:
      - apiGroups: [""]
        kinds: ["Pod"]
      - apiGroups: ["apps"]
        kinds: ["Deployment", "StatefulSet", "DaemonSet"]
    excludedNamespaces:
      - kube-system
      - gatekeeper-system
```

### Step 3: Violation

When someone tries to deploy a privileged pod:

```
$ kubectl apply -f privileged-pod.yaml
Error from server (Forbidden): admission webhook "validation.gatekeeper.sh" denied the request:
[block-privileged-containers] Privileged container not allowed: nginx
```

---

## Policies Included

| Policy | What It Blocks |
|--------|---------------|
| Required Labels | Deployments without `app.kubernetes.io/name` and `environment` labels |
| Container Limits | Pods without CPU/memory requests and limits |
| Allowed Repos | Images from registries other than your ECR and approved public repos |
| Block Privileged | Containers running in privileged mode |
| Block Latest Tag | Images using `:latest` tag (non-deterministic) |
| Required Probes | Deployments without liveness and readiness probes |

---

## Dry Run and Audit

Start in **dryrun** mode to discover existing violations without breaking anything:

```yaml
spec:
  enforcementAction: dryrun   # Log violations but do not block
```

Check violations:
```bash
kubectl get constraints -o yaml | grep -A5 "totalViolations"

# Or use the audit script:
bash scripts/audit.sh
```

Once satisfied, switch to **deny** mode to enforce.

---

## Cost Estimate

| Resource | Cost |
|----------|------|
| Gatekeeper pods (controller + audit) | $0 (runs on existing nodes) |

Total additional: $0.

---

## Destroy Everything

```bash
bash scripts/destroy.sh
```

---

## Troubleshooting

| Issue | Cause | Fix |
|-------|-------|-----|
| All deployments rejected | Constraint matches system namespaces | Add kube-system to excludedNamespaces |
| ConstraintTemplate not syncing | Rego syntax error | `kubectl describe constrainttemplate <name>` |
| Gatekeeper webhook timeout | Pods not ready | Check gatekeeper-controller pod logs |
| Audit shows 0 violations | Constraint in dryrun but totalViolations not populated | Wait for audit cycle (every 60s) |
| ArgoCD cannot sync | Gatekeeper blocks the resource | Fix the resource or add ArgoCD namespace to exclusions |

---

## References

- [OPA Gatekeeper Documentation](https://open-policy-agent.github.io/gatekeeper/)
- [Gatekeeper Policy Library](https://open-policy-agent.github.io/gatekeeper-library/)
- [Rego Language Reference](https://www.openpolicyagent.org/docs/latest/policy-language/)
- [Gatekeeper Helm Chart](https://github.com/open-policy-agent/gatekeeper/tree/master/charts/gatekeeper)
