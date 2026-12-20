# Homelab

My portfolio runs on three small computers at home. This repository describes how they work together, from the operating system on each machine to the page you see at [joeriberman.nl](https://joeriberman.nl).

![A cutaway brick home with three mini PCs connected to a visitor’s laptop through the internet](docs/images/home.webp)

[Inside the cluster](#inside-the-cluster) · [Architecture](#architecture) · [Configuration](#configuration) · [Setup](SETUP.md) · [Operations](cheatsheet.md)

## From a change to a page view

I publish a new version of the site by changing the image reference in [one file](apps/workloads/portfolio/values.yaml). Argo CD checks Git for changes and asks Kubernetes to roll out the update. The site is configured to run two copies, so Kubernetes can replace one while the other serves visitors.

When you visit the site, my router sends the encrypted connection to a gateway. The gateway reads the requested hostname and sends the request to the right service. The service picks a ready copy of the site. You use the same address even when the code moves to a different machine.

![Two paths to the portfolio. Git changes go through Argo CD and Kubernetes. Visitors reach the running site through the router, Envoy Gateway and a Service.](docs/images/portfolio.svg)

## Inside the cluster

<img src="docs/images/nodes.webp" width="680" alt="Illustration of three mini PCs connected to the same home network">

One machine coordinates the work. Two workers run applications. All three contribute storage. The illustration shows their roles on a shared network. Hardware shapes and cabling are illustrative.

| Machine | Role | Node address |
| --- | --- | --- |
| `k8s-controlplane-1` | Runs the Kubernetes API and stores cluster state in etcd | `10.0.0.10` |
| `k8s-worker-1` | Runs workloads including monitoring | `10.0.0.20` |
| `k8s-worker-2` | Provides GPU acceleration and a local disk for workloads that need them | `10.0.0.30` |

### What happens if a machine fails?

If a worker stops, a healthy control plane can schedule replacement copies on another suitable node. A workload tied to a local disk or GPU may have to wait for that machine to return. If the single control plane stops, running containers can keep serving traffic, but Kubernetes cannot schedule replacements until the control plane recovers.

Longhorn keeps two copies of data for standard replicated volumes. Some monitoring volumes use one copy to reduce disk writes. Replication helps with disk failures, but deleting a file affects every replica. Recovery from accidental deletion needs a separate backup.

## Architecture

The platform runs Kubernetes on [Talos Linux](talos/patches/). Git holds the desired configuration. Each link below leads to the code for that part of the system.

| Layer | Implementation |
| --- | --- |
| Deployment | [Argo CD](apps/core/argocd/) watches `main`. [ApplicationSets](apps/app-of-apps/) discover Helm charts, reconcile drift and prune removed resources. |
| Networking | [Cilium](apps/networking/cilium/) handles Service routing in place of kube-proxy, allocates load balancer addresses and announces them on the LAN. |
| Web traffic | [Envoy Gateway](apps/platform/envoy-gateway/) routes HTTPS using Gateway API. [cert-manager](apps/platform/cert-manager/) renews certificates using Cloudflare DNS-01. |
| Access | [Kyverno](apps/platform/kyverno/) applies forward authentication to labelled routes. [Authentik](apps/platform/authentik/) handles sign-in. The [portfolio](apps/workloads/portfolio/) allows public access. |
| Credentials | [Vault](apps/platform/vault/) stores runtime values. [Vault Secrets Operator](apps/platform/vault-secret-sync/) syncs them into Kubernetes. [Sealed Secrets](apps/platform/sealed-secrets/) protects bootstrap credentials in Git. |
| Storage | [Longhorn](apps/platform/longhorn/) manages persistent volumes across nodes. |
| Monitoring | [Prometheus, Grafana and Alertmanager](apps/platform/observability/) collect metrics, display dashboards and route alerts. |
| Maintenance | [Tuppr](apps/platform/tuppr/values.yaml) targets the first worker for Talos upgrades. Its Kubernetes upgrade plan is disabled. |

## Configuration

<details>
<summary>Network addresses and traffic routing</summary>

| Network | Range |
| --- | --- |
| Nodes | `10.0.0.0/16` |
| Pods | `10.244.0.0/16` |
| Services | `10.96.0.0/12` |
| Load balancers | `10.0.0.240/28` (addresses .241 through .254) |

The router forwards TCP 443 to Envoy at `10.0.0.242`. Talos sets `cluster.proxy.disabled: true`. Keep kube-proxy disabled while Cilium provides full replacement.

</details>

<details>
<summary>Route protection and secrets</summary>

The `authentik-forward-auth: "true"` label triggers a fail-closed Envoy `SecurityPolicy`. The proxy outpost needs a separate route for `/outpost.goauthentik.io` to complete sign-in. Each protected hostname gets its own provider and application. Google is an identity source for Authentik.

Vault uses integrated Raft storage and KV v2. Keep kubeconfig, Talos credentials, generated machine configurations and plaintext Secrets out of Git. Only the Authentik namespace receives its Google OAuth client secret.

</details>

<details>
<summary>Repository layout and version checks</summary>

- [Talos patches](talos/patches/) configure the nodes during bootstrap.
- [Core](apps/core/) manages Argo CD itself.
- [Networking](apps/networking/) configures the cluster network.
- [Platform](apps/platform/) holds shared infrastructure charts.
- [Workloads](apps/workloads/) contains the portfolio chart.

Each directory selected by an ApplicationSet must be a valid Helm chart. Upgrade targets can differ from installed versions during a rollout. Check `kubectl get nodes -o wide` for node OS and kubelet versions and `kubectl version` for the API server version.

</details>

[Build the cluster](SETUP.md) · [Maintenance and recovery](SETUP.md#operations) · [Command reference](cheatsheet.md)
