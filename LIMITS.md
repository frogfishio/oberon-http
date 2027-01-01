# HTTP limits

## integer-range

- Value: 9223372036854775807, 10
- Why: Content lengths are represented by signed 64-bit `INTEGER` values. Decimal accumulation must stop before overflow, otherwise an oversized declared body could appear small.
- At the limit: A length beyond the representable maximum returns `TooLarge` rather than wrapping.

## host-syntax

- Value: 3, 4, 8, 63, 253, 255, 65535
- Why: IPv4 octet digit count and value, IPv6 group counts, DNS name and label lengths, and port numbers follow their respective wire and authority syntax; accepting larger values would produce an invalid host for downstream consumers.
- At the limit: After an optional final dot is removed, a dotted all-numeric host must be strict four-octet IPv4. Each octet has one to three decimal digits, no leading zero unless it is zero, and a value at most 255. This intentionally excludes abbreviated numeric addresses to avoid ambiguity; DNS-style label checks are not a full DNS validator. Invalid authority syntax is rejected; IPv4 octets and ports at their maximum remain valid.

## switching-accept

- Value: 28, 27, 26, 4, 129
- Why: The complete 101 response is exactly 129 bytes, so writer storage must fit all of it before publication. A WebSocket accept value encodes 20 bytes as 28 Base64 characters with one final padding character and two zero pad bits. Enforcing its canonical shape prevents response-header injection and ambiguous encodings.
- At the limit: A different length is `InvalidRange`; invalid alphabet, padding or pad bits are `Malformed`; a backing buffer shorter than 129 bytes is `TooLarge`. Both leave the writer unchanged.

## chunk-size-radix

- Value: 16
- Why: HTTP chunk sizes are hexadecimal. Checking against the caller's remaining body allowance before multiplying by the radix prevents a large chunk from overflowing or exceeding that allowance.
- At the limit: A chunk exceeding the remaining body allowance returns `TooLarge`; an exactly fitting chunk is accepted.

## header-terminator

- Value: 2, 4
- Why: Every HTTP header block ends in a CR LF pair. Each added field also needs four wire bytes for colon, space and its CR LF. Reserving the final pair and checking each field overhead ensures the delimiter still fits.
- At the limit: Optional headers that would consume the reserved space return `TooLarge` without being appended.
