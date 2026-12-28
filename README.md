# @oberon/http

HTTP for Oberon-07z: a server and a client, both sides of a connection as bytes in and bytes out, and under them an
incremental request parser and response writer that need no heap, socket, timer or global state.

| You want to | Use | See |
| --- | --- | --- |
| get a page, or call a service | `HTTP.Client` | [Ask for a page](#ask-for-a-page), [Ask a server](#ask-a-server), [https](#https) |
| answer requests | `HTTP.Server` | [Answer requests](#answer-requests), [In front of the internet](#in-front-of-the-internet) |
| bring your own sockets | `HTTP.ClientProtocol`, `HTTP.ServerProtocol` | [Both sides of a connection](#both-sides-of-a-connection-without-the-connection) |
| do without a heap | `HTTP` | [Without a heap](#without-a-heap) |

## Ask for a page

```oberon
MODULE Main;
IMPORT Client := HTTP.Client, IO, IO.Console, Text;

VAR answer: Client.Answer; page: STRING; result, errorAt: INTEGER;

PROCEDURE main(): INTEGER;
BEGIN
  result := 1;
  IF Client.Fetch("https://example.com/", answer) # Client.Ok THEN page := answer.why
  ELSIF Text.Decode(answer.body, page, errorAt) # 0 THEN page := "the answer is not text"
  ELSE result := 0 END;
  ASSERT(Console.PrintLine(page) = IO.Ok)
RETURN result
END main;
END Main.
```

It prints the page, or one sentence that says why there is none, and ends. [More about the client](#ask-a-server).

Put `http://localhost:8080/hello?name=tide` there and start the next program: they are a pair, and this one prints `Hello tide`.

## Install

The commands below use a Unix shell. Gritpack shows you the [Oberon](https://oberonlang.org) compiler licence and asks you to accept it.

```sh
curl -fsSL https://get.gritpack.org/install/gritpack | sh
export PATH="$HOME/.frogfish/gritpack/bin:$PATH"
gritpack install oberon
oberon new demo
cd demo
gritpack add @oberon/http 1.0.0
gritpack add @oberon/stdlib 1.0.0
```

Then put the program above in `src/main.ob` and run it with `oberon run`, on Linux with `oberon run --crt -l c`.

## Answer requests

```oberon
MODULE Main;
IMPORT Server := HTTP.Server, Message := HTTP.Message, Text;

VAR server: Server.Server; options: Server.Options; request: Server.Request; name: STRING; status: INTEGER;

PROCEDURE main(): INTEGER;
BEGIN
  Server.Defaults(options);
  status := Server.Open(server, 8080, options);
  WHILE status = Server.Ok DO
    status := Server.Next(server, 1000, request);
    IF status = Server.Ok THEN
      IF (request.path = "/hello") & Message.Query(request, "name", name) THEN
        status := Server.Reply(server, request, 200, "text/plain; charset=utf-8", Text.Encode("Hello " + name + "\n"))
      ELSE status := Server.Reply(server, request, 404, "text/plain", BYTES("not here\n"::bytes)) END
    END;
    (* Nobody asked, or somebody did not wait for the answer. *)
    IF (status = Server.TimedOut) OR (status = Server.Lost) THEN status := Server.Ok END
  END
RETURN status
END main;
END Main.
```

`curl 'http://localhost:8080/hello?name=tide'` prints `Hello tide`.

| Call | What it does |
| --- | --- |
| `Next(s, millis, request)` | Serves all connections until there is a request, or for this long: then `TimedOut` |
| `Reply(s, request, code, contentType, body)` | The whole answer. `Send` takes headers of your own instead of the type |
| `ReplyFile(s, request, path, contentType)` | 200 with a file, read while it is sent |
| `Start`, `Write`, `End` | An answer in pieces, with its length or without one. `Write` takes what fits and never waits, see [below](#an-answer-in-pieces) |
| `Abort(s, request)` | Gives up an answer that `Start` began. The connection ends, and the client knows that it is not whole |
| `WriteAndWait` | The same as `Write`, but **all other visitors wait** until this client has taken the piece. Only for programs that nobody else uses |
| `NextRefusal(s, refusal)` | What the server refused by itself, code and reason, for your log |
| `Close(s, millis)` | Takes nobody in any more, lets the answers leave, and closes |

- **One loop serves everybody.** While your program works on one request, all others wait. So give long work to other processes and reply
  when it is done, after later calls of `Next`. [`examples/workers`](examples/workers/src/Main.ob) does exactly that with `@oberon/workers`.
- **You see whole requests only.** If a client goes away in the middle of one, sends nonsense or is too slow, `Next` tells you
  nothing. The client got its 400, 408, 413, 421 or the like if it was still there, and `NextRefusal` says why: "the head is longer than
  16384 bytes", "it is for the host 'b', which is not among the hosts". It is safe to print.
  With the code 0 it says that the system let nobody else in, for want of memory or file handles. Linux lets the client wait then,
  macOS ends its connection. If macOS lacks memory and not file handles, this can stay
  [unsaid](LIMITS.md#leavers-at-the-door). A client that hung up before it was let in is not meant: it costs the others nothing, and nobody
  hears of it, unless more than 128 of them come [in a row](LIMITS.md#leavers-at-the-door).
- **Reply once, now or later.** Other connections go on meanwhile, and you may hold many requests at the same time. A reply
  that cannot be sent, such as a header with a line end in it, gives `InvalidHeader`, nothing goes out, and you can still reply.
  `Lost` means that nobody waits for this answer any more. That is ordinary, not an error of yours.
- **Answers leave during each call that takes the server**: `Next`, `Reply`, `ReplyFile`, `Send`, `Start`, `Write`, `WriteAndWait`, `End`, `Abort` and `Close`. So call `Next` often, also while you wait for something else.
- **Only this computer can connect**, at 127.0.0.1 and at ::1. A port that is in use at one of the two gives `PortTaken`,
  because `localhost` might then lead to the other program. `allowNetwork` opens the server to others, and then `hosts` must
  say what it is called.
- **The server has no TLS**, so everybody on the way can read and change what it says. Leave `allowNetwork` off, and put a proxy
  in front of it that speaks `https`, see [below](#in-front-of-the-internet).
- **Only its own names are answered**, `localhost`, `127.0.0.1` and `[::1]` with its port, or those in `hosts`. Others get 421. So
  a web page elsewhere cannot reach the server by giving its own name the address 127.0.0.1.
- **Pages elsewhere cannot change anything.** A web page can make a browser send a form to `http://localhost:8080`. The browser
  says in `Origin` where the page is from, and such a request gets 403 before you see it, also with `Origin: null`. The server's
  own pages pass, that is `http://`, one of its names and its port. So do programs that are no browsers and send no `Origin`.
  Name other places in `origins`, with scheme and port: `"https://tide.example http://localhost:3000"`. **Behind a proxy with TLS
  you need that for your own pages too**: they are `https://tide.example`, while this server speaks `http`. GET, HEAD and OPTIONS
  always pass, so never let a GET change something.
- **`request.path` is decoded and cannot climb** above the root. Still, never make a file name of it without a check.

Every wait has an end. These are the defaults, and `Open` refuses options that were never filled:

| Option | Default | |
| --- | --- | --- |
| `headMillis` | 10 s | from the first byte of a request to the end of its head, however it dribbles, else 408 |
| `bodyMillis` | 30 s | for the body. A longer one goes on as long as `leastRate` comes in each such time, else 408 |
| `answerMillis` | 120 s | from `Next` to your `Reply` or `Start`, else the client gets 503. After `Start` the same time counts from one `Write` or `HasRoom` to the next `Write` or `End`. It is too late for a 503 then, so the connection ends in the middle of the answer |
| `writeMillis` | 30 s | and in each such time the client has to take `leastRate` of an answer, else the connection ends |
| `leastRate` | 1 KiB/s | on average over the two times above. An answer may take as long as it needs at this pace |
| `idleMillis` | 60 s | without a request |
| `maxConnections` | 64 | then the one that has been idle longest makes room. If none is idle, new ones wait. There is no upper bound but the memory and the file handles that the system gives |
| `maxBody` | 1 MiB | of a request, else 413 |
| `maxHead` | 16 KiB | for the first line and the headers, up to 64 KiB. A longer first line gets 414, a longer head 431 |

16 KiB for a head is what Node takes. Apache takes 8 KiB for each line. Browsers send up to 4 KiB for each cookie, so raise it if you set
many, or if people sign in with Kerberos. A line alone may fill it, and so may many short headers. Each connection keeps 96 KiB for its
head, what has just arrived and what leaves next, so 64 connections 6 MiB, whatever `maxHead` is. Systems count pages only once they are
used: 64 waiting connections took 3 MB on macOS. The headers of an answer have 8 KiB together. [LIMITS.md](LIMITS.md)
has the few numbers that no option sets, and why.

A body of up to 4 MiB in one `Reply` leaves from 4 MiB of memory that all connections share.

The time that your program spends outside these calls is not counted against anybody.
`writeMillis` measures what the system takes from the server, not what the client reads: the system buffers up to some MB on Linux, so
a smaller answer is off your hands at once, and a client that reads nothing keeps its place until `idleMillis`. Whoever stops moving is
noticed after less than twice the time. A body may take as long as `maxBody` divided by `leastRate`, 17 minutes by default, and an answer as
long as its size divided by it.

HTTP/1.0, which health checks and some proxies speak, is served too. The answer closes the connection unless the client asked for
`keep-alive`, and a body of unknown length ends with the connection. A request without `Host`, which only HTTP/1.0 allows, gets
421 unless `hosts` is `"*"`: tell the health check to send one.

### An answer in pieces

For an answer that is long, or that you do not hold whole. `Write(server, request, piece, at)` sends `piece` from its byte `at` on, as much as fits
now, and moves `at` on. **Look at `at` each time**: only if it has reached `LEN(piece)`, all is taken, and the next piece or `End` may follow.
Else keep `piece` and `at`, and go on when `Next` says so. Never call `Write` in a loop until `at` is at the end: after 128 KiB it takes nothing more
before the next `Next`, so that loop would run for ever.

```oberon
MODULE Main;
(* One long text for everybody who asks. Each visitor gets as much as fits, and then it is the turn of the others. *)
IMPORT Server := HTTP.Server, Message := HTTP.Message, Text;

VAR server: Server.Server; options: Server.Options; request: Server.Request; none: Message.Headers; long: BYTES; status: INTEGER;
    open: ARRAY 64 OF RECORD id, at: INTEGER END;    (* who has it up to where. id is 0 if the place is free *)

PROCEDURE Find(id: INTEGER): INTEGER;
VAR i: INTEGER;
BEGIN WHILE (i < LEN(open)) & (open[i].id # id) DO INC(i) END
RETURN i
END Find;

PROCEDURE GoOn(i: INTEGER);
VAR status: INTEGER;
BEGIN
  status := Server.Write(server, request, long, open[i].at);
  IF status # Server.Ok THEN open[i].id := 0                                                         (* the visitor is gone *)
  ELSIF open[i].at = LEN(long) THEN status := Server.End(server, request); open[i].id := 0 END       (* all of it *)
  (* Else HasRoom will come for the rest. *)
END GoOn;

PROCEDURE Begin(i: INTEGER);
BEGIN
  IF i = LEN(open) THEN status := Server.Reply(server, request, 503, "text/plain", BYTES("busy, try again\n"::bytes))
  ELSIF Server.Start(server, request, 200, LEN(long), none) = Server.Ok THEN open[i].id := Server.Id(request); open[i].at := 0; GoOn(i) END
END Begin;

PROCEDURE main(): INTEGER;
VAR i: INTEGER;
BEGIN
  long := Text.Encode("a long text\n"); FOR i := 1 TO 20 DO long := long + long END;
  Server.Defaults(options); status := Server.Open(server, 8080, options);
  WHILE status = Server.Ok DO
    status := Server.Next(server, 1000, request);
    IF status = Server.HasRoom THEN GoOn(Find(Server.Id(request))) ELSIF status = Server.Ok THEN Begin(Find(0)) END;
    IF (status = Server.HasRoom) OR (status = Server.TimedOut) OR (status = Server.Lost) THEN status := Server.Ok END
  END
RETURN status
END main;
END Main.
```

`Next` gives `HasRoom` with the same request, once, when you can call `Write` with the same `piece` and `at` again. That is soon if `Write` stopped only
to let the others have their turn, which it does after 128 KiB. `Next` also gives it when the client has gone, and then `Write` gives `Lost`, so whatever you keep for him is always given back. `Id(request)` is the number to find it by: all copies of a
request have the same. [`examples/pieces`](examples/pieces/src/Answers.ob) sends answers of any length to many at once in this way, and makes each piece when it is its turn.

Nobody can take a part for the whole. `End` after a `Write` that did not take all gives `Unfinished`, and the connection ends without the end of the
answer, so that the client knows. Something else than the rest of the last piece gives `InvalidState`. `Abort` gives an answer up on purpose. Only
a client of HTTP/1.0 cannot tell if you did not say the length.

Somebody who takes nothing for `writeMillis` ends with his own connection, and all others go on. Until then he holds the 96 KiB of
his connection and the one piece that you keep for him.

### In front of the internet

Two things a server on the internet needs are not here: TLS, and a limit for the connections of one address, since the server is not told
where a connection comes from. So put a reverse proxy in front, on the same computer. It has to

- end TLS, with the certificate, and pass plain HTTP/1.1 on to `127.0.0.1` and your port;
- pass on the `Host` that the client sent;
- limit the time for a head, the size of a body, and the connections and requests of one address;
- refuse what it does not understand, and not guess.

Then tell the server what it is called outside:

```oberon
options.hosts := "tide.example";                (* what the proxy passes on as Host *)
options.origins := "https://tide.example";      (* where your own pages are from *)
```

### What a stranger can do to it

| Somebody | Then |
| --- | --- |
| sends a head byte by byte | 408 after `headMillis`, however steadily it comes |
| sends a body slowly | 408 when less than `leastRate` came in one `bodyMillis` |
| takes an answer slowly or not at all | The connection ends when less than `leastRate` left in one `writeMillis`. The others go on, except while you call `WriteAndWait` |
| opens connections and says nothing | Whoever has been idle longest makes room for a new one, after 1 s at the earliest |
| **keeps all `maxConnections` busy** | **Nobody else gets in meanwhile.** One client is enough for that, so use a proxy that limits them |
| sends a huge head or body | 414, 431 or 413 as soon as it is too long, or at once if `Content-Length` says so. All bodies together take at most `maxConnections` times `maxBody` of memory |
| sends many requests without waiting for the answers | They are read and answered one after the other. What comes later waits in the system |
| hides a second request in the first | `Content-Length` with `Transfer-Encoding`, two lengths, a line that ends with LF alone, a blank before a colon and a folded line get 400, and the connection ends |
| sends a path with bad UTF-8, `%2F`, `%5C`, `%00`, or `..` above the root | 400. Other control characters can stand in `request.path` with an escape, so do not print it as it is |
| gives the server a name of his own, or sends a form from a page of his | 421 and 403, see above |

The work for a request grows with its length and no faster.

## Ask a server

```oberon
IMPORT Client := HTTP.Client, M := HTTP.Message;
VAR c: Client.Client; options: Client.Options; request: Client.Request; answer: Client.Answer; status: INTEGER;

status := Client.Fetch("http://localhost:8080/tide?day=1", answer);     (* one call, one connection *)
IF status # Client.Ok THEN report := answer.why
ELSIF answer.code = 200 THEN page := answer.body END;

Client.Defaults(options); options.timeoutMillis := 5000;                (* several calls over one connection *)
status := Client.Open(c, options);
status := Client.Post(c, "http://localhost:8080/tide", "application/json", BYTES("{}"::bytes), answer);
status := Client.Save(c, "http://localhost:8080/chart.pdf", "chart.pdf", answer);

request.method := "DELETE"; request.url := "http://localhost:8080/tide/7";
status := M.AddSecret(request.headers, "Authorization", "Bearer ...");
status := Client.Send(c, request, answer);
request.method := "GET"; status := Client.SaveTo(c, request, "tide.txt", answer);     (* with its headers, into a file *)
Client.Close(c)
```

- **`Ok` means that a whole answer came**, whatever its code: 404 is `Ok`, look at `answer.code`. The exceptions are `Save` and
  `SaveTo`, which promise a file: any code outside 200 to 299 gives `NotSaved`, and `answer.body` has the server's words. The file is replaced
  in one step at the end, and stays as it was after any other status. 206 is a part that nobody asked for, so it is `NotSaved` too.
- **`answer.mayBeCut`** is TRUE if the server did not say how long the body is. It may have been cut off. `Save` then gives `Lost`,
  unless `allowUnknownLength` is set.
- **`answer.why`** is one sentence about what went wrong, safe to print, and empty after `Ok`. `Describe(status)` says less.
- **`https://` works like `http://`**, see [below](#https). Over `http`, `Authorization`, `Cookie` and what you add with `M.AddSecret` go
  only to this computer, else you get `NotEncrypted`; `allowUnencryptedPassword` changes that. "This computer" is judged by the address
  that is connected to, not by the name.
- **`HostsUnreadable`** means that `/etc/hosts` is there but cannot be read. It might block or redirect the name, so nobody is asked.
- **Redirects** are followed for GET and HEAD without a body, at most 5. For other requests the 3xx is the answer. Credentials go on
  only to the same scheme, host and port. A `Location` with a host that a browser would first repair, such as `https:evil.example` or
  `http://%65vil.example/`, gives `Corrupt`.
- **Nothing is sent twice**, except a GET or HEAD that met a kept connection which the server had just closed, before one byte
  of an answer. `answer.sentTwice` says so. For others you get `OutcomeUnknown`: the server may have acted on it.
- **Every call ends.** `timeoutMillis` (30 s) is for each call, with the lookup, connecting and all redirects. A longer transfer goes on
  as long as `leastRate` (1 KiB a second) moves in each such time. Only bytes that a size limit counts can extend a call. So a server that falls
  silent is noticed after less than twice `timeoutMillis`, and the longest call follows from the size limits: `maxBody` (8 MiB after
  decoding) and `maxSave` (4 GiB) divided by `leastRate`, which is 2.3 hours for a whole body.
  **You must be back within 5 s? `options.longestMillis := 5000`**: the call ends after this long, whatever moves. It is `Unlimited` by default.
- **A large upload over a slow line** may need a larger `timeoutMillis`: its last bytes, up to 4 MB on Linux, wait in the system when the client
  has written everything, and until the answer comes nothing more moves that the client could count.
- Always call `Defaults` first: `Open` refuses options that were never filled.
- **URLs** are taken as people paste them: `[ ] | ^` are escaped for you, and in the query also `` ` { } `` and the backslash. Blanks
  and other characters outside ASCII you escape yourself, with `URI.Percent`. A user or password in a URL is refused.
- Copies of a `Client` share its one connection. Make one call at a time.
- The proxy settings of the environment are not read. Responses are not unpacked, and none is asked for packed.

**Use Oberon 1.3.0 or later.** With 1.2.0 a server that is open to the network does not start on Linux: `Open` gives `PortTaken`.

On Linux a program that uses `HTTP.Client` or `HTTP.Server` needs `--crt -l c` in `oberon build`, since the random numbers come from the C library there. macOS needs no such flag.

### https

```oberon
status := Client.Fetch("https://tide.example/today", answer);
IF status = Client.NotTrusted THEN report := answer.why END      (* The certificate of CN=tide.example expired at 2026-11-02T10:00:00Z, and ... *)
```

The server has to prove with its certificate that it is the host of the URL, a name or an address, before a byte of your request leaves. **There is no
way to turn that off.** Three things follow that you should know:

- **What somebody added to the keychain of macOS is not seen**, such as the authority of your company. Put it into `options.roots`.
- **Whether a certificate was revoked is not checked.**
- **A server that has nothing newer than TLS 1.2 cannot be reached.** You get `OldProtocol`.

Trusted are the authorities in the system's file, `/etc/ssl/cert.pem` on macOS and mostly `/etc/ssl/certs/ca-certificates.crt` on Linux, and those
in `options.roots`:

```oberon
IMPORT Certificates := TLS.Certificates;      (* put @oberon/tls into your dependencies *)

Client.Defaults(options); status := Certificates.LoadFile("company.pem", options.roots, errorAt);
options.trustSystem := FALSE;                 (* only if nobody but your own authority may count *)
status := Client.Open(c, options);
```

`trustSystem := FALSE` without any `roots` is refused by `Open`, so a file that failed to load cannot go unnoticed.

| Status | What it means |
| --- | --- |
| `NotTrusted` | The certificate does not prove it. `answer.trust` says why, as `Certificates.WrongHost`, `Expired`, `NotYetValid` or `UnknownIssuer`, and `answer.why` with names and dates |
| `NotSecure` | The connection could not be protected: the server does not speak TLS, broke off, or did not prove that the certificate is its own |
| `OldProtocol` | The server has nothing newer than TLS 1.2 |
| `NoSystemRoots` | The system's file was not found or cannot be read. Install it, often the package `ca-certificates`. This comes also when `roots` has some, because you asked for both: `trustSystem := FALSE` is the way to your own roots alone |

- **Redirects** go from `http` to `https`, and never back: that gives `NotEncrypted`. Another host has to prove itself anew.
- **A body without a length** is whole only if the server ends TLS properly, and then `mayBeCut` is FALSE. A connection that is just cut gives `Lost`.
- The time for a call covers this too. `HTTP.Server` has no TLS, and a program that is only a server does not carry any.

## Both sides of a connection, without the connection

`HTTP.ClientProtocol` and `HTTP.ServerProtocol` hold a whole HTTP conversation: bytes in, bytes out. They know no
socket, no clock and no file, so they work over anything that carries bytes in order, and can be tested without a network.
They use the heap; module `HTTP` below does not. `HTTP.Client` and `HTTP.Server` move the bytes over TCP.

```oberon
IMPORT P := HTTP.ServerProtocol, M := HTTP.Message, Bytes;
VAR s: P.Session; setup: P.Setup; request: M.Request; headers: M.Headers; body: Bytes.Range;

setup.maxBody := 1048576; setup.hosts := "localhost:8080 127.0.0.1:8080 [::1]:8080";
setup.origins := "http://localhost:8080 http://127.0.0.1:8080 http://[::1]:8080";
status := P.Open(s, setup);

(* Whenever bytes have arrived in data: *)
REPEAT
  P.Feed(s, data, at, count - at, used, body); INC(at, used)      (* body: which of them belong to the body *)
UNTIL (at = count) OR (used = 0);                                 (* 0: the rest belongs to the next request *)

(* Then do what Step says: *)
IF P.Step(s) = P.Ready THEN
  status := P.GetRequest(s, request);
  status := M.Add(headers, "Content-Type", "text/plain");
  status := P.Reply(s, 200, headers, BYTES("hello"::bytes))
ELSIF P.Step(s) = P.Sending THEN
  P.Output(s, data, count);        (* write them, then say how many are gone: *)
  P.Sent(s, written)
END
```

| `Step` | What to do |
| --- | --- |
| `Ready` | The client may `Ask`. The server has a request: `Reply`, or `Start`, `Write` and `End` for a body in pieces |
| `Sending` | Write what `Output` gives, and `Feed` what arrives meanwhile. For a long body the server has `Rest`, which copies less |
| `Waiting` | `Feed` what arrives. `Ended` if the other side has closed, `Stop` if the time is over |
| `Writing` | The server only: `Write` the next piece of the body, or `End` |
| `Over` | Close the connection |

What both make sure of:

- **One meaning for the end of a message.** Content-Length together with Transfer-Encoding, two lengths, a line that ends
  with LF alone, a blank before a colon and a folded line are refused in requests and in answers, by the same code. The
  server answers 400 or a closer code, and the connection ends. One empty line before a request is forgotten, as RFC 9112 asks, and a
  second one gets 400.
- **Answers stay with their request.** Bytes that nobody asked for end the connection, and so does an answer that came
  before the request was out.
- **Nothing can be slipped in.** Methods, hosts, targets, header names and values are checked before anything is sent. `Host`,
  `Connection`, `Content-Length`, `Transfer-Encoding` and the like are set for you and refused in `M.Add`.

What the server gives to the program:

- `request.path` is decoded and has no `.` or `..` in it; `request.target` is what was sent. A path with an encoded slash or
  backslash, NUL or bad UTF-8, or one that climbs above the root, gets 400 before the program sees it. So does a query with
  bad escapes. `M.Query(request, "day", value)` finds a value in the query by its name.
- With `setup.origins`, a request that could change something from a web page of another origin gets 403.
- With `setup.hosts`, a request for any other host gets 421. A web page from elsewhere cannot reach a server on this
  computer by giving its own name the address 127.0.0.1.
- `request.host` is the host the request is for. It comes from a target such as `http://tide.example/x`, which proxies send,
  else from the `Host` field. `setup.hosts` judges it.
- `Expect: 100-continue` is answered. A client of HTTP/1.0 gets no such word and no chunks, and is told when the connection stays.
  Other versions get 505.
- An offer to change the protocol, as `curl --http2` makes, is passed over: the answer is HTTP/1.1, and 101 is never sent.
  The `Upgrade` field stays in `request.headers`.
- After `SetTime` every answer has a `Date`. An answer to HEAD is the one to GET without its body.

What the client gives to the program:

- `Status` is `Ok` when the whole answer is here, whatever its code. `answer.code` is the code.
- `answer.mayBeCut` is TRUE if nothing said how long the body is. It ended with the connection, and may have been cut off.
- `OutcomeUnknown` for anything but GET and HEAD that has begun to leave and got no answer: the server may have acted on it.
  `MayRepeat` is TRUE only for a GET or HEAD that met a kept connection which the server had just closed.
- Answers below 200 are passed over, as many as fit into 64 KiB together. 101 is refused, because nothing asks for another protocol.
- An answer may have a head of 65,536 bytes, and a body of `request.maxBody` bytes.

`HTTP.Message` has the values that both share: headers, requests, answers and dates. Header values are ASCII when they are sent.
What arrives is read as UTF-8 if it can be, else each byte is one character.

## Without a heap

Module `HTTP` alone reads requests and writes answers in arrays of yours. This program compiles with `--heap none`, and says nothing if
all is well:

```oberon
MODULE Main;
(* Reads one request and writes one answer, both in memory, without a heap. *)
IMPORT HTTP, Bytes, IO;

PROCEDURE Parse(request: ARRAY OF BYTE; VAR p: HTTP.Parser): BOOLEAN;
VAR at, used, event: INTEGER; body: Bytes.Range;
BEGIN
  ASSERT(HTTP.Reset(p, 1000)); event := HTTP.NeedMore;   (* at most 1000 bytes of body *)
  WHILE (at < LEN(request)) & ((event = HTTP.NeedMore) OR (event = HTTP.Headers) OR (event = HTTP.Body)) DO
    event := HTTP.Feed(p, request, at, LEN(request) - at, used, body); INC(at, used)
  END
RETURN HTTP.Complete(p)
END Parse;

PROCEDURE main(): INTEGER;
VAR p: HTTP.Parser; w: HTTP.Writer; target: Bytes.Range; path: ARRAY 100 OF BYTE; answer: ARRAY 200 OF BYTE; n: INTEGER;
BEGIN
  ASSERT(Parse("GET /health HTTP/1.1\r\nHost: a\r\n\r\n"::bytes, p));
  ASSERT(HTTP.Target(p, target) & HTTP.Copy(p, target, path, 0) & (target.count = 7) & (path[1] = ORD("h")));

  ASSERT(HTTP.StartFixed(w, 200, 3, FALSE) = IO.Ok); ASSERT(HTTP.EndHeaders(w) = IO.Ok);
  ASSERT(HTTP.Pull(w, answer, 0, LEN(answer), n) = IO.Ok);     (* the head: send answer[0 .. n - 1] *)
  ASSERT(HTTP.Write(w, "ok\n"::bytes, 0, 3, n) = IO.Ok);
  ASSERT(HTTP.Pull(w, answer, 0, LEN(answer), n) = IO.Ok);     (* the body *)
  ASSERT((n = 3) & (HTTP.EndResponse(w) = IO.Ok) & HTTP.Sent(w))
RETURN 0
END main;
END Main.
```

The next sections have the rules.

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
shows successful progress. Handle errors as described below.
[`tests/http/Loopback.ob`](tests/http/Loopback.ob) does it with sockets.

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
KeepAlive is TRUE unless Connection includes close; for HTTP/1.0 only if it includes keep-alive.
Metadata is available after Headers and remains available through Done.

## Limits and grammar

| Resource | Bound |
| --- | --- |
| Head including request line and all CRLFs | 16,384 bytes, or 1 to 65,536 with `LimitHead`. One line may fill it |
| Head fields | As many as fit into the head |
| Decoded body | Caller-supplied at reset |
| What stands beside the sizes of the chunks: extensions, and zeros before a size, in the whole body | As many bytes as the head |
| Trailer section including its terminating CRLF | As many bytes as the head |

The parser owns fixed storage for the head, the places of the fields
and scalar state. Reset rewinds cursors. It does not erase old memory.
The parser retains no caller buffer or body and creates no per-request
queue.

This is a strict subset of [RFC 9112](https://www.rfc-editor.org/rfc/rfc9112.html)
for an origin server. A target is a path with a query, the same after `http://` or `https://` and a host, or `*` for OPTIONS.
`HTTP.Authority` gives the host of the second form, and the server must then ignore the Host field.
A single Host is required, except that a request of HTTP/1.0 may have none: `HTTP.IsOld` tells which it is. Authorities accept DNS labels, also with underscores, dotted IPv4 or
bracketed IPv6 with an optional decimal port. Request targets retain escapes. The characters `[ ] | ^`, and in the query
also `` ` { } `` and the backslash, are accepted as browsers send them.
The server must still authorize the host and route. CONNECT is unsupported. An Upgrade field is an offer that
changes nothing: it stays among the headers. No automatic 100 Continue response is sent.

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
| StartOpen(w, status) | For a client of HTTP/1.0, which knows no chunks: no length, and the body ends with the connection. |

Use final status codes 200–599, excluding 205. For 204 and 304 only
StartEmpty is supported. Unlisted codes have an empty reason phrase.
Pass TRUE for close to emit Connection: close. A request that forbids
reuse must be answered with close set. A client of HTTP/1.0 that asked for keep-alive is told with
AddKeepAlive(w), before EndHeaders(w). The caller must actually close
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
   SkipBody(w, count) says that you send the next bytes of a fixed body
   yourself, from your own array. They need no copy in the writer.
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
refusals are distinct from IO results.

An event-driven server should limit work
per turn and resume the same cursors after readiness.

## Speed

`HTTP.Server` on Linux x86-64 (Intel Core i9-9980HK), one process, with `-O` and at the lowest priority of a computer that had two
processes waiting for each of its processors, with an earlier state of this version. So these are no records, but show how it goes on with the number of clients. The program
that asks ran on the same computer, and each client asked again as soon as it had its answer:

| Clients at once | Answer | Answers a second | Half of them within | 99 of 100 within | Memory |
| --- | --- | --- | --- | --- | --- |
| 1 | 12 bytes | 1,965 | 0.4 ms | 3.4 ms | 3 MB |
| 100 | 12 bytes | 1,411 | 68 ms | 126 ms | 5 MB |
| 1,000 | 12 bytes | 1,231 | 735 ms | 1.3 s | 24 MB |
| 10,000 | 12 bytes | 1,088 | 9.3 s | 9.6 s | 216 MB |
| 1 | 1 MiB | 40 | 24 ms | 39 ms | 4 MB |
| 100 | 1 MiB | 41 | 2.4 s | 2.5 s | 6 MB |
| 1,000, each time a new connection | 12 bytes | 978 | 1.0 s | 1.3 s | 101 MB |

One process uses one processor. On an Apple M1, also busy with other things, the server itself took 51 to 58 µs of processor time for each
answer of 12 bytes over a kept connection, and 1.6 to 2.0 ms for one of 1 MiB. A call of `HTTP.Client` over `https` with a new connection each time took 58 ms of processor time there,
against 0.35 ms over `http` with a kept one.

## Running the tests

```sh
git clone https://github.com/frogfishio/oberon-http.git
cd oberon-http
gritpack sync
oberon run --release --member tests/http
oberon run --release --member tests/protocol
oberon run --release --member tests/growth
oberon run --release --member tests/reader
oberon run --release --member tests/client
oberon run --release --member tests/server
```

Exit status 0 means that every test passed. A failure names the line that failed. The tests of the client
and the server open connections on this computer only: at most 75 at once, nearly all of them empty, and one that has the system hold what it can for
a client who does not read, 1 MiB at most on macOS and 12 MiB on Linux. On Linux add
`--crt -l c` to `oberon run`.

Four more tests put modules of their own in the place of some of `@oberon/stdlib`. Clone `oberon-crypto`, `oberon-dns`, `oberon-encoding`, `oberon-stdlib`,
`oberon-tls` and `oberon-uri` next to this repository and run `gritpack workspace init` in the folder that holds them all. Then copy the modules over
those with the same names in `oberon-stdlib/src`, copy the test over the `Main.ob` of its package, run it in the folder that holds them all, as
`oberon run --release --member oberon-http/tests/server`, and put the old files back. After `Door.ob` also delete `oberon-stdlib/src/Host`, which the
standard library does not have.

| Test | Copy it over | Copy to `oberon-stdlib/src` |
| --- | --- | --- |
| `examples/pieces/Test.ob` | `examples/pieces/src/Main.ob` | `tests/server/stdlib/Net` |
| `tests/server/Slow.ob` | `tests/server/src/Main.ob` | `tests/server/stdlib/Net` |
| `tests/server/Door.ob` | `tests/server/src/Main.ob` | `tests/server/door/Host` and `tests/server/door/Net` |
| `tests/client/Upload.ob` | `tests/client/src/Main.ob` | `tests/client/stdlib/Net` |

- `examples/pieces/Test.ob` sets 3 strangers on that example who ask for a long answer and read none of it. A visitor who comes meanwhile has
  his answer within a second, and when the strangers leave, their places are free again.
- Here and in `Slow.ob` and `Upload.ob`, the other `Net.TCP` takes only so much at a time, so that the system need not hold tens of megabytes for
  somebody who does not read.
- `Door.ob` opens no connection at all: its visitors exist only in the program, some of whom hang up before they are let in, and the system runs out
  of file handles or memory whenever the test wants.

`tests/growth` measures that four times as much from a stranger takes four times the work.

Tested on macOS arm64 with Oberon 1.3.0 and 1.3.1, and on Linux x86-64 with Oberon 1.3.1.
