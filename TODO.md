# HTTP: what remains

- [ ] Client: send a file as the body.
- [ ] Client: the proxy settings of the environment.
- [ ] A change of protocol with 101, which WebSocket needs. The client refuses it, and the server passes the offer over.
- [ ] Compressed bodies, with a limit after unpacking.
- [ ] A server on `@oberon/async-io`, beside `HTTP.Server`, on `HTTP.ServerProtocol`.
- [ ] Server: a limit for the connections of one client. It needs the address of the client, see below.
- [ ] Server: `Net.TCP.Accept` gives the same status for a client that hung up before it was let in and for a system without room. The server asks
  for a file handle to tell them apart, and cannot do that for a lack of memory, see LIMITS.md#leavers-at-the-door. A status of its own would be better.
- [ ] 1.0.1, server: in `Wire.Accept` take only `IO.Failed` for a client that left. `Busy`, `Closed` and `InvalidRange` can only come from a mistake
  in the library, and `NextRefusal` should tell of them at once.
- [ ] Server: after an extra CR LF behind a body a resting client gets a 408 that it did not ask for after `headMillis`. A quiet end after
  `idleMillis` would be right.
- [ ] A healthy connection can be ended when the system is out of network memory for a moment, see LIMITS.md. That goes away with a repair in the
  compiler's runtime: the write should give `IO.WouldBlock`. It is noted there for Oberon 1.4.
- [ ] Server: the address of the client. The system gives it with each connection, but `Net.TCP.Accept` does not pass it on.
- [ ] Server: a clean end on Ctrl-C. Today a program cannot hear of a signal, so it ends at once and cuts off what it is
  sending. It needs something in Host that says "please stop".
- [ ] Server: `ReplyFile` for a part (`Range`) and for a file that has not changed (`Last-Modified`, `ETag`), and serving a folder.
- [ ] `HTTP.Internal.Flat` stands in for `Text.Encode`, `Text.Substr` and `Text.LowerASCII` of stdlib 1.0.0, which are slow. Measure again
  with 1.1.0 and take it out if it is not needed any more.
