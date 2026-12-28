# Limits

Most limits are options with a default, listed in the README under "Every wait has an end" and in `Client.Options`. You can set each of
them. This file lists the numbers that you cannot set, why they are there, and what happens when one is reached.

A stranger decides how long a head is, how many headers it has and how many clients come. So whatever a stranger can make
the library keep has an end, and only that.

| What | How much | Why, and what you lose | What happens then |
| --- | --- | --- | --- |
| Head of a request, `HTTP.MaxHead` | 65,536 bytes. `maxHead` sets any number up to that, 16,384 unless you say otherwise | A `Parser` needs no heap, so its room is part of it, and every connection has one. Four times what Node takes. You cannot serve a client that sends more | 414 or 431, and `NextRefusal` says why |
| Head of an answer that comes, `HTTP.MaxAnswerHead` | 65,536 bytes | The same for `Answer` | `TooLarge` |
| What stands beside the sizes of the chunks, and what follows the last one | as many bytes each as the head may have | Extensions and trailers are read and forgotten, but somebody could send them without end and no byte of a body. Nobody is known to use so many | 413, or `TooLarge` |
| Head of an answer that a `Writer` makes, `HTTP.MaxOut` | 8,192 bytes | A `Writer` needs no heap, and this is its only buffer. Many readers take no more: nginx, as a proxy, takes 4 or 8 KiB unless it is told otherwise. You cannot send more headers than that | `TooLarge`, nothing goes out, and you can still reply |
| Heads of all answers below 200 before the real one | together 65,536 bytes, as one head | A server could send them without end, and `HTTP.ClientProtocol` has no clock. It is room for 2,400 times `102 Processing`, so you lose a server that says more often than that it is still at work. In `HTTP.Client` they give no time either: only the body counts for `leastRate` | `TooLarge`, or `OutcomeUnknown` if the server may have acted |
| Refusals that wait for `NextRefusal` | 100 | Not every program asks for them, and strangers cause them. Of a flood you see the latest | The oldest is forgotten |
| Connections that wait in the system between two calls of the server | the system decides | The server asks for 4,096, and the system lowers that to its own number: 128 on macOS (`kern.ipc.somaxconn`), 4,096 on Linux (`net.core.somaxconn`) unless somebody has set another. If your program works for long between the calls and more than these arrive, the others come later | The client's system tries again after about 1 s, then after 2 more, and so on |
| A new connection keeps its place without a word | 1 s | When all places are taken, somebody idle makes room. Who has just come gets this time for the first byte | It may have to make room |
| A client may read its last answer | 2 s | Closing at once would tear the answer away from a client that is still sending | The connection ends |
| Pause after the system had no room for one more | 0.1 s | Without it the server would ask again and again and do nothing else. It costs a new client this time | It looks again |
| Clients that hung up before they were let in | 128 in one turn, and 128 in a row | See [below](#leavers-at-the-door). They cost nobody anything up to there | After 128 in a turn the others have theirs. The 129th in a row counts as a system without room, and new clients wait 0.1 s |
| Any time in ms | 2,147,483,647, or 24 days | What the system can wait for | `InvalidRange` |
| `leastRate` | 1,000,000,000 bytes a second | So that rate times time is a number of 64 bits. No line is that slow | `InvalidRange` |

There is no limit for the connections of one client, and that is a gap: one client can take all of `maxConnections`, 64 by default. The server
cannot set such a limit, because the library that it listens with does not say which address a connection comes from. Let a proxy do it.

When the system runs out of network memory for a moment, a healthy connection can be ended as if it had failed, because `Net.TCP.WriteSome` gives
the same `IO.Failed` for both; seen on macOS under `@oberon/websocket`, which reads that status in the same way, for 5 of 2,500 connections in a flood.

How many headers a head has, how long a line, a method or a header is, and how many connections a server has is not limited by a number of
its own. A header costs memory in proportion to its bytes, and those are counted.

Why 4,096: 1,000 clients came at once on Linux while the server was busy, four runs each, on a computer with much other work.

| The server asks for | Connected at once | First answer | Last answer |
| --- | --- | --- | --- |
| 128 | 129 | 0.03 to 0.15 s | 1.8 to 2.7 s |
| 4,096 | 1,000 | 0.2 to 0.3 s | 1.1 to 1.9 s |

Nobody was refused in either case. The first answer comes later because the server lets everybody in before it answers.

`MaxOut` is also the size of the pieces in which a body leaves that you give to `Write`. A body for `Reply` leaves in larger ones. Measured on a Mac with 192 MiB sent in answers of 64 MiB, best of three:

| Size of a piece | Processor time |
| --- | --- |
| 4 KiB | 7.6 s |
| 8 KiB | 7.1 s |
| 16 KiB | 6.6 s |
| 64 KiB | 6.9 s |

So 8 KiB is where a larger one stops to be worth its place in every connection. Requests with a short answer took the same with all four.

The rest of this page has all the numbers in `src` that something is held against, also those that nobody can meet, with the reason for each.

## fixed-by-the-standards
- Value: 2, 3, 4, 7, 8, 9, 12, 16, 24, 63, 100, 200, 253, 255, 300, 599, 1024, 65535, 9223372036854775807
- Why: RFC 9110, 9112 and 3986, the names of hosts and the systems fix them: how long the first line of an answer is before its reason,
  which codes there are and what each hundred means, digits of a length in tens and sixteens, the parts of an address, the letters of a
  host name and of one part of it, which ports there are and which of them the system keeps for itself, the bytes of fixed headers, and
  the largest INTEGER. With any other number the result is wrong.
- At the limit: input that breaks one of them is `Malformed` or gets 400, a length that is no INTEGER 413, and an argument gives
  `InvalidRange` or `InvalidUrl`.

## head-that-comes
- Value: 65536, 2048, 4096, 8, 20
- Why: see the first two rows above. A field has 4 bytes at least, so a head of 65,536 bytes has 16,384 at most, and the place of
  every eighth is written down. No name that means something here is longer than 19 bytes.
- At the limit: 414 or 431, and `TooLarge` for an answer.

## head-that-leaves
- Value: 8192
- Why: see the table above.
- At the limit: `TooLarge`, and nothing goes out.

## defaults-of-the-client
- Value: 30000, 1024, 8388608, 4294967296, 5
- Why: `Client.Defaults` protects a program that asks servers it does not know: 30 s without 1,024 bytes a second, 8 MiB of a body in
  memory, 4 GiB in a file, and 5 times sent elsewhere. You can set each of them.
- At the limit: `TimedOut`, `TooLarge` or `TooManyRedirects`.

## defaults-of-the-server
- Value: 1048576, 64, 1024
- Why: `Server.Defaults` protects a program that answers strangers: 1 MiB of a body, 64 connections, which take 6 MiB, and 1,024 bytes a
  second. You can set each of them.
- At the limit: 413, a connection that waits for its turn, 408, or the end of the connection.

## rate-times-time
- Value: 1000000000, 1000, 1 s
- Why: a rate counts for a second and the clock in milliseconds, so one is multiplied by 1,000. The rate ends where this no longer fits
  an INTEGER with the longest time.
- At the limit: `InvalidRange` for a higher rate.

## refusals-that-wait
- Value: 100
- Why: see the table above.
- At the limit: the oldest is forgotten.

## foreign-text-in-a-log
- Value: 100
- Why: a sentence of `WhyRefused` has text that a stranger sent, and a log should not get a line of 64 KiB.
- At the limit: the text is cut after 100 characters and `...` follows.

## room-for-a-host
- Value: 300
- Why: the longest name of a host has 253 letters, and 6 more with its port. An address in brackets is shorter.
- At the limit: a longer one is no host and is refused.

## years-of-a-date
- Value: 253402300800, 2932897 days, 10, 30, 2
- Why: `Date` has four digits for the year, so 9999 is the last one. The text has 29 letters, and names of days and months three.
- At the limit: `FormatDate` gives an empty text.

## blocks-for-moving
- Value: 64, 256, 4096, 8184, 16384, 4194304
- Why: bytes are moved in blocks: 16,384 are read at once. A body of up to 4 MiB is copied whole into one array that all connections of
  a program share, and sent from there, because one large copy costs far less than one for each byte. 8,184 is what a `Writer` takes at once in every form.
  An array is cleared each time it is used, so small things have a small one, which most requests get by with: 256 bytes for a word or a
  header, and 4,096 bytes and 64 headers for a head.
- At the limit: nothing happens. The next block follows, or the larger array is used.

## turns-of-one-connection
- Value: 16, 64
- Why: one fast client could keep the server busy for itself. After 16 pieces the next connection has its turn, and after 64 of those the
  server looks at the clock.
- At the limit: nothing happens but that the others are served.

## leavers-at-the-door
- Value: 128
- Why: macOS makes the call that lets somebody in fail when he has hung up already, and it fails in the same way when the system has no room. After a
  failure the server asks for a file handle: if there is none, it makes room and pauses at once. If there is one, the next client has his turn at once.
  A lack of memory looks the same as a client who left, and it stays, so the server must stop asking some time. macOS lets 128 wait
  at each of the two addresses at which the server listens, so that many can leave together by accident at one of them, and 256 at both. That costs one pause.
- At the limit: the oldest idle connection goes, `NextRefusal` says that the system let nobody else in, and new clients wait 0.1 s. So somebody who
  comes and leaves without a pause, and for whom there is never anybody else in between, can make the others wait 0.1 s for each 129 times. Before that
  he costs nothing but the time for the calls. Somebody who comes in, or a moment without anybody at the door, ends the row.
  So one thing stays hidden: a system that turns each client away as he comes, though it still has file handles, looks like clients who left. macOS
  may do that when it has no memory for the network. As long as fewer than 129 come at a time, `NextRefusal` says nothing, and the clients see a
  broken connection.

## layout-in-memory
- Value: 2, 3, 8, 9, 17, 64
- Why: how a list of headers and the table of connections are kept: 9 bytes for each header, 8 places in a node, up to 64 headers in one
  step, 17 letters in the longest name that is reserved, and 2 addresses at which a server listens.
- At the limit: nothing happens. The table and the list grow.
