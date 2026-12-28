# Changelog

## 1.0.0

- The first version.
- `HTTP.Client`: get, post and send over `http` and `https`, with one kept connection, redirects, and a limit for time and size. An
  answer can go into a file, which is replaced only when all of it has come.
- `HTTP.Server`: one loop for many connections, on this computer only unless you say otherwise. Every wait has a limit. Answer now or
  later, with a file or in pieces. A request from a web page of another origin that could change something gets 403.
- `HTTP.ClientProtocol` and `HTTP.ServerProtocol`: both sides of a connection as bytes in and bytes out, for your own loop.
- `HTTP.Message`: headers, requests, answers and dates as plain values.
- `HTTP` and `HTTP.Answer`: parsers for requests and answers and a writer for answers, without a heap.
