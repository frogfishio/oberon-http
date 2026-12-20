# HTTP · current scope

The original source and tests are preserved in the [baseline archive](evidence/archive/).
The 0.1.0 candidate provides a bounded HTTP/1.1 origin-request parser and
response writer, with caller-owned transport and scheduling.

- [x] Reproduce request, response, ring, large-body and local-loopback cases,
  shared network-status remapping and independent mutations.
- [x] Verify the exact local capsule and heap-free installed consumer with a
  cold frozen restore against the pinned stdlib.
- [ ] Defer client protocol, TLS, routing, upgrades, tunnels and runtime
  adapter policy to separately scoped components.
