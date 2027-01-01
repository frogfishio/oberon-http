# HTTP · current scope

The caller-owned API awaits qualification. The transport, TLS, routing and handshake provider remain separate concerns.

## Oberon Patterns review

`StorageWriter` exercises the preflight and commit pattern: a response head or field either fits in caller storage or leaves it unchanged. It also checks retry after a wrong-sized backing array and chunk progress across output drains. Parser ranges and backing storage follow the live-prefix pattern.
