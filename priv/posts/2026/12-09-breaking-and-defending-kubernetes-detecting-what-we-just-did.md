%{
  title: "Breaking and Defending Kubernetes: Detecting What We Just Did",
  author: "Gabriel Garrido",
  description: "The second article in the security series. We leave the attacks from article one in place and switch sides: turn on API server audit logging, deploy Falco with the modern eBPF probe, ship both to Loki, and replay every attack to see which ones we can actually detect and which slip by quietly...",
  tags: ~w(kubernetes security falco audit-logs observability),
  published: true,
  image: "cybersecurity.webp",
  sponsored: false,
  video: "",
  lang: "en"
}
---

##### **Introduction**
This is the second article in the "Breaking and Defending Kubernetes" series. In the
[first one](/blog/breaking-and-defending-kubernetes-attacking-your-own-cluster) we attacked a
throwaway k3d cluster the way someone would after compromising a single pod: we enumerated a service
account token, abused `pods/exec` to steal a more privileged token and read a secret in another
namespace, and launched a privileged pod to read every token off the node. Then we fixed each path.

<br />

Fixing the holes is the goal, but fixes fail, new holes open, and some attacks do not depend on a
misconfiguration at all. So the question for this article is the one every defender eventually asks:
if an attacker did all of that right now, would I know? We are going to make the exact same attacks
leave evidence, and then build the alerts that turn that evidence into a page.

<br />

Detection in Kubernetes happens at two layers, and you need both. The **control plane** sees every
request to the API server, so audit logging catches anything that goes through the API: who created
that privileged pod, who read that secret, who exec'd into that pod. The **runtime** sees what happens
inside the containers and on the node, so a tool like Falco catches the shell that spawned and the
token file that was read, even when no API call was involved. Neither layer sees the other's world.
An attacker will use whichever one you are not watching.

<br />

This article builds directly on the lab from article one, so if you have not read it, start there. The
[SRE Observability](/blog/sre-observability-deep-dive-traces-logs-and-metrics) article is the deep dive
on the Loki and Grafana stack we ship to here, and [SRE Security as Code](/blog/sre-security-as-code)
covers Falco and audit policy as part of a broader policy-as-code setup.

<br />

Let's get into it.

<br />

##### **Rebuilding the lab with audit logging on**
Audit logging is not on by default, and you cannot turn it on after the fact without restarting the
API server, so we bake it in at cluster creation. The API server needs two things: an **audit policy**
that says what to log and at what detail, and a path to write the log to.

<br />

The policy is the important part. Log too much and you drown in noise and leak secret values into your
logs; log too little and you miss the attack. Here is a policy aimed squarely at the attacks from
article one: secret access at `Metadata` level (so we record who read a secret, never the secret
itself), `pods/exec` and pod creation at `RequestResponse`, RBAC changes, and the self-review
enumeration, with everything else dropped.

<br />

```yaml
# audit-policy.yaml
apiVersion: audit.k8s.io/v1
kind: Policy
omitStages:
  - RequestReceived
rules:
  # Secret reads: metadata only. We want who/when, never the secret value.
  - level: Metadata
    verbs: ["get", "list"]
    resources:
      - group: ""
        resources: ["secrets"]
  # exec / attach into pods: full request + response
  - level: RequestResponse
    resources:
      - group: ""
        resources: ["pods/exec", "pods/attach"]
  # pod creation: full object, so we can see privileged/hostPID/hostPath
  - level: RequestResponse
    verbs: ["create"]
    resources:
      - group: ""
        resources: ["pods"]
  # RBAC changes
  - level: RequestResponse
    resources:
      - group: "rbac.authorization.k8s.io"
        resources: ["roles", "rolebindings", "clusterroles", "clusterrolebindings"]
  # the self-review enumeration an attacker runs first (kubectl auth can-i)
  - level: Metadata
    verbs: ["create"]
    resources:
      - group: "authorization.k8s.io"
        resources: ["selfsubjectrulesreviews", "selfsubjectaccessreviews"]
  # everything else: drop it
  - level: None
```

<br />

Now create the cluster. k3s runs the API server for us, so we pass the audit flags through k3d's
`--k3s-arg`, and mount the policy file into the server node. These flags were run against k3d v5.8.3
(k3s v1.31.5):

<br />

```bash
export KUBECONFIG=~/bdk-lab/kubeconfig
~/bdk-lab/bin/k3d cluster create bdk-lab \
  --servers 1 --agents 0 --no-lb \
  --k3s-arg "--disable=traefik@server:0" \
  --volume "$HOME/bdk-lab/audit-policy.yaml:/var/lib/rancher/k3s/server/audit-policy.yaml@server:0" \
  --k3s-arg "--kube-apiserver-arg=audit-policy-file=/var/lib/rancher/k3s/server/audit-policy.yaml@server:0" \
  --k3s-arg "--kube-apiserver-arg=audit-log-path=/var/log/kubernetes/audit/audit.log@server:0" \
  --k3s-arg "--kube-apiserver-arg=audit-log-maxage=1@server:0" \
  --kubeconfig-update-default=false \
  --kubeconfig-switch-context=false
~/bdk-lab/bin/k3d kubeconfig get bdk-lab > ~/bdk-lab/kubeconfig
```

<br />

Re-apply the same `shop`/`payments` workloads, service accounts and the over-privileged deployer from
article one (the manifests are unchanged), and confirm the audit log is being written. In k3d the API
server runs inside the server container, so we read the log straight from there:

<br />

```bash
kubectl apply -f 01-lab-setup.yaml
kubectl apply -f 02-deployer.yaml
docker exec k3d-bdk-lab-server-0 wc -l /var/log/kubernetes/audit/audit.log
```

<br />

```plaintext
339 /var/log/kubernetes/audit/audit.log
```

<br />

The API server is already recording. Now let's attack it and watch the evidence appear.

<br />

##### **Reading the evidence: one attack, one audit entry**
We replay the attacks from article one. Each one leaves a specific, queryable record. The audit log is
one JSON object per line, so we can pull the fields that matter with `jq`.

<br />

**The enumeration (Attack 1)**

<br />

The first thing the attacker did was ask the API server what their token could do, via
`SelfSubjectRulesReview`. That call is itself logged:

<br />

```bash
docker exec k3d-bdk-lab-server-0 sh -c \
  'grep selfsubjectrulesreviews /var/log/kubernetes/audit/audit.log | grep serviceaccount:shop:web | tail -1' \
  | jq '{verb, user: .user.username, resource: .objectRef.resource, code: .responseStatus.code}'
```

<br />

```json
{
  "verb": "create",
  "user": "system:serviceaccount:shop:web",
  "resource": "selfsubjectrulesreviews",
  "code": 201
}
```

<br />

A workload asking "what am I allowed to do?" is not normal application behavior. A service account
calling `selfsubjectrulesreviews` is one of the cleanest early-warning signals you can alert on,
because legitimate apps almost never do it. This is reconnaissance, logged.

<br />

**The lateral move (Attack 2, the exec)**

<br />

Next the attacker used `pods/exec` to jump from the `web` pod into the `deployer` pod. Exec is at
`RequestResponse` level in our policy, and here is exactly what landed:

<br />

```bash
docker exec k3d-bdk-lab-server-0 sh -c \
  'grep "\"subresource\":\"exec\"" /var/log/kubernetes/audit/audit.log | grep serviceaccount:shop:web | tail -1' \
  | jq '{verb, user: .user.username, sourceIPs,
         target: "\(.objectRef.namespace)/\(.objectRef.name)",
         subresource: .objectRef.subresource, code: .responseStatus.code}'
```

<br />

```json
{
  "verb": "create",
  "user": "system:serviceaccount:shop:web",
  "sourceIPs": ["172.27.0.1"],
  "target": "shop/deployer-bc87d97f-ktc7k",
  "subresource": "exec",
  "code": 101
}
```

<br />

This is the whole lateral move in one record. The `web` service account created an exec session into
the `deployer` pod. The `101` response code is the HTTP protocol upgrade that an exec session uses, so
a `pods/exec` create with code `101` is an interactive session, not a health probe. A workload identity
exec-ing into another pod is a five-alarm signal: applications do not exec into their neighbours.

<br />

**The secret read (Attack 2, the payoff)**

<br />

With the stolen `deployer` token, the attacker read the Stripe secret in `payments`. Our policy logs
secret access at `Metadata` level, so we get the who and the what, never the value:

<br />

```bash
docker exec k3d-bdk-lab-server-0 sh -c \
  'grep "\"resource\":\"secrets\"" /var/log/kubernetes/audit/audit.log | grep payments | tail -1' \
  | jq '{verb, user: .user.username, secret: "\(.objectRef.namespace)/\(.objectRef.name)", code: .responseStatus.code}'
```

<br />

```json
{
  "verb": "get",
  "user": "system:serviceaccount:shop:deployer",
  "secret": "payments/stripe-key",
  "code": 200
}
```

<br />

Notice the identity: `system:serviceaccount:shop:deployer` read a secret in `payments`. The deployer
only ever deploys to `shop`, so it reading anything in `payments` is anomalous by definition. This is
where audit logs earn their keep: they record the identity that actually made the request, so "an
account reading secrets outside the namespaces it works in" becomes a detectable pattern.

<br />

**The privileged pod (Attack 3)**

<br />

Finally, the attacker launched a privileged, host-mounting pod. Pod creation is logged at
`RequestResponse`, so the full pod spec is in the record, including the dangerous fields:

<br />

```bash
docker exec k3d-bdk-lab-server-0 sh -c \
  'grep debug-tools /var/log/kubernetes/audit/audit.log | grep "\"verb\":\"create\"" | tail -1' \
  | jq '{verb, pod: "\(.objectRef.namespace)/\(.objectRef.name)",
         privileged: .requestObject.spec.containers[0].securityContext.privileged,
         hostPID: .requestObject.spec.hostPID, code: .responseStatus.code}'
```

<br />

```json
{
  "verb": "create",
  "pod": "shop/debug-tools",
  "privileged": true,
  "hostPID": true,
  "code": 201
}
```

<br />

Because the policy captured the full request object, the alert does not have to guess. `privileged:
true` and `hostPID: true` are right there in the audit record at the moment of creation. If you are
enforcing Pod Security Admission (as we did in article one), this pod never gets created and you get a
rejection instead; if you are not, the audit log is the record that it happened.

<br />

##### **Runtime detection with Falco**
The audit log is blind to everything that does not go through the API server. The attacker reading
`/var/run/secrets/.../token` off a mounted filesystem, the shell they spawned inside the container,
the process that read the node's files through a `hostPath` mount, none of that is an API call, so
none of it appears in the audit log. That is the runtime layer, and that is what Falco is for.

<br />

Falco watches system calls at the kernel level and matches them against rules. Install it with Helm
using the modern eBPF probe, which needs no kernel headers and works on a current kernel. This is
Falco chart 9.2.2 (app v0.45.2):

<br />

```yaml
# falco-values.yaml
driver:
  kind: modern_ebpf
collectors:
  kubernetes:
    enabled: true
falco:
  json_output: true
customRules:
  bdk-rules.yaml: |-
    - macro: sa_token_dir
      condition: (fd.name contains "/var/run/secrets/kubernetes.io/serviceaccount")

    - rule: Read ServiceAccount Token
      desc: A process read a mounted Kubernetes service account token
      condition: >
        open_read and container and sa_token_dir
        and fd.name endswith "/token"
      output: >
        SA token read (user=%user.name command=%proc.cmdline
        file=%fd.name container=%container.name image=%container.image.repository)
      priority: WARNING
      tags: [k8s, secrets]

    - rule: Shell In Container
      desc: A shell was spawned inside a container
      condition: >
        spawned_process and container
        and proc.name in (sh, bash, ash, zsh)
      output: >
        Shell in container (user=%user.name shell=%proc.name parent=%proc.pname
        command=%proc.cmdline container=%container.name image=%container.image.repository)
      priority: NOTICE
      tags: [shell, container]
```

<br />

```bash
helm repo add falcosecurity https://falcosecurity.github.io/charts
helm repo update
helm install falco falcosecurity/falco \
  --namespace falco --create-namespace \
  --version 9.2.2 -f falco-values.yaml
kubectl -n falco get pods
```

<br />

```plaintext
NAME                                       READY   STATUS    RESTARTS   AGE
falco-k8s-metacollector-5fc8d5457c-6r7mn   1/1     Running   0          41s
falco-kj5rx                                2/2     Running   0          41s
```

<br />

Now replay the lateral move: exec into the deployer pod and read its token. Falco sees both the shell
and the token read, and emits JSON on stdout:

<br />

```bash
kubectl -n falco logs -l app.kubernetes.io/name=falco -c falco --tail=400 \
  | grep -o '"rule":"[^"]*"' | sort | uniq -c | sort -rn
```

<br />

```plaintext
      5 "rule":"Shell In Container"
      3 "rule":"Read sensitive file untrusted"
      1 "rule":"Read ServiceAccount Token"
```

<br />

Our custom `Read ServiceAccount Token` rule fired. Pull the detail:

<br />

```bash
kubectl -n falco logs -l app.kubernetes.io/name=falco -c falco --tail=400 \
  | grep '"rule":"Read ServiceAccount Token"' | tail -1 \
  | jq '{rule, priority, container: .output_fields["container.name"],
         cmd: .output_fields["proc.cmdline"], file: .output_fields["fd.name"]}'
```

<br />

```json
{
  "rule": "Read ServiceAccount Token",
  "priority": "Warning",
  "container": "deployer",
  "cmd": "cat /var/run/secrets/kubernetes.io/serviceaccount/token",
  "file": "/var/run/secrets/kubernetes.io/serviceaccount/token"
}
```

<br />

There is the token theft the audit log could never see: a process in the `deployer` container reading
the mounted token file, with the exact command. The `Shell In Container` rule caught the `sh -c` the
attacker ran to do it. The API server logged the exec session upgrade; Falco logged what the attacker
actually did once inside. Two halves of the same story.

<br />

##### **The gap nobody mentions: what each layer misses**
Here is the honest part, and it is the most important thing in this article. Run the privileged pod
from Attack 3 again, and check Falco:

<br />

```bash
kubectl -n falco logs -l app.kubernetes.io/name=falco -c falco --tail=400 \
  | grep -io '"rule":"[^"]*privileg[^"]*"' | sort | uniq -c
```

<br />

```plaintext
(no output)
```

<br />

Falco's default rule set did not flag the privileged container launch. Depending on your Falco version
and which rule feeds you have loaded, the "Launch Privileged Container" rule is often not enabled by
default. If you assumed Falco catches privileged pods, you assumed wrong, and that is exactly the kind
of gap an attacker lives in.

<br />

But look back at the previous section: the **audit log caught it cleanly**, with `privileged: true`
right in the record, at creation time, before the container ever ran. This is the whole point of
running both layers:

<br />

> * **Privileged pod launch**: caught by the **audit log** (and prevented outright by Pod Security Admission). Falco default rules may miss it.
> * **Reading a mounted token, spawning a shell, reading node files through a host mount**: caught by **Falco**. The audit log never sees these, because they are not API calls.
> * **Exec into a pod, reading a secret via the API, RBAC changes, reconnaissance**: caught by the **audit log**. Falco sees the resulting shell but not the API intent.

<br />

A real attacker probes for the layer you forgot. If you only run Falco, the privileged pod and the
secret read slip by. If you only run audit logging, the token read and the on-node activity slip by.
Defense in depth here is not a slogan, it is the literal sum of two logs.

<br />

##### **Shipping it to Loki**
Logs sitting in a container or on a node are evidence nobody is looking at. To alert on them, they
need to go somewhere queryable. We will ship Falco's alerts to Loki, the same stack from the
[observability article](/blog/sre-observability-deep-dive-traces-logs-and-metrics).

<br />

Falco ships events through **falcosidekick**, which has a native Loki output. Enable it in the same
values file and point it at Loki (we deployed a single-binary Loki in an `observability` namespace):

<br />

```yaml
# falco-values.yaml (added)
falcosidekick:
  enabled: true
  config:
    loki:
      hostport: "http://loki.observability.svc.cluster.local:3100"
      minimumpriority: "notice"
```

<br />

```bash
helm upgrade falco falcosecurity/falco --namespace falco --version 9.2.2 -f falco-values.yaml
kubectl -n falco logs -l app.kubernetes.io/name=falcosidekick --tail=5 | grep Loki
```

<br />

```plaintext
2026/12/07 13:18:37 [INFO]  : Loki - POST OK (204)
2026/12/07 13:18:37 [INFO]  : Loki - POST OK (204)
```

<br />

`POST OK (204)` means the alerts are landing in Loki. Now query them. falcosidekick turns Falco fields
into Loki labels: `rule`, `priority`, `source`, `k8s_ns_name`, `k8s_pod_name`. One gotcha worth
knowing: the `source` label is the Falco event source, which is `syscall`, not `falco`. Trigger the
token read again and query:

<br />

```bash
# LogQL: all syscall-source alerts, filtered to the token-read rule
curl -s 'http://loki.observability.svc.cluster.local:3100/loki/api/v1/query_range' -G \
  --data-urlencode 'query={source="syscall"} | json | rule=`Read ServiceAccount Token`' \
  --data-urlencode "start=$(( $(date +%s) - 3600 ))000000000" \
  --data-urlencode "end=$(date +%s)000000000" \
  | jq '.data.result[0].stream | {priority, rule, k8s_ns_name, k8s_pod_name}'
```

<br />

```json
{
  "priority": "Warning",
  "rule": "Read ServiceAccount Token",
  "k8s_ns_name": "shop",
  "k8s_pod_name": "deployer-bc87d97f-ktc7k"
}
```

<br />

The alert is in Loki, labelled by rule, priority and the pod it came from, ready to query and graph.
For the audit log, you ship it the same way you ship any log file: run a log agent (Promtail or Grafana
Alloy) as a DaemonSet with the audit log path mounted, parse each line as JSON, and promote
`user.username`, `verb`, `objectRef.resource` and `responseStatus.code` to labels. The audit entries
we read with `jq` above are exactly what that agent forwards; the
[observability article](/blog/sre-observability-deep-dive-traces-logs-and-metrics) walks through the
agent setup end to end.

<br />

##### **Alerting in Grafana**
A log in Loki is still passive until something watches it. The last step is a Grafana alert rule that
runs a LogQL query on a schedule and fires when it returns anything. Here is a rule that pages on the
single highest-signal event from this whole series: a workload identity exec-ing into another pod.

<br />

```yaml
# grafana-alert-exec.yaml (provisioned alert rule)
apiVersion: 1
groups:
  - name: k8s-security
    folder: Security
    interval: 1m
    rules:
      - uid: workload-exec-into-pod
        title: Service account exec into a pod
        condition: fired
        data:
          - refId: count
            datasourceUid: loki
            model:
              expr: |
                sum(count_over_time(
                  {source="syscall"} | json
                  | rule = `Shell In Container`
                  | k8s_ns_name =~ `shop|payments` [5m]
                ))
          - refId: fired
            datasourceUid: __expr__
            model:
              type: threshold
              expression: count
              conditions:
                - evaluator: {type: gt, params: [0]}
        annotations:
          summary: "A shell was spawned in a workload pod in a sensitive namespace"
          runbook_url: "https://runbooks.example.com/k8s-exec"
        labels:
          severity: critical
```

<br />

The query counts `Shell In Container` events in the sensitive namespaces over five minutes, and the
rule fires the moment that count goes above zero. For secret-read-from-the-wrong-identity you would
write the same shape of rule against the audit-log stream, matching `verb="get"`,
`resource="secrets"`, and a namespace the identity has no business in. Where the page goes after it
fires, how you route it, and how you avoid waking someone for a false positive, all of that is covered
in the [incident response](/blog/devops-from-zero-to-hero-incident-response) article.

<br />

##### **What this does not catch**
No detection setup is complete, and pretending otherwise is how you get surprised. Being honest about
the gaps is part of the job:

<br />

> * **Read-only API calls logged at `Metadata`.** We log secret `get`/`list` at metadata level, so we know a secret was read but not which keys were used. That is the right trade-off (never log secret values), but it means the audit log cannot tell you what was exfiltrated, only that access happened.
> * **An attacker who avoids a shell.** The `Shell In Container` rule keys on `sh`/`bash`. Malware that execs its own static binary directly, without a shell, needs different rules (Falco's drift-detection and outbound-connection rules help here).
> * **Falco default rules are a starting point, not a finished policy.** We saw the privileged launch slip past them. You have to curate rules for your environment and keep them current, the same way you tune alerts to avoid fatigue.
> * **Log volume and retention.** Audit logs are huge. The policy here is deliberately narrow; a broad policy in production needs real storage planning, or you will be the person who finds out the retention was three days right when you need day four.

<br />

Detection buys you time and truth: time to respond before the attacker finishes, and the truth of what
actually happened afterwards. It does not replace the fixes from article one. It tells you when they
were not enough.

<br />

##### **Try it yourself**
Here is the detective drill: you are handed the audit log after an incident. Find the reconnaissance,
the lateral move, and the secret read, using the same `jq` filters we ran above.

<div id="ch-bdk-audit-hunt" phx-hook="Challenge" phx-update="ignore" data-challenge="bdk-audit-hunt" data-mode="scripted"></div>

<br />

##### **Teardown**
Same as before. This lab now also runs Falco (privileged, by design) and a log stack, so delete the
whole thing when you are done:

<br />

```bash
~/bdk-lab/bin/k3d cluster delete bdk-lab
```

<br />

```plaintext
INFO[0000] Deleting cluster 'bdk-lab'
INFO[0002] Successfully deleted cluster bdk-lab!
```

<br />

##### **Closing notes**
In this article we turned the attacks from article one into evidence. We enabled API server audit
logging with a policy scoped to the things that matter, and pulled the exact record of the
reconnaissance, the `pods/exec` lateral move, the cross-namespace secret read, and the privileged pod
creation. We deployed Falco with the modern eBPF probe and custom rules, and caught the token read and
the shell that the audit log is blind to. We found the real gap, that Falco's defaults miss the
privileged launch the audit log catches, and used it to show why you run both layers. Then we shipped
Falco's alerts to Loki, verified them with a LogQL query, and wrote a Grafana alert rule that pages on
the highest-signal event.

<br />

The two layers are not redundant, they are complementary: the control plane sees intent through the
API, the runtime sees action on the host, and an attack that is invisible to one is usually loud in the
other. Turn on both and most of what we did in article one stops being quiet.

<br />

In the next article we leave the cluster internals and move up the stack to a tool that sits between
your engineers and your infrastructure: Atlantis. We will threat-model who can run a plan and who can
run an apply, how code execution at plan time becomes a foothold, and how to lock it down.

<br />

Hope you found this useful and enjoyed reading it, until next time!

<br />

##### **Errata**
If you spot any error or have any suggestion, please send me a message so it gets fixed.

Also, you can check the source code and changes in the [sources here](https://github.com/kainlite/tr)

<br />

---lang---
%{
  title: "Rompiendo y Defendiendo Kubernetes: Detectando lo que Acabamos de Hacer",
  author: "Gabriel Garrido",
  description: "El segundo articulo de la serie de seguridad. Dejamos los ataques del primer articulo en su lugar y cambiamos de lado: activamos el audit logging del API server, deployamos Falco con el probe de eBPF moderno, enviamos todo a Loki, y reproducimos cada ataque para ver cuales podemos detectar de verdad y cuales se escapan calladitos...",
  tags: ~w(kubernetes security falco audit-logs observability),
  published: true,
  image: "cybersecurity.webp",
  sponsored: false,
  video: "",
  lang: "es"
}
---

##### **Introducción**
Este es el segundo artículo de la serie "Rompiendo y Defendiendo Kubernetes." En el
[primero](/blog/breaking-and-defending-kubernetes-attacking-your-own-cluster) atacamos un cluster
descartable de k3d de la forma en que lo haría alguien después de comprometer un solo pod: enumeramos
un token de service account, abusamos de `pods/exec` para robar un token más privilegiado y leer un
secret en otro namespace, y lanzamos un pod privilegiado para leer todos los tokens del nodo. Después
arreglamos cada camino.

<br />

Tapar los agujeros es el objetivo, pero los arreglos fallan, se abren agujeros nuevos, y algunos
ataques no dependen de una misconfiguración para nada. Así que la pregunta de este artículo es la que
todo defensor termina haciéndose: si un atacante hiciera todo eso ahora mismo, ¿me enteraría? Vamos a
hacer que exactamente los mismos ataques dejen evidencia, y después construir las alertas que
convierten esa evidencia en una paginación.

<br />

La detección en Kubernetes pasa en dos capas, y necesitás ambas. El **control plane** ve cada request
al API server, así que el audit logging atrapa cualquier cosa que pase por la API: quién creó ese pod
privilegiado, quién leyó ese secret, quién hizo exec en ese pod. El **runtime** ve lo que pasa dentro
de los contenedores y en el nodo, así que una herramienta como Falco atrapa la shell que se creó y el
archivo de token que se leyó, incluso cuando no hubo ninguna llamada a la API. Ninguna capa ve el mundo
de la otra. Un atacante va a usar la que no estés mirando.

<br />

Este artículo se construye directamente sobre el lab del artículo uno, así que si no lo leíste, empezá
ahí. El artículo de [SRE Observabilidad](/blog/sre-observability-deep-dive-traces-logs-and-metrics) es
el deep dive del stack de Loki y Grafana al que enviamos acá, y
[SRE Seguridad como Código](/blog/sre-security-as-code) cubre Falco y la política de auditoría como
parte de un setup más amplio de policy-as-code.

<br />

Vamos a meternos de lleno.

<br />

##### **Rearmando el lab con audit logging activado**
El audit logging no está activado por defecto, y no podés activarlo después sin reiniciar el API
server, así que lo horneamos al crear el cluster. El API server necesita dos cosas: una **política de
auditoría** que diga qué loguear y con qué detalle, y una ruta donde escribir el log.

<br />

La política es la parte importante. Logueás demasiado y te ahogás en ruido y filtrás valores de
secrets a tus logs; logueás muy poco y te perdés el ataque. Acá hay una política apuntada justo a los
ataques del artículo uno: acceso a secrets a nivel `Metadata` (así registramos quién leyó un secret,
nunca el secret en sí), `pods/exec` y creación de pods a nivel `RequestResponse`, cambios de RBAC, y la
enumeración de auto-revisión, con todo lo demás descartado.

<br />

```yaml
# audit-policy.yaml
apiVersion: audit.k8s.io/v1
kind: Policy
omitStages:
  - RequestReceived
rules:
  # Lecturas de secrets: solo metadata. Queremos el quién/cuándo, nunca el valor.
  - level: Metadata
    verbs: ["get", "list"]
    resources:
      - group: ""
        resources: ["secrets"]
  # exec / attach a pods: request + response completos
  - level: RequestResponse
    resources:
      - group: ""
        resources: ["pods/exec", "pods/attach"]
  # creación de pods: objeto completo, para ver privileged/hostPID/hostPath
  - level: RequestResponse
    verbs: ["create"]
    resources:
      - group: ""
        resources: ["pods"]
  # cambios de RBAC
  - level: RequestResponse
    resources:
      - group: "rbac.authorization.k8s.io"
        resources: ["roles", "rolebindings", "clusterroles", "clusterrolebindings"]
  # la enumeración de auto-revisión que el atacante corre primero (kubectl auth can-i)
  - level: Metadata
    verbs: ["create"]
    resources:
      - group: "authorization.k8s.io"
        resources: ["selfsubjectrulesreviews", "selfsubjectaccessreviews"]
  # todo lo demás: descartarlo
  - level: None
```

<br />

Ahora creá el cluster. k3s corre el API server por nosotros, así que pasamos los flags de auditoría a
través del `--k3s-arg` de k3d, y montamos el archivo de política en el nodo server. Estos flags se
corrieron contra k3d v5.8.3 (k3s v1.31.5):

<br />

```bash
export KUBECONFIG=~/bdk-lab/kubeconfig
~/bdk-lab/bin/k3d cluster create bdk-lab \
  --servers 1 --agents 0 --no-lb \
  --k3s-arg "--disable=traefik@server:0" \
  --volume "$HOME/bdk-lab/audit-policy.yaml:/var/lib/rancher/k3s/server/audit-policy.yaml@server:0" \
  --k3s-arg "--kube-apiserver-arg=audit-policy-file=/var/lib/rancher/k3s/server/audit-policy.yaml@server:0" \
  --k3s-arg "--kube-apiserver-arg=audit-log-path=/var/log/kubernetes/audit/audit.log@server:0" \
  --k3s-arg "--kube-apiserver-arg=audit-log-maxage=1@server:0" \
  --kubeconfig-update-default=false \
  --kubeconfig-switch-context=false
~/bdk-lab/bin/k3d kubeconfig get bdk-lab > ~/bdk-lab/kubeconfig
```

<br />

Volvé a aplicar los mismos workloads de `shop`/`payments`, los service accounts y el deployer con
permisos excesivos del artículo uno (los manifiestos no cambiaron), y confirmá que el audit log se está
escribiendo. En k3d el API server corre dentro del contenedor server, así que leemos el log
directamente de ahí:

<br />

```bash
kubectl apply -f 01-lab-setup.yaml
kubectl apply -f 02-deployer.yaml
docker exec k3d-bdk-lab-server-0 wc -l /var/log/kubernetes/audit/audit.log
```

<br />

```plaintext
339 /var/log/kubernetes/audit/audit.log
```

<br />

El API server ya está registrando. Ahora ataquémoslo y veamos aparecer la evidencia.

<br />

##### **Leyendo la evidencia: un ataque, una entrada de auditoría**
Reproducimos los ataques del artículo uno. Cada uno deja un registro específico y consultable. El audit
log es un objeto JSON por línea, así que podemos sacar los campos que importan con `jq`.

<br />

**La enumeración (Ataque 1)**

<br />

Lo primero que hizo el atacante fue preguntarle al API server qué podía hacer su token, vía
`SelfSubjectRulesReview`. Esa llamada queda logueada:

<br />

```bash
docker exec k3d-bdk-lab-server-0 sh -c \
  'grep selfsubjectrulesreviews /var/log/kubernetes/audit/audit.log | grep serviceaccount:shop:web | tail -1' \
  | jq '{verb, user: .user.username, resource: .objectRef.resource, code: .responseStatus.code}'
```

<br />

```json
{
  "verb": "create",
  "user": "system:serviceaccount:shop:web",
  "resource": "selfsubjectrulesreviews",
  "code": 201
}
```

<br />

Un workload preguntando "¿qué tengo permitido hacer?" no es comportamiento normal de una aplicación. Un
service account llamando a `selfsubjectrulesreviews` es una de las señales de alerta temprana más
limpias sobre las que podés alertar, porque las apps legítimas casi nunca lo hacen. Esto es
reconocimiento, logueado.

<br />

**El movimiento lateral (Ataque 2, el exec)**

<br />

Después el atacante usó `pods/exec` para saltar del pod `web` al pod `deployer`. El exec está a nivel
`RequestResponse` en nuestra política, y esto es exactamente lo que quedó:

<br />

```bash
docker exec k3d-bdk-lab-server-0 sh -c \
  'grep "\"subresource\":\"exec\"" /var/log/kubernetes/audit/audit.log | grep serviceaccount:shop:web | tail -1' \
  | jq '{verb, user: .user.username, sourceIPs,
         target: "\(.objectRef.namespace)/\(.objectRef.name)",
         subresource: .objectRef.subresource, code: .responseStatus.code}'
```

<br />

```json
{
  "verb": "create",
  "user": "system:serviceaccount:shop:web",
  "sourceIPs": ["172.27.0.1"],
  "target": "shop/deployer-bc87d97f-ktc7k",
  "subresource": "exec",
  "code": 101
}
```

<br />

Este es todo el movimiento lateral en un registro. El service account `web` creó una sesión de exec en
el pod `deployer`. El código de respuesta `101` es el upgrade de protocolo HTTP que usa una sesión de
exec, así que un `pods/exec` create con código `101` es una sesión interactiva, no un health probe. Una
identidad de workload haciendo exec en otro pod es una señal de cinco alarmas: las aplicaciones no
hacen exec en sus vecinas.

<br />

**La lectura del secret (Ataque 2, el premio)**

<br />

Con el token robado del `deployer`, el atacante leyó el secret de Stripe en `payments`. Nuestra
política loguea el acceso a secrets a nivel `Metadata`, así que obtenemos el quién y el qué, nunca el
valor:

<br />

```bash
docker exec k3d-bdk-lab-server-0 sh -c \
  'grep "\"resource\":\"secrets\"" /var/log/kubernetes/audit/audit.log | grep payments | tail -1' \
  | jq '{verb, user: .user.username, secret: "\(.objectRef.namespace)/\(.objectRef.name)", code: .responseStatus.code}'
```

<br />

```json
{
  "verb": "get",
  "user": "system:serviceaccount:shop:deployer",
  "secret": "payments/stripe-key",
  "code": 200
}
```

<br />

Fijate en la identidad: `system:serviceaccount:shop:deployer` leyó un secret en `payments`. El deployer
solo deploya a `shop`, así que que lea cualquier cosa en `payments` es anómalo por definición. Acá es
donde los audit logs se ganan el sueldo: registran la identidad que realmente hizo el request, así que
"una cuenta leyendo secrets fuera de los namespaces en los que trabaja" se vuelve un patrón detectable.

<br />

**El pod privilegiado (Ataque 3)**

<br />

Finalmente, el atacante lanzó un pod privilegiado con host mount. La creación de pods se loguea a nivel
`RequestResponse`, así que el spec completo del pod está en el registro, incluyendo los campos
peligrosos:

<br />

```bash
docker exec k3d-bdk-lab-server-0 sh -c \
  'grep debug-tools /var/log/kubernetes/audit/audit.log | grep "\"verb\":\"create\"" | tail -1' \
  | jq '{verb, pod: "\(.objectRef.namespace)/\(.objectRef.name)",
         privileged: .requestObject.spec.containers[0].securityContext.privileged,
         hostPID: .requestObject.spec.hostPID, code: .responseStatus.code}'
```

<br />

```json
{
  "verb": "create",
  "pod": "shop/debug-tools",
  "privileged": true,
  "hostPID": true,
  "code": 201
}
```

<br />

Como la política capturó el objeto completo del request, la alerta no tiene que adivinar. `privileged:
true` y `hostPID: true` están ahí nomás en el registro de auditoría en el momento de la creación. Si
estás aplicando Pod Security Admission (como hicimos en el artículo uno), este pod nunca se crea y
obtenés un rechazo; si no, el audit log es el registro de que pasó.

<br />

##### **Detección en runtime con Falco**
El audit log es ciego a todo lo que no pasa por el API server. El atacante leyendo
`/var/run/secrets/.../token` de un filesystem montado, la shell que creó dentro del contenedor, el
proceso que leyó los archivos del nodo a través de un mount `hostPath`, nada de eso es una llamada a la
API, así que nada aparece en el audit log. Esa es la capa de runtime, y para eso es Falco.

<br />

Falco observa las system calls a nivel de kernel y las matchea contra reglas. Instalalo con Helm usando
el probe de eBPF moderno, que no necesita kernel headers y funciona en un kernel actual. Este es el
chart de Falco 9.2.2 (app v0.45.2):

<br />

```yaml
# falco-values.yaml
driver:
  kind: modern_ebpf
collectors:
  kubernetes:
    enabled: true
falco:
  json_output: true
customRules:
  bdk-rules.yaml: |-
    - macro: sa_token_dir
      condition: (fd.name contains "/var/run/secrets/kubernetes.io/serviceaccount")

    - rule: Read ServiceAccount Token
      desc: A process read a mounted Kubernetes service account token
      condition: >
        open_read and container and sa_token_dir
        and fd.name endswith "/token"
      output: >
        SA token read (user=%user.name command=%proc.cmdline
        file=%fd.name container=%container.name image=%container.image.repository)
      priority: WARNING
      tags: [k8s, secrets]

    - rule: Shell In Container
      desc: A shell was spawned inside a container
      condition: >
        spawned_process and container
        and proc.name in (sh, bash, ash, zsh)
      output: >
        Shell in container (user=%user.name shell=%proc.name parent=%proc.pname
        command=%proc.cmdline container=%container.name image=%container.image.repository)
      priority: NOTICE
      tags: [shell, container]
```

<br />

```bash
helm repo add falcosecurity https://falcosecurity.github.io/charts
helm repo update
helm install falco falcosecurity/falco \
  --namespace falco --create-namespace \
  --version 9.2.2 -f falco-values.yaml
kubectl -n falco get pods
```

<br />

```plaintext
NAME                                       READY   STATUS    RESTARTS   AGE
falco-k8s-metacollector-5fc8d5457c-6r7mn   1/1     Running   0          41s
falco-kj5rx                                2/2     Running   0          41s
```

<br />

Ahora reproducí el movimiento lateral: exec al pod deployer y leé su token. Falco ve tanto la shell
como la lectura del token, y emite JSON por stdout:

<br />

```bash
kubectl -n falco logs -l app.kubernetes.io/name=falco -c falco --tail=400 \
  | grep -o '"rule":"[^"]*"' | sort | uniq -c | sort -rn
```

<br />

```plaintext
      5 "rule":"Shell In Container"
      3 "rule":"Read sensitive file untrusted"
      1 "rule":"Read ServiceAccount Token"
```

<br />

Nuestra regla custom `Read ServiceAccount Token` se disparó. Sacá el detalle:

<br />

```bash
kubectl -n falco logs -l app.kubernetes.io/name=falco -c falco --tail=400 \
  | grep '"rule":"Read ServiceAccount Token"' | tail -1 \
  | jq '{rule, priority, container: .output_fields["container.name"],
         cmd: .output_fields["proc.cmdline"], file: .output_fields["fd.name"]}'
```

<br />

```json
{
  "rule": "Read ServiceAccount Token",
  "priority": "Warning",
  "container": "deployer",
  "cmd": "cat /var/run/secrets/kubernetes.io/serviceaccount/token",
  "file": "/var/run/secrets/kubernetes.io/serviceaccount/token"
}
```

<br />

Ahí está el robo de token que el audit log nunca pudo ver: un proceso en el contenedor `deployer`
leyendo el archivo de token montado, con el comando exacto. La regla `Shell In Container` atrapó el
`sh -c` que el atacante corrió para hacerlo. El API server logueó el upgrade de la sesión de exec;
Falco logueó lo que el atacante realmente hizo una vez adentro. Dos mitades de la misma historia.

<br />

##### **La brecha que nadie menciona: qué se pierde cada capa**
Acá está la parte honesta, y es lo más importante de este artículo. Corré el pod privilegiado del
Ataque 3 de nuevo, y chequeá Falco:

<br />

```bash
kubectl -n falco logs -l app.kubernetes.io/name=falco -c falco --tail=400 \
  | grep -io '"rule":"[^"]*privileg[^"]*"' | sort | uniq -c
```

<br />

```plaintext
(sin salida)
```

<br />

El conjunto de reglas por defecto de Falco no marcó el lanzamiento del contenedor privilegiado.
Dependiendo de tu versión de Falco y de qué feeds de reglas tengas cargados, la regla "Launch
Privileged Container" frecuentemente no está habilitada por defecto. Si asumiste que Falco atrapa pods
privilegiados, asumiste mal, y ese es exactamente el tipo de brecha donde vive un atacante.

<br />

Pero mirá la sección anterior: el **audit log lo atrapó limpiamente**, con `privileged: true` en el
registro, en el momento de la creación, antes de que el contenedor siquiera corriera. Este es todo el
punto de correr ambas capas:

<br />

> * **Lanzamiento de pod privilegiado**: atrapado por el **audit log** (y prevenido de entrada por Pod Security Admission). Las reglas por defecto de Falco pueden perdérselo.
> * **Leer un token montado, crear una shell, leer archivos del nodo por un host mount**: atrapado por **Falco**. El audit log nunca los ve, porque no son llamadas a la API.
> * **Exec a un pod, leer un secret por la API, cambios de RBAC, reconocimiento**: atrapado por el **audit log**. Falco ve la shell resultante pero no la intención en la API.

<br />

Un atacante real tantea la capa que te olvidaste. Si solo corrés Falco, el pod privilegiado y la
lectura del secret se escapan. Si solo corrés audit logging, la lectura del token y la actividad en el
nodo se escapan. La defensa en profundidad acá no es un eslogan, es la suma literal de dos logs.

<br />

##### **Enviándolo a Loki**
Logs sentados en un contenedor o en un nodo son evidencia que nadie está mirando. Para alertar sobre
ellos, tienen que ir a algún lado consultable. Vamos a enviar las alertas de Falco a Loki, el mismo
stack del [artículo de observabilidad](/blog/sre-observability-deep-dive-traces-logs-and-metrics).

<br />

Falco envía eventos a través de **falcosidekick**, que tiene un output nativo para Loki. Habilitalo en
el mismo values file y apuntalo a Loki (deployamos un Loki single-binary en un namespace
`observability`):

<br />

```yaml
# falco-values.yaml (agregado)
falcosidekick:
  enabled: true
  config:
    loki:
      hostport: "http://loki.observability.svc.cluster.local:3100"
      minimumpriority: "notice"
```

<br />

```bash
helm upgrade falco falcosecurity/falco --namespace falco --version 9.2.2 -f falco-values.yaml
kubectl -n falco logs -l app.kubernetes.io/name=falcosidekick --tail=5 | grep Loki
```

<br />

```plaintext
2026/12/07 13:18:37 [INFO]  : Loki - POST OK (204)
2026/12/07 13:18:37 [INFO]  : Loki - POST OK (204)
```

<br />

`POST OK (204)` significa que las alertas están llegando a Loki. Ahora consultalas. falcosidekick
convierte los campos de Falco en labels de Loki: `rule`, `priority`, `source`, `k8s_ns_name`,
`k8s_pod_name`. Un detalle que vale la pena saber: el label `source` es la fuente del evento de Falco,
que es `syscall`, no `falco`. Dispará la lectura del token de nuevo y consultá:

<br />

```bash
# LogQL: todas las alertas de source syscall, filtradas a la regla de lectura de token
curl -s 'http://loki.observability.svc.cluster.local:3100/loki/api/v1/query_range' -G \
  --data-urlencode 'query={source="syscall"} | json | rule=`Read ServiceAccount Token`' \
  --data-urlencode "start=$(( $(date +%s) - 3600 ))000000000" \
  --data-urlencode "end=$(date +%s)000000000" \
  | jq '.data.result[0].stream | {priority, rule, k8s_ns_name, k8s_pod_name}'
```

<br />

```json
{
  "priority": "Warning",
  "rule": "Read ServiceAccount Token",
  "k8s_ns_name": "shop",
  "k8s_pod_name": "deployer-bc87d97f-ktc7k"
}
```

<br />

La alerta está en Loki, etiquetada por regla, prioridad y el pod del que vino, lista para consultar y
graficar. Para el audit log, lo enviás igual que cualquier archivo de log: corrés un agente de logs
(Promtail o Grafana Alloy) como DaemonSet con la ruta del audit log montada, parseás cada línea como
JSON, y promovés `user.username`, `verb`, `objectRef.resource` y `responseStatus.code` a labels. Las
entradas de auditoría que leímos con `jq` arriba son exactamente lo que ese agente reenvía; el
[artículo de observabilidad](/blog/sre-observability-deep-dive-traces-logs-and-metrics) recorre el setup
del agente de punta a punta.

<br />

##### **Alertando en Grafana**
Un log en Loki sigue siendo pasivo hasta que algo lo observa. El último paso es una regla de alerta de
Grafana que corre una consulta LogQL en un schedule y se dispara cuando devuelve algo. Acá hay una
regla que paginá sobre el único evento de más alta señal de toda esta serie: una identidad de workload
haciendo exec en otro pod.

<br />

```yaml
# grafana-alert-exec.yaml (regla de alerta provisionada)
apiVersion: 1
groups:
  - name: k8s-security
    folder: Security
    interval: 1m
    rules:
      - uid: workload-exec-into-pod
        title: Service account exec into a pod
        condition: fired
        data:
          - refId: count
            datasourceUid: loki
            model:
              expr: |
                sum(count_over_time(
                  {source="syscall"} | json
                  | rule = `Shell In Container`
                  | k8s_ns_name =~ `shop|payments` [5m]
                ))
          - refId: fired
            datasourceUid: __expr__
            model:
              type: threshold
              expression: count
              conditions:
                - evaluator: {type: gt, params: [0]}
        annotations:
          summary: "A shell was spawned in a workload pod in a sensitive namespace"
          runbook_url: "https://runbooks.example.com/k8s-exec"
        labels:
          severity: critical
```

<br />

La consulta cuenta eventos `Shell In Container` en los namespaces sensibles durante cinco minutos, y la
regla se dispara en el momento en que ese conteo pasa de cero. Para lectura-de-secret-desde-la-identidad
-equivocada escribirías la misma forma de regla contra el stream del audit log, matcheando
`verb="get"`, `resource="secrets"`, y un namespace en el que la identidad no tiene nada que hacer. A
dónde va la paginación después de que se dispara, cómo la enrutás, y cómo evitás despertar a alguien por
un falso positivo, todo eso está cubierto en el artículo de
[respuesta a incidentes](/blog/devops-from-zero-to-hero-incident-response).

<br />

##### **Lo que esto no atrapa**
Ningún setup de detección está completo, y pretender lo contrario es cómo te agarran por sorpresa. Ser
honesto sobre las brechas es parte del trabajo:

<br />

> * **Llamadas de solo lectura a la API logueadas a `Metadata`.** Logueamos `get`/`list` de secrets a nivel metadata, así que sabemos que un secret se leyó pero no qué claves se usaron. Ese es el trade-off correcto (nunca loguear valores de secrets), pero significa que el audit log no te puede decir qué se exfiltró, solo que hubo acceso.
> * **Un atacante que evita una shell.** La regla `Shell In Container` se fija en `sh`/`bash`. Malware que ejecuta su propio binario estático directamente, sin shell, necesita reglas distintas (las reglas de detección de drift y de conexiones salientes de Falco ayudan acá).
> * **Las reglas por defecto de Falco son un punto de partida, no una política terminada.** Vimos el lanzamiento privilegiado pasarlas de largo. Tenés que curar reglas para tu entorno y mantenerlas al día, de la misma forma que ajustás alertas para evitar la fatiga.
> * **Volumen y retención de logs.** Los audit logs son enormes. La política acá es deliberadamente angosta; una política amplia en producción necesita planificación real de almacenamiento, o vas a ser la persona que descubre que la retención era de tres días justo cuando necesitás el día cuatro.

<br />

La detección te compra tiempo y verdad: tiempo para responder antes de que el atacante termine, y la
verdad de qué pasó realmente después. No reemplaza los arreglos del artículo uno. Te dice cuándo no
alcanzaron.

<br />

##### **Probalo vos mismo**
Acá está el ejercicio de detective: te entregan el audit log después de un incidente. Encontrá el
reconocimiento, el movimiento lateral, y la lectura del secret, usando los mismos filtros de `jq` que
corrimos arriba.

<div id="ch-bdk-audit-hunt" phx-hook="Challenge" phx-update="ignore" data-challenge="bdk-audit-hunt" data-mode="scripted"></div>

<br />

##### **Limpieza**
Igual que antes. Este lab ahora también corre Falco (privilegiado, por diseño) y un stack de logs, así
que borrá todo cuando termines:

<br />

```bash
~/bdk-lab/bin/k3d cluster delete bdk-lab
```

<br />

```plaintext
INFO[0000] Deleting cluster 'bdk-lab'
INFO[0002] Successfully deleted cluster bdk-lab!
```

<br />

##### **Notas finales**
En este artículo convertimos los ataques del artículo uno en evidencia. Activamos el audit logging del
API server con una política acotada a las cosas que importan, y sacamos el registro exacto del
reconocimiento, el movimiento lateral con `pods/exec`, la lectura de secret cross-namespace, y la
creación del pod privilegiado. Deployamos Falco con el probe de eBPF moderno y reglas custom, y
atrapamos la lectura del token y la shell a las que el audit log es ciego. Encontramos la brecha real,
que las reglas por defecto de Falco se pierden el lanzamiento privilegiado que el audit log sí atrapa,
y la usamos para mostrar por qué corrés ambas capas. Después enviamos las alertas de Falco a Loki, las
verificamos con una consulta LogQL, y escribimos una regla de alerta de Grafana que paginá sobre el
evento de más alta señal.

<br />

Las dos capas no son redundantes, son complementarias: el control plane ve la intención a través de la
API, el runtime ve la acción en el host, y un ataque invisible para una suele ser ruidoso en la otra.
Activá ambas y la mayoría de lo que hicimos en el artículo uno deja de ser silencioso.

<br />

En el próximo artículo dejamos las entrañas del cluster y subimos en el stack a una herramienta que se
sienta entre tus ingenieros y tu infraestructura: Atlantis. Vamos a hacer un threat model de quién
puede correr un plan y quién puede correr un apply, cómo la ejecución de código en tiempo de plan se
vuelve un punto de apoyo, y cómo cerrarlo.

<br />

Espero que te haya resultado util y lo hayas disfrutado, hasta la proxima!

<br />

##### **Errata**
Si encontras algun error o tenes alguna sugerencia, por favor mandame un mensaje para que se corrija.

Tambien, podes revisar el codigo fuente y los cambios en los [fuentes aca](https://github.com/kainlite/tr)

<br />
