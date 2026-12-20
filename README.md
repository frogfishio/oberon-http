# @oberon/http

An incremental HTTP/1.1 request parser and response writer for Oberon-07z origin servers.
The HTTP module runs without a heap, socket, timer or global connection
state. HTTP.Text adds optional STRING header helpers. Routing, TLS, upgrades, tunnels and scheduling are outside this first release.

## Consumer example

This package uses approved first-party MIT and exact `@oberon/stdlib =1.0.0`.
For a package available on the public registry, create `gritpack.toml` in an
empty directory:

```toml
[package]
name = "@oberon/http-demo"
version = "0.1.0"
dialect = "oberon/07z"
encoding = "source/utf8"
files = ["src/**"]

[dependencies]
"@oberon/stdlib" = "=1.0.0"
```

The client pins stdlib directly for `Bytes` and `IO`. Run
`gritpack add @oberon/http '=0.1.0'` and `gritpack verify`. Save this as
`src/Main.ob`:

```oberon
MODULE Main;
IMPORT H := HTTP, Bytes, IO;

PROCEDURE main(): INTEGER;
VAR parser: H.Parser; writer: H.Writer; body, target: Bytes.Range;
    request: ARRAY 33 OF BYTE; expected: ARRAY 38 OF BYTE;
    path: ARRAY 7 OF BYTE; output: ARRAY 38 OF BYTE;
    i, used, event, n, pos: INTEGER;
BEGIN
  request[0] := 71;
  request[1] := 69;
  request[2] := 84;
  request[3] := 32;
  request[4] := 47;
  request[5] := 104;
  request[6] := 101;
  request[7] := 97;
  request[8] := 108;
  request[9] := 116;
  request[10] := 104;
  request[11] := 32;
  request[12] := 72;
  request[13] := 84;
  request[14] := 84;
  request[15] := 80;
  request[16] := 47;
  request[17] := 49;
  request[18] := 46;
  request[19] := 49;
  request[20] := 13;
  request[21] := 10;
  request[22] := 72;
  request[23] := 111;
  request[24] := 115;
  request[25] := 116;
  request[26] := 58;
  request[27] := 32;
  request[28] := 97;
  request[29] := 13;
  request[30] := 10;
  request[31] := 13;
  request[32] := 10;
  expected[0] := 72;
  expected[1] := 84;
  expected[2] := 84;
  expected[3] := 80;
  expected[4] := 47;
  expected[5] := 49;
  expected[6] := 46;
  expected[7] := 49;
  expected[8] := 32;
  expected[9] := 50;
  expected[10] := 48;
  expected[11] := 48;
  expected[12] := 32;
  expected[13] := 79;
  expected[14] := 75;
  expected[15] := 13;
  expected[16] := 10;
  expected[17] := 67;
  expected[18] := 111;
  expected[19] := 110;
  expected[20] := 116;
  expected[21] := 101;
  expected[22] := 110;
  expected[23] := 116;
  expected[24] := 45;
  expected[25] := 76;
  expected[26] := 101;
  expected[27] := 110;
  expected[28] := 103;
  expected[29] := 116;
  expected[30] := 104;
  expected[31] := 58;
  expected[32] := 32;
  expected[33] := 48;
  expected[34] := 13;
  expected[35] := 10;
  expected[36] := 13;
  expected[37] := 10;
  ASSERT(H.Reset(parser, 0));
  FOR i := 0 TO LEN(request)-1 DO
    event := H.Feed(parser, request, i, 1, used, body);
    ASSERT((used = 1) & ((event = H.NeedMore) OR (event = H.Headers)))
  END;
  ASSERT(H.Complete(parser)); ASSERT(H.Target(parser, target));
  FOR i := 0 TO LEN(request)-1 DO request[i] := 0 END;
  ASSERT(H.Copy(parser, target, path, 0));
  ASSERT((path[0] = 47) & (path[1] = 104) & (path[6] = 104));

  ASSERT(H.StartFixed(writer, 200, 0, FALSE) = IO.Ok);
  ASSERT(H.EndHeaders(writer) = IO.Ok); pos := 0;
  WHILE H.Pending(writer) > 0 DO
    ASSERT(H.Pull(writer, output, pos, 1, n) = IO.Ok);
    ASSERT(n = 1); INC(pos, n)
  END;
  ASSERT(H.EndResponse(writer) = IO.Ok); ASSERT(H.Sent(writer));
  ASSERT(pos = LEN(expected));
  FOR i := 0 TO pos-1 DO ASSERT(output[i] = expected[i]) END
RETURN 0 END main;
END Main.
```

Build with `oberon build . -O --heap none -o demo` and run `./demo`; success
is silent with exit zero. The client feeds a request one byte at a time, copies
its retained target after the source is reused, then drains a fixed response
one byte at a time. Keep the lock; restore with `gritpack sync --frozen` and
run `gritpack verify`.

For a separately staged local hub, append `--hub "$hub" --ca "$ca"` to both
`gritpack add` and `gritpack sync --frozen`. The hub must serve HTTP and its
pinned stdlib. A local fixture does not establish public availability.

## Reading one request

Keep one HTTP.Parser per active connection. Call HTTP.Reset(p, maxBody)
before the first request. The limit is a nonnegative count of decoded
body bytes. A negative limit returns FALSE and leaves the parser untouched.
The caller owns the input array, message dispatch and read deadlines.

A single step with IO.Buffered looks like this. Process a body span before
advancing the input ring. Arrange for downstream capacity before calling
Feed because the parser advances when it returns a span.

```oberon
IF B.Readable(input, window) = IO.Ok THEN
  event := HTTP.Feed(p, storage, window.start, window.count, used, body);
  IF event = HTTP.Headers THEN
    CheckRequest(p)
  ELSIF event = HTTP.Body THEN
    AcceptBytes(storage, body.start, body.count)
  END;
  ASSERT(B.Consume(input, used));
  IF HTTP.Complete(p) THEN Dispatch(p) END
END
```

Here B aliases IO.Buffered, and window and body are Bytes.Range values.
CheckRequest, AcceptBytes and Dispatch stand for caller code. The example
shows successful progress. Handle errors as described below. The complete
loopback client in the source checkout includes socket readiness.

| Feed result | Caller action |
| --- | --- |
| NeedMore | All offered bytes were accepted. Supply more input. |
| Headers | The head is validated. Inspect routing, framing and any Expect field before accepting a body. |
| Body | Read the nonempty span in the original input. Its start is an absolute array index. Framing bytes may also be included in used. |
| Done | The message is complete. Extra bytes belong to a possible next request. |
| InvalidRange | Repair the supplied range. No progress or parser mutation occurred. |
| Malformed, Unsupported, TooLarge | Stop processing the connection. Do not attempt to resynchronize on a subsequent request. |

Feed emits at most one event. Consume exactly used, even on a header or
chunk boundary. The body range is meaningful only for Body. Complete(p)
is already true at Headers for an empty request, at the last fixed Body,
or after the terminal chunk and trailer section. A further Feed returns
Done and consumes zero. Do not wait for another socket event to dispatch.
On transport EOF, drain buffered bytes first and call Finish. It returns
End on an empty connection, Done on a complete request and Truncated on
an incomplete one. Protocol errors and truncation persist until reset.

Only reuse a connection after completing the current message and checking
KeepAlive(p) and the server's own policy. Process already buffered bytes
before waiting for more. Never reset after a framing error to salvage a
pipelined suffix. Apply independent read deadlines and per-turn work
budgets, especially for many small chunks and slow clients.

## Retained fields

Method and Target write ranges into the retained head. HeaderCount and
HeaderAt enumerate fields in wire order with zero-based indexes. Header
accepts a byte array, its live length, a zero-based occurrence and a VAR
value range. Header names compare case-insensitively. Values omit surrounding
space and tab. HTTP.Text.Header(p, "x-tag", 1, part) looks up the second
occurrence using a managed name and a bounded temporary byte array.

HTTP.Copy(p, part, dst, start) copies a retained range into caller storage.
A failed lookup or copy leaves outputs unchanged. Ranges survive reuse of
the network buffer. They are offsets, not lifetime-checked references.
Discard them at reset or parse failure. Copy what must outlive the request
into caller storage or an arena before reset. Body bytes are never retained.
ContentLength returns −1 when absent. Chunked identifies chunk framing.
KeepAlive reports the HTTP/1.1 default unless Connection includes close.
Metadata is available after Headers and remains available through Done.

## Limits and grammar

| Resource | Bound |
| --- | --- |
| Head including request line and all CRLFs | 8,192 bytes |
| Request line or individual field excluding CRLF | 4,096 bytes |
| Head fields | 64 |
| Decoded body | Caller-supplied at reset |
| Chunk size line with extensions or individual trailer line excluding CRLF | 1,024 bytes |
| Trailer section including its terminating CRLF | 8,192 bytes and 64 fields |

The parser owns fixed storage for the head, field ranges, one chunk line
and scalar state. Reset rewinds cursors. It does not erase old memory.
The parser retains no caller buffer or body and creates no per-request
queue. Use the heap-disabled client in the source checkout for a minimal
dependency profile.

This is a strict subset of [RFC 9112](https://www.rfc-editor.org/rfc/rfc9112.html)
for an origin server. Only origin-form targets and OPTIONS * are accepted.
A single Host is required. Authorities accept DNS labels, dotted IPv4 or
bracketed IPv6 with an optional decimal port. Request targets retain escapes.
The server must still authorize the host and route. CONNECT and Upgrade
are unsupported. No automatic 100 Continue response is sent.

Field folding, whitespace before a colon, bare LF, duplicate Content-Length
even with identical values, combined length lists, and Transfer-Encoding
with Content-Length are rejected. Only one chunked transfer coding is
supported. Extensions are validated and skipped. Trailers are validated
and discarded separately, never merged into headers. Host, Connection,
Content-Length, Transfer-Encoding, Trailer, Upgrade, Expect and TE are
forbidden in trailers. Parsing reduces framing ambiguity but cannot guarantee
agreement with arbitrary upstream proxies.

## Writing one final response

Keep an HTTP.Writer per active response. It owns an 8,192-byte staging
array, reused for the head and each body fragment. No input reference
escapes. A fresh writer is idle. Start again only after Sent is true.

| Call | Wire behavior |
| --- | --- |
| StartFixed(w, status, length, close) | Generate Content-Length. Require exactly length accepted payload bytes. |
| StartChunked(w, status, close) | Generate Transfer-Encoding: chunked. EndResponse queues a single terminal chunk. |
| StartHead(w, status, length, close) | Report the corresponding GET length and reject payload bytes. |
| StartEmpty(w, status, close) | Emit 204 or 304 without a length, transfer coding or payload. |

Use final status codes 200–599, excluding 205. For 204 and 304 only
StartEmpty is supported. Unlisted codes have an empty reason phrase.
Pass TRUE for close to emit Connection: close. A request that forbids
reuse must be answered with close set. The caller must actually close
after the last queued byte. Supply Date when required by server policy
and HTTP semantics. The writer has no clock or representation metadata.

1. Check the start result. AddHeader(w, name, nameCount, value, start,
   count) takes byte arrays. HTTP.Text.AddHeader(w, name, value) accepts
   ASCII STRINGs. Both preserve order and repeated fields. Invalid names,
   CR/LF injection and caller-controlled framing or connection fields
   fail before mutation. The head limit includes automatic fields and
   the final CRLF. No output is visible until EndHeaders(w) succeeds.
2. While Pending(w) is positive, call Pull(w, dst, start, count, n)
   to transfer a prefix, or Drain(w, ring, storage, n) for one writable
   IO.Buffered span. A full ring leaves the writer unchanged. A partial
   socket write consumes only its accepted count from the ring. Retain
   the rest across would-block and resume after readiness.
3. Write(w, src, start, count, n) accepts up to 8,192 bytes in fixed mode
   or 8,184 bytes in chunked mode per call. Advance the source by n and
   drain the staged bytes. A zero-length write never terminates a body.
   Fixed mode rejects an offer larger than the outstanding length in full.
4. Call EndResponse(w) after draining. A short fixed body can be completed
   by writing the missing bytes. Drain the final chunk if present.
   Sent(w) means all bytes left the writer. Check the ring separately
   before closing or handing the connection back.

Writer calls return IO.Ok on success. IO.WouldBlock on Write or EndResponse
means drain first. Pull or Drain can also report IO.WouldBlock when waiting
for producer input, and IO.End after completion. HTTP.BadState rejects
out-of-order calls, HTTP.LengthMismatch rejects incompatible body lengths,
and HTTP.InvalidRange, Malformed, TooLarge and Unsupported describe invalid
arguments or unsupported wire policy. Use named results. Request events and HTTP
refusals are distinct from IO results. Their numeric values changed in
the network status migration.
Rebuild clients and replace raw numeric tests.

The TCP example in the source checkout sends both response modes on
one connection using a five-byte ring and two-byte transport offers.
Its loops are for a bounded test. An event-driven server should limit work
per turn and resume the same cursors after readiness.

## Checking a source checkout

Use Bosun and Captain 1.0.1+build-1029, Gritpack 1.2.91+build-1356,
Oberon 1.0.0+build-371, verified published stdlib 1.0.0, `jq` and standard
shell tools on Linux x86-64. The compiler SHA-256 is
`1ad0fb64d32d69ad56d1055f87935aae6462aa99c4d7b04912b751e0f1f65c1f`.
Set `compiler` and `stdlib` to absolute paths and use a fresh absolute scratch
and one Victus gate unit per invocation:

```sh
bosun list --json
bosun check
bosun test compiler="$compiler" stdlib="$stdlib" scratch="$(mktemp -d)" mode=normal profile=request-debug
bosun test compiler="$compiler" stdlib="$stdlib" scratch="$(mktemp -d)" mode=normal profile=ring-heap-free
bosun mutate compiler="$compiler" stdlib="$stdlib" scratch="$(mktemp -d)" mode=normal profile=request-debug fault=request-length
```

The individual profiles are `request-debug`, `request-optimized`,
`responses-debug`, `responses-optimized`, `ring-heap-free`, `large-heap-free`
and `loopback-debug`; the last requires a permitted local loopback socket.
`wrong-debug` is a negative control. Use `request-length` with either request
profile, `response-length` with either response profile and `backpressure`
with `large-heap-free`; each mutation must reach the designated assertion
between passing tests. A build error is not detection. The shared native caller also
checks network status compatibility with `--check-network-statuses`; remapped
mode verifies the exact remapped stdlib identity and is not a general override.
The source checkout retains the original runner as historical evidence.

### Staged installation check

Run `bosun check` to produce `.bosun/http.capsule`. With a read-only loopback
hub serving HTTP and pinned stdlib, absolute compiler and CA paths, and an
existing fresh absolute scratch directory, run each as a separate Victus gate
unit with the same arguments:

```sh
bosun install compiler="$compiler" scratch="$scratch" hub="$hub" ca="$ca" path="$PATH"
bosun restore compiler="$compiler" scratch="$scratch" hub="$hub" ca="$ca" path="$PATH"
```

Install creates a consumer; restore copies its lock into a separate fresh
consumer with empty caches. Both compare the capsule with the lock and
installed files, then run the README example under `--heap none`. The local hub
is prepared separately; neither task publishes.
