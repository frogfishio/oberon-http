# @oberon/http

An incremental HTTP/1.1 request parser and response writer for Oberon-07z origin servers.
The HTTP module runs without a heap, socket, timer or global connection
state. HTTP.Text adds optional STRING header helpers. Routing, TLS, tunnels, handshake computation and scheduling are outside this release.

## Getting started

Install Oberon and create a client:

```sh
curl -fsSL https://get.gritpack.org/install/gritpack | sh
export PATH="$HOME/.frogfish/gritpack/bin:$PATH"
gritpack install oberon
oberon new demo
cd demo
gritpack add @oberon/http '=0.1.0'
gritpack add @oberon/stdlib '=1.0.0'
```

Put this in `src/main.ob`:

```oberon
(* SPDX-FileCopyrightText: Copyright (C) Alexander R. Croft *)
(* SPDX-License-Identifier: MIT *)
MODULE Main;
IMPORT H := HTTP, Bytes, IO, C := IO.Console;

PROCEDURE main(): INTEGER;
VAR parser: H.Parser; writer: H.Writer; body, target: Bytes.Range;
    head, line: ARRAY 256 OF BYTE; fields: ARRAY 8 OF H.Field; backing: ARRAY 256 OF BYTE;
    request: ARRAY 33 OF BYTE; expected: ARRAY 38 OF BYTE;
    requestText: ARRAY 34 OF CHAR; expectedText: ARRAY 39 OF CHAR;
    path: ARRAY 7 OF BYTE; output: ARRAY 38 OF BYTE;
    i, used, event, n, pos: INTEGER;
BEGIN
  requestText := "GET /health HTTP/1.1\r\nHost: a\r\n\r\n";
  expectedText := "HTTP/1.1 200 OK\r\nContent-Length: 0\r\n\r\n";
  FOR i := 0 TO LEN(request)-1 DO request[i] := ORD(requestText[i]) END;
  FOR i := 0 TO LEN(expected)-1 DO expected[i] := ORD(expectedText[i]) END;
  ASSERT(H.Reset(parser, head, fields, line, 128, 256, 8, 0));
  FOR i := 0 TO LEN(request)-1 DO
    event := H.Feed(parser, head, fields, line, request, i, 1, used, body);
    ASSERT((used = 1) & ((event = H.NeedMore) OR (event = H.Headers)))
  END;
  ASSERT(H.Complete(parser)); ASSERT(H.Target(parser, target));
  FOR i := 0 TO LEN(request)-1 DO request[i] := 0 END;
  ASSERT(H.Copy(parser, head, target, path, 0));
  FOR i := 0 TO LEN(path)-1 DO ASSERT(path[i] = ORD(requestText[4+i])) END;

  ASSERT(H.StartFixed(writer, backing, 200, 0, FALSE) = IO.Ok);
  ASSERT(H.EndHeaders(writer, backing) = IO.Ok); pos := 0;
  WHILE H.Pending(writer) > 0 DO
    ASSERT(H.Pull(writer, backing, output, pos, 1, n) = IO.Ok);
    ASSERT(n = 1); INC(pos, n)
  END;
  ASSERT(H.EndResponse(writer, backing) = IO.Ok); ASSERT(H.Sent(writer));
  ASSERT(pos = LEN(expected));
  FOR i := 0 TO pos-1 DO ASSERT(output[i] = expected[i]) END;
  body.start := 0; body.count := LEN(path);
  ASSERT(C.WriteAllRange(C.Stdout, path, body, n) = IO.Ok); ASSERT(n = LEN(path))
RETURN 0 END main;
END Main.
```

The display example uses `IO.Console` and runs with a heap-enabled profile. The same HTTP parsing and response assertions also run in a separate heap-free client.

`oberon run` prints:

```text
/health
```

## Caller-owned storage

The example uses the primary caller-owned API. `Parser` and `Writer` retain coordinates and progress, never references to arrays. Allocate `head`, `fields` (an array of `Field`), `line` and response `backing` for as long as their state is in use. Calls must receive the same arrays and unchanged lengths until reset or completion; equal length alone cannot detect replacement or mutation. The parser head and line arrays, writer backing, source, scratch and destination arrays must be disjoint. The parser retains request metadata in `head` and `fields`; `Bytes.Range` values for retained metadata remain valid until reset, storage reuse, a terminal parse error or truncation. After an error or truncation, metadata lookup and copy calls fail; copy anything needed before then. `Body` ranges refer to the input span only until the caller reuses it.

`Reset(p, head, fields, line, maxLine, maxTrailerBytes, maxTrailerFields, maxBody)` binds capacities and explicit limits. `ResetUpgrade(p, head, fields, line, maxLine, maxTrailerBytes, maxTrailerFields)` selects the strict upgrade path. `Feed(p, head, fields, line, src, start, count, consumed, body)` consumes the given span. Different storage lengths produce `InvalidRange` with zero consumption; retry with the original arrays. `Finish`, `Complete` and `UpgradeReady` inspect state. `Method`, `Target`, `HeaderCount`, `HeaderAt`, `Header`, `Copy`, `ContentLength`, `Chunked` and `KeepAlive` retrieve retained information; calls taking `head` or `fields` require the original matching arrays.

`StartFixed(w, backing, status, length, close)`, `StartChunked(w, backing, status, close)`, `StartEmpty(w, backing, status, close)`, `StartHead(w, backing, status, length, close)` and `StartSwitching(w, backing, accept)` preflight the complete mandatory response head. The same-sized backing array must be supplied throughout a response; a mismatch returns `InvalidRange` and does not advance the writer. `AddHeader(w, backing, name, nameCount, value, start, count)` appends an explicit field; `EndHeaders(w, backing)` finishes the head. `Write(w, backing, src, start, count, n)` may accept a prefix: advance by `n` and retry after output is drained. `Pending(w)` and `Sent(w)` inspect state. `Pull(w, backing, dst, start, count, n)`, `Drain(w, backing, output, storage, n)` and `EndResponse(w, backing)` transfer and finish the response. Small backing arrays are rejected when mandatory framing cannot fit.

For byte lookups, use `HeaderAt(p, fields, index, name, value)`, `Header(p, head, fields, name, count, occurrence, value)` and `Copy(p, head, part, dst, start)`. `Method(p, part)` and `Target(p, part)` return ranges. `HeaderCount(p)`, `ContentLength(p)`, `Chunked(p)` and `KeepAlive(p)` inspect state without touching arrays. `Finish(p)`, `Complete(p)` and `UpgradeReady(p)` likewise need only state.

`HTTP.Text.Header(p, head, fields, name, occurrence, scratch, value)` converts a managed text name into caller scratch for lookup. `HTTP.Text.AddHeader(w, backing, name, value, scratch)` converts ASCII text in disjoint caller scratch before appending. These managed text helpers require a heap-enabled client; byte APIs remain heap-free.

The library does not read sockets or own transport. `HTTP.Text` provides optional text header helpers.

## Reading one request

Keep one HTTP.Parser per active connection. Call HTTP.Reset(p, head, fields, line, maxLine, maxTrailerBytes, maxTrailerFields, maxBody)
before the first request. The limit is a nonnegative count of decoded
body bytes. A negative limit returns FALSE and leaves the parser untouched.
The caller owns the input array, message dispatch and read deadlines.

A single step with IO.Buffered looks like this. `stop` is a caller-owned BOOLEAN initially FALSE; `maxBody` is the nonnegative limit selected for each request. Process a body span before
advancing the input ring. Arrange for downstream capacity before calling
Feed because the parser advances when it returns a span.

```oberon
IF ~stop & (B.Readable(input, window) = IO.Ok) THEN
  event := HTTP.Feed(p, head, fields, line, storage, window.start, window.count, used, body);
  IF event = HTTP.Headers THEN
    CheckRequest(p)
  ELSIF event = HTTP.Body THEN
    AcceptBytes(storage, body.start, body.count)
  END;
  ASSERT(B.Consume(input, used));
  IF HTTP.Complete(p) THEN
    Dispatch(p); (* Copy anything needed before resetting. *)
    IF HTTP.KeepAlive(p) THEN
      ASSERT(HTTP.Reset(p, head, fields, line, maxLine, maxTrailerBytes, maxTrailerFields, maxBody))
    ELSE
      CloseConnection; stop := TRUE
    END
  END
END
```

Here B aliases IO.Buffered, and window and body are Bytes.Range values.
CheckRequest, AcceptBytes, Dispatch and CloseConnection stand for caller code. Once stop is true, do not call this step again. Reset happens once after dispatch; bytes remaining in the input ring belong to the next request and are fed to the reset parser before waiting for more input. The example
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
space and tab. HTTP.Text.Header(p, head, fields, "x-tag", 1, scratch, part) looks up the second
occurrence using a managed name and caller-provided scratch.

HTTP.Copy(p, head, part, dst, start) copies a retained range into caller storage.
A failed lookup or copy leaves outputs unchanged. Ranges survive reuse of
the network buffer. They are offsets, not lifetime-checked references.
Discard them at reset, storage reuse, terminal parse error or truncation. Copy what must outlive the request
into caller storage or an arena before reset. Body bytes are never retained.
ContentLength returns −1 when absent. Chunked identifies chunk framing.
KeepAlive reports the HTTP/1.1 default unless Connection includes close.
Metadata is available after Headers and remains available through Done if parsing completes without a terminal error or truncation.

## WebSocket upgrade

`ResetUpgrade(parser, head, fields, line, maxLine, maxTrailerBytes, maxTrailerFields)` opts into parsing a single body-free WebSocket upgrade request. It requires exactly GET and HTTP/1.1, a valid Host, one `Upgrade: websocket` value and a `Connection` token naming Upgrade; close, content length, transfer encoding, Expect and Trailer are refused. The ordinary `Reset` continues to reject Upgrade. `UpgradeReady(parser)` becomes true only after validating this HTTP request shape; `Feed` stops at the end of the HTTP header and leaves any subsequent frame bytes unconsumed. The caller must separately validate WebSocket-specific version, key, origin and policy.

`StartSwitching(writer, backing, accept)` takes exactly 28 bytes of canonical Base64 accept value and immediately exposes a complete 101 response to `Pull` or `Drain`; invalid values and busy writers leave the writer unchanged. It checks the encoded value's shape, not its derivation. The caller must obtain the accept value through a suitable handshake provider. General response starters continue to reject status 101.

## Limits and grammar

| Resource | Caller-selected bound |
| --- | --- |
| Head including request line and all CRLFs | `LEN(head)` |
| Request line or individual header field, excluding CRLF | `maxLine`, also bounded by `LEN(head)` |
| Request header fields | `LEN(fields)` |
| Decoded body | `maxBody` supplied at reset |
| Chunk-size or individual trailer line, excluding CRLF | `LEN(line)` |
| Trailer section including its terminating CRLF | `maxTrailerBytes` bytes and `maxTrailerFields` fields |

Parser state stores coordinates and capacities; the caller retains the arrays. Reset rewinds cursors without erasing old bytes. The parser neither retains a body buffer nor creates a per-request queue.

An actual parser storage or configured limit exhaustion returns `TooLarge` and is terminal until reset. A mismatch in the lengths of the caller-owned arrays returns `InvalidRange` with no consumption or parser change: retry with the original arrays. A writer's insufficient head or field capacity returns `TooLarge` without committing that operation; caller-owned storage-length mismatch likewise returns `InvalidRange` without advancing it.

This is a strict subset of [RFC 9112](https://www.rfc-editor.org/rfc/rfc9112.html)
for an origin server. Only origin-form targets and OPTIONS * are accepted.
A single Host is required. Authorities accept ASCII DNS-style labels, dotted
IPv4 or bracketed IPv6, with an optional decimal port. After removing an
optional final dot, a host containing dots and only digits is reserved for
IPv4: it must contain exactly four decimal octets, each from 0 to 255, with
no leading zero on a multi-digit octet. Thus `123.456` is refused, while
`123.456.example` and `192.0.2.1` are accepted. This narrow server grammar
avoids ambiguity around abbreviated numeric addresses; it is not a complete
DNS validator. Request targets retain escapes.
The server must still authorize the host and route. CONNECT and ordinary-mode Upgrade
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

Keep an HTTP.Writer and a caller-owned backing array per active response.
The array is reused for the head and each body fragment. No input reference
escapes. A fresh writer is idle. Start again only after Sent is true.

| Call | Wire behavior |
| --- | --- |
| StartFixed(w, backing, status, length, close) | Generate Content-Length. Require exactly length accepted payload bytes. |
| StartChunked(w, backing, status, close) | Generate Transfer-Encoding: chunked. EndResponse queues a single terminal chunk. |
| StartHead(w, backing, status, length, close) | Report the corresponding GET length and reject payload bytes. |
| StartEmpty(w, backing, status, close) | Emit 204 or 304 without a length, transfer coding or payload. |

Use final status codes 200–599, excluding 205. For 204 and 304 only
StartEmpty is supported. Unlisted codes have an empty reason phrase.
Pass TRUE for close to emit Connection: close. A request that forbids
reuse must be answered with close set. The caller must actually close
after the last queued byte. Supply Date when required by server policy
and HTTP semantics. The writer has no clock or representation metadata.

1. Check the start result. AddHeader(w, backing, name, nameCount, value, start,
   count) takes byte arrays. HTTP.Text.AddHeader(w, backing, name, value, scratch) accepts
   ASCII STRINGs. Both preserve order and repeated fields. Invalid names,
   CR/LF injection and caller-controlled framing or connection fields
   fail before mutation. The head limit includes automatic fields and
   the final CRLF. No output is visible until EndHeaders(w, backing) succeeds.
2. While Pending(w) is positive, call Pull(w, backing, dst, start, count, n)
   to transfer a prefix, or Drain(w, backing, ring, storage, n) for one writable
   IO.Buffered span. A full ring leaves the writer unchanged. A partial
   socket write consumes only its accepted count from the ring. Retain
   the rest across would-block and resume after readiness.
3. Write(w, backing, src, start, count, n) accepts a prefix that fits in the caller-owned backing array, including any chunk framing. Advance the source by n and
   drain the staged bytes. A zero-length write never terminates a body.
   Fixed mode rejects an offer larger than the outstanding length in full.
4. Call EndResponse(w, backing) after draining. A short fixed body can be completed
   by writing the missing bytes. Drain the final chunk if present.
   Sent(w) means all bytes left the writer. Check the ring separately
   before closing or handing the connection back.

Writer calls return IO.Ok on success. IO.WouldBlock on Write or EndResponse
means drain first. Pull or Drain can also report IO.WouldBlock when waiting
for producer input, and IO.End after completion. HTTP.BadState rejects
out-of-order calls, HTTP.LengthMismatch rejects incompatible body lengths,
and HTTP.InvalidRange, Malformed, TooLarge and Unsupported describe invalid
arguments or unsupported wire policy. Use named results. Request events and HTTP
refusals are distinct from IO results.

The TCP example in the source checkout sends both response modes on
one connection using a five-byte ring and two-byte transport offers.
Its loops are for a bounded test. An event-driven server should limit work
per turn and resume the same cursors after readiness.


## Limits

The writer preflights mandatory framing; `TooLarge` means the requested head or field cannot fit. The benchmark parses a 33-byte request in units of 1,000 requests; its throughput target is provisional and unmeasured.

## Running the tests

```sh
git clone https://github.com/frogfishio/oberon-http
cd oberon-http
gritpack sync
oberon run --member tests/http
```

The request client exits with status 0 on success. The caller-owned parser, writer and managed text clients are `tests/http/StorageParser.ob`, `StorageWriter.ob` and `StorageText.ob`; the source checkout also contains response, ring, upgrade and loopback clients.

## Learn more

See [oberonlang.org](https://oberonlang.org) and [RFC 9112](https://www.rfc-editor.org/rfc/rfc9112).

## Licence

[MIT](LICENSE). Copyright (c) 2026 Alexander R. Croft. Published by Frogfish LLC.
