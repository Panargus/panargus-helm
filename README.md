# Panargus Helm chart

Run [Panargus](https://www.panargus.dev) - an observability and evaluation store for AI agents - on
Kubernetes.

The chart deploys one thing: the Panargus server. It serves the HTTP API, the Console and the MCP
endpoint by itself, so nothing else is required.

## Install

```sh
helm repo add panargus https://panargus.github.io/panargus-helm
helm repo update

helm install panargus panargus/panargus --namespace panargus --create-namespace
```

On a laptop, CI, or any node without a couple of hundred gigabytes to spare, shrink the write-ahead log first - see
[Storage](#storage), which is the one setting worth reading before you install:

```sh
helm install panargus panargus/panargus --namespace panargus --create-namespace \
  --set storage.size=8Gi --set wal.segmentSize=16Mi
```

## Connect

The chart creates an admin user on first install and locks the server's passwordless `default`
account, so the generated password is the only way in:

```sh
kubectl -n panargus get secret panargus-auth \
  -o jsonpath='{.data.admin-password}' | base64 -d; echo

kubectl -n panargus port-forward svc/panargus 8123:8123
```

The Console is then at <http://localhost:8123/console>.

**The two surfaces take different credentials.** Basic auth for SQL, a bearer token for the REST and
MCP endpoints - each rejects the other's form:

```sh
curl -u admin:<password> "http://localhost:8123/?query=SELECT%20version()"
curl -H "Authorization: Bearer admin:<password>" http://localhost:8123/v1/project
```

## Storage

A fresh server **preallocates its write-ahead log** before a single row is written. With the default
2 GiB segments that is tens of gigabytes, reserved past end-of-file where `du` cannot see it. An
undersized volume makes the server exit immediately with `Available space: 0.00 B`, which reads like
a broken image rather than a sizing mistake.

So either give it room, or shrink the segments:

| Setting | For | Volume needed |
|---|---|---|
| default | real storage, production throughput | `storage.size: 200Gi` |
| `wal.segmentSize: 16Mi` | laptops, CI, small nodes | ~4-8 GiB |

The chart refuses to install a combination that cannot work, rather than letting the pod crash-loop
and leaving you to work out why.

## Ingest keys

`observe.apiKeyMode` defaults to **`enforced`**, which is what makes issued `pk-…`/`sk-…` keys
authenticate. The server's own default is `open`, where such a key is read as a username and every
SDK ingest fails with `Authentication failed` - almost never what you want for a deployment whose
purpose is receiving traces. Change it only if you know you need the other behaviour.

Create a project and a key with
[the operate guide](https://www.panargus.dev/docs/operate.md), then point your agent at the server
with [the integrate guide](https://www.panargus.dev/docs/integrate.md).

## Values worth knowing

| Key | Default | Notes |
|---|---|---|
| `image.tag` | chart `appVersion` | The image is public; no pull secret needed. Pin it. |
| `storage.size` | `200Gi` | See [Storage](#storage). |
| `storage.retain` | `true` | Volume survives `helm uninstall`. It holds your traces. |
| `wal.segmentSize` | `""` (2 GiB) | Set `16Mi` for small disks. |
| `auth.adminPassword` | generated | Kept across upgrades; set to supply your own. |
| `auth.existingSecret` | `""` | Use your own Secret, with an `admin-password` key. |
| `observe.apiKeyMode` | `enforced` | See [Ingest keys](#ingest-keys). |
| `ingress.enabled` | `false` | Exposes the HTTP port only. |
| `replicaCount` | `1` | See [Replication](#replication). |

## Replication

This chart runs a **single server**. Panargus replicates through its own Raft groups, which needs
stable peer identity and deterministic node ids - raising `replicaCount` would give you N independent
servers sharing nothing, which is never useful. A replicated mode is the next release; until then,
[the cluster guide](https://www.panargus.dev/docs/cluster.md) covers multi-node formation on bare
metal.

## Uninstall

```sh
helm uninstall panargus -n panargus
```

The volume and the auth Secret are deliberately kept, so a reinstall finds its data and the
credential it was created with. To discard the data as well:

```sh
kubectl -n panargus delete pvc -l app.kubernetes.io/instance=panargus
kubectl -n panargus delete secret panargus-auth
```

## Documentation

Everything else lives at [panargus.dev](https://www.panargus.dev), written to be executed - by you or
by an agent:

- [Operate](https://www.panargus.dev/docs/operate.md) - users, projects, ingest keys
- [Integrate](https://www.panargus.dev/docs/integrate.md) - OpenTelemetry, Braintrust, Langfuse
- [Analyze](https://www.panargus.dev/docs/analyze.md) - ask an agent about your traces over MCP

## License

[Apache License 2.0](LICENSE).
