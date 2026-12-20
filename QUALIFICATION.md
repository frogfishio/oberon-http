# HTTP 0.1.0 qualification

**Technically accepted by Astra · 2026-12-20 UTC.** I found no change to the public protocol source or original Oberon clients. All five executable pairs matched before and after migration, all five mutations reached their predicted assertions and the installed consumer passed heap-free. On the integrated tree I verified ten normal and remapped HTTP checks, the five shared adapter tests and a Collections regression. The local loopback fixture covers the origin-server core only. [Accepted capsule and integration checks](evidence/stream/accepted/). Publication requires separate authorization.

This candidate packages the
existing incremental HTTP/1.1 origin request parser and response writer with
exact `@oberon/stdlib =1.0.0` and approved first-party MIT. Publication requires
separate authorization. The original source [tests and runner](evidence/archive/tests),
manifest, README and [baseline inventory](evidence/archive/inputs.sha256) are
preserved. A source/test text scan found no third-party notices; this is not a
complete provenance audit.

Terra runner authored Bosun test integration, controls and shared-native
migration. Terra dist authored the independent consumer, staging and package
distribution. Astra independently reviewed and ran observations below on
Victus Linux x86-64 with published Oberon 1.0.0+build-371 executable SHA-256
`1ad0fb64d32d69ad56d1055f87935aae6462aa99c4d7b04912b751e0f1f65c1f`,
Bosun and Captain 1.0.1+build-1029, Gritpack 1.2.91+build-1356 and `jq` for
source-graph checking. Debug, optimized and heap-free are profiles on one
compiler. Local evidence is unsigned.

## Callers and behavior

The [installed consumer](examples/Main.ob) feeds a GET request one byte at a
time, copies its retained target after the input is overwritten, then drains a
fixed response one byte at a time and compares exact wire bytes. The existing
request, response, ring, large-body and loopback clients cover fragmentation,
repeated fields, EOF cuts, framing refusal, sticky errors, exact limits,
response injection rejection, bounded rings, backpressure and local pipelined
requests. Loopback uses only a local socket and is not evidence of remote
network environments.

Astra captured complete source-resolution graphs and ran each of the five
original split clients before migration. All five post-migration executables
matched the corresponding legacy executable byte for byte. After retirement,
Astra independently ran the archived explicit-path replay for all five and
matched those hashes again. The [legacy parity matrix](evidence/stream/legacy-parity.json),
all baseline and replay logs, graph artifacts and gate JSON are retained.
The archived original [check.py](evidence/archive/tests/http/check.py) was
byte-verified before removal from the active path; the separate archived
[replay.py](evidence/archive/tests/http/replay.py) accepts explicit paths and
does not depend on the live Python runner location.

## Mutation and shared runner

Astra ran clean, single-site mutation and restored cases. All five product
mutations produced distinct executables and failed the intended assertions;
restored hashes matched clean. The wrong expectation reached request line 35
and is a runner control, not a product mutation. The [mutation matrix](evidence/stream/mutation-results.json),
[wrong patch](evidence/stream/wrong-oracle.diff), source diffs, per-run graphs,
logs and gate JSON retain each observation. A build failure is not detection.

| Fault | Profiles | Client assertion | Protected behavior |
|---|---|---:|---|
| request-length | request-debug, request-optimized | 35 | Retained Content-Length is exact |
| response-length | responses-debug, responses-optimized | 40 | Exact remaining payload is accepted |
| backpressure | large-heap-free | 30 | A full output ring yields WouldBlock, not End |

Astra ran the shared native caller under normal and remapped network-status
modes for the four historical HTTP profiles and the local HTTP-host loopback:
10/10 passed before and 10/10 after active-runner retirement. The remapped
mode checks the exact staged remapped stdlib identity; it is not a general
source override. The shared adapter's five selection/propagation tests passed.
The `http2.shared.*` logs and reports record the post-retirement run. Snapshots
of the shared driver and its tests are retained as text with
[identities](evidence/stream/driver-identities.sha256).

For example, from the monorepo root under a separate Victus gate unit, use
an absolute compiler and fresh report path:

```sh
python3 -B oberon-ecosystem/native.py --compiler "$compiler" --suite http --profile request-debug --check-network-statuses --report "$scratch/report.json"
```

Use `--suite http-host --profile loopback-debug` for local host coverage.
Normal mode omits `--check-network-statuses`; each profile is a separate
invocation. Direct Bosun test/mutation commands are in the README. To replay the
archived path independently, use absolute package, stdlib, compiler, ecosystem toolchain helper and graph output paths:

```sh
python3 -B evidence/archive/tests/http/replay.py --package "$package" --stdlib "$stdlib" --compiler "$compiler" --toolchain "$toolchain" --case Main --graph "$scratch/graph.json" --mode normal
```

Select Responses, Ring, Large or Loopback separately; loopback needs a permitted
local socket. The archive requires Python as historical development tooling,
not as an installed dependency.

## Local installation

The capsule SHA-256 is
`30369ad99f832e669fb930a558e61e2763a5ce6f493d227adef6f8446aabeb96`.
Astra ran clean install and cold frozen restore with exact stdlib through a
read-only local hub: 19 and 16 steps passed, fetching each capsule once per
run. Installed files, locks and executables matched. Both heap-free examples
returned zero, with executable SHA-256
`acbf4639dd57e1ff3bc9c60eb438ed7d94de75223a22547482babc3e6083d0f2`.
The [consumer lock](evidence/stream/consumer.lock) SHA-256 is
`5006951145ae475becb83f528030f7572192034f58d2b9a89082fcd1a659b3ed`.
The [input inventory](evidence/stream/inputs.sha256) covers source, tests,
examples, Bosun, manifest, README and license; evidence and this record are
excluded. The local fixture does not establish public registry availability.

## Pattern disposition

Reuses [live prefix](../oberon-ecosystem/patterns/bytes.md#1-live-prefix) for
request chunks and [reverse communication](../oberon-ecosystem/patterns/transfer.md#7-reverse-communication)
for staged response output. The [independent consumer](examples/Main.ob)
checks source reuse and one-byte pulls; the large-body client checks a full
ring and resumed output. No new handbook entry is proposed.
