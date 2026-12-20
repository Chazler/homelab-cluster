# Homelab

![Three mini PCs beside a window overlooking a Dutch canal on a rainy night](docs/images/homelab.webp)

I run a Kubernetes cluster on three mini PCs at home. This repo contains the cluster configuration and the code that deploys [my portfolio](https://joeriberman.nl).

## How it works

One machine manages the cluster. The other two run applications. All three provide storage.

When I change the configuration on `main`, Argo CD applies it to the cluster. When someone visits the site, Envoy Gateway sends their request to one of two copies of the site.

![Deployment from GitHub through Argo CD and Kubernetes, and web traffic from a browser through the router and Envoy Gateway to the portfolio](docs/images/portfolio.svg)

## Stack

| Component | What it does |
| --- | --- |
| [Talos Linux](talos/patches/) | Runs on all three machines |
| [Argo CD](apps/core/argocd/) | Keeps the cluster in sync with Git |
| [Cilium](apps/networking/cilium/) and [Envoy Gateway](apps/platform/envoy-gateway/) | Handle networking and web traffic |
| [cert-manager](apps/platform/cert-manager/) | Renews TLS certificates |
| [Authentik](apps/platform/authentik/) and [Kyverno](apps/platform/kyverno/) | Handle sign-in and enforce access rules |
| [Vault](apps/platform/vault/) and [Sealed Secrets](apps/platform/sealed-secrets/) | Manage credentials |
| [Longhorn](apps/platform/longhorn/) | Stores data across nodes |
| [Prometheus, Grafana and Alertmanager](apps/platform/observability/) | Collect metrics, show dashboards and send alerts |

<details>
<summary>Nodes and networking</summary>

| Node | Role | Address |
| --- | --- | --- |
| `k8s-controlplane-1` | Kubernetes API and etcd | `10.0.0.10` |
| `k8s-worker-1` | Applications and monitoring | `10.0.0.20` |
| `k8s-worker-2` | Applications, GPU and local storage | `10.0.0.30` |

The router forwards TCP 443 to Envoy Gateway at `10.0.0.242`. Cilium replaces kube-proxy.

| Network | CIDR |
| --- | --- |
| Nodes | `10.0.0.0/16` |
| Pods | `10.244.0.0/16` |
| Services | `10.96.0.0/12` |
| Load balancers | `10.0.0.240/28` |

</details>

<details>
<summary>What happens if a node fails?</summary>

Kubernetes can restart workloads on another worker if it has the resources they need. Workloads tied to a local disk or GPU may have to wait for that worker to recover.

There’s only one control plane. If it goes down, running containers can keep serving traffic, but Kubernetes can’t schedule replacements.

Longhorn normally keeps two copies of each volume. Some monitoring volumes have only one. Backups are still needed to recover deleted data.

</details>

## Documentation

[Setup and recovery](SETUP.md) · [Command reference](cheatsheet.md) · [Portfolio configuration](apps/workloads/portfolio/values.yaml)
