# Planned memory transaction interface

**Status: planned specification for subsequent implementation.** The existing
I-cache and memory modules do not yet implement this interface. This document
defines a requester/responder boundary independent of processor pipelines.
Requesters may include an I-cache, future D-cache, or UART program loader;
responders may include backing memories or memory controllers.

## Channels and parameters

Two independent synchronous ready/valid channels carry requests and responses.
They support variable transaction latency, backpressure, and incrementing read
bursts. Both endpoints use the same clock; transfers occur on rising edges.

`DATA_WIDTH` is parameterizable in whole bytes; the initial intended width is
64 bits. A beat contains `DATA_WIDTH / 8` bytes. `LEN_WIDTH` is parameterizable
and must represent the required refill length minus one. It can encode burst
lengths from 1 through `2**LEN_WIDTH` beats. A 64-byte cache line on a 64-bit
interface requires `LEN_WIDTH >= 3` to encode eight beats.

Directions below are relative to the requester (R) and responder (M).

### Request channel

| Signal | Width | Direction | Purpose |
| --- | --- | --- | --- |
| `req_valid` | 1 | R → M | Request payload is valid |
| `req_ready` | 1 | M → R | Responder can accept the request |
| `req_addr` | 32 | R → M | Starting byte address |
| `req_write` | 1 | R → M | Read (`0`) or write (`1`) |
| `req_wdata` | `DATA_WIDTH` | R → M | Single-beat write data |
| `req_byte_en` | `DATA_WIDTH / 8` | R → M | Byte write-enable mask |
| `req_len` | `LEN_WIDTH` | R → M | Number of requested beats minus one |

All request signals except `req_ready` are driven by the requester. Write data
and byte enables describe writes; their values carry no write operation in a
read request.

### Response channel

| Signal | Width | Direction | Purpose |
| --- | --- | --- | --- |
| `resp_valid` | 1 | M → R | Response payload is valid |
| `resp_ready` | 1 | R → M | Requester can accept the response |
| `resp_rdata` | `DATA_WIDTH` | M → R | Returned read data |
| `resp_error` | 1 | M → R | Error associated with the response |
| `resp_last` | 1 | M → R | Final response beat of the transaction |

All response signals except `resp_ready` are driven by the responder.

## Handshake rules

- A transfer occurs on a rising clock edge when that channel's `valid` and
  `ready` are both asserted.
- A sender must not wait for `ready` before asserting `valid`.
- Once asserted, `valid` remains asserted until a successful transfer. The
  associated payload remains stable while `valid = 1` and `ready = 0`.
- The sender may change the payload following a successful transfer. Neither
  `valid` nor `ready` needs to deassert between consecutive transfers.
- Request acceptance and transaction completion are independent events. An
  accepted request may complete later; every response must correspond to an
  accepted request.
- Implementations must avoid combinational handshake loops between endpoints.

| Event | Condition sampled at a rising edge |
| --- | --- |
| Request acceptance | `req_valid && req_ready` |
| Response beat acceptance | `resp_valid && resp_ready` |
| Transaction completion | `resp_valid && resp_ready && resp_last` |

Payload comprises all fields on the channel other than `valid` and `ready`.
An asserted `resp_last` without a response handshake does not complete a
transaction.

## Reads and incrementing bursts

A read uses one request transfer with `req_write = 0`, followed by one or more
response transfers. `req_len = 0` requests one beat; `req_len = 7` requests eight.
For a successful read, the response contains `req_len + 1` beats, with
`resp_last = 1` on the final beat. Beat `i` reads starting at:

```text
req_addr + i * (DATA_WIDTH / 8)
```

The responder may introduce arbitrary gaps between valid response beats. Both
endpoints advance response-beat counters only on successful response handshakes.
The requester must not assume fixed latency or consecutive response beats.

For a **64-byte cache-line refill over a 64-bit interface**, send one request
with `req_addr = A`, `req_write = 0`, and `req_len = 7`. Accept eight response
beats corresponding to byte addresses `A`, `A+8`, `A+16`, `A+24`, `A+32`, `A+40`,
`A+48`, and `A+56`. Only the eighth response has `resp_last = 1`. This requires
one request handshake and eight response handshakes, regardless of intervening
stalls or gaps.

## Single-beat writes

A write request has `req_write = 1` and **must have `req_len = 0`**.
`req_wdata` carries the single beat, and `req_byte_en` selects the byte lanes
written. Every accepted write produces one completion response with
`resp_last = 1`; `resp_error` reports an error associated with that response.
`resp_rdata` is not meaningful for write acknowledgements. Acceptance alone is
not write completion. Multi-beat writes are outside the initial protocol scope.

## Initial restrictions and open decisions

- One synchronous clock domain.
- One outstanding transaction per interface; in-order response delivery.
- Incrementing read bursts and single-beat writes.
- Backpressure on both channels.
- No transaction IDs, transaction cancellation, or cache-coherence functionality.

An accepted transaction must complete even if the CPU subsequently redirects
instruction fetch. The requester handles obsolete fetch responses; the memory
responder does not depend on pipeline stall, flush, branch, or redirect signals.

**Finalize before implementation:** detailed address-alignment requirements,
byte-lane addressing conventions, error termination semantics (including burst
beat counts on errors), and reset behavior during outstanding transactions.
This specification does not select those policies or prescribe a reset
polarity or timing. In particular, normal successful-burst examples below do
not define how errors terminate bursts.

## Timing examples

Each row describes signals sampled at a rising edge. `—` means no valid payload
on that channel. Examples illustrate successful transactions (`resp_error = 0`)
and are not fixed-latency requirements. `V/R` columns show `valid/ready`.

### 1. Single-beat read

| Edge | Request V/R | Request | Response V/R | Response | Event |
| --- | --- | --- | --- | --- | --- |
| 0 | 1/1 | Read A, len 0 | 0/1 | — | Request accepted |
| 1 | 0/1 | — | 0/1 | — | Waiting |
| 2 | 0/1 | — | 1/1 | D0, last 1 | Beat accepted; complete |

### 2. Multi-beat read with gaps

| Edge | Request V/R | Request | Response V/R | Response | Event |
| --- | --- | --- | --- | --- | --- |
| 0 | 1/1 | Read A, len 2 | 0/1 | — | Request accepted |
| 1 | 0/1 | — | 1/1 | D0, last 0 | Beat 0 accepted |
| 2 | 0/1 | — | 0/1 | — | Gap; counter unchanged |
| 3 | 0/1 | — | 1/1 | D1, last 0 | Beat 1 accepted |
| 4 | 0/1 | — | 1/1 | D2, last 1 | Beat 2 accepted; complete |

### 3. Request-side backpressure

| Edge | Request V/R | Request | Event |
| --- | --- | --- | --- |
| 0 | 1/0 | Read A, len 0 | Hold valid and payload |
| 1 | 1/0 | Read A, len 0 | Hold valid and payload |
| 2 | 1/1 | Read A, len 0 | Request accepted |

### 4. Response-side backpressure

The request has already been accepted.

| Edge | Response V/R | Response | Event |
| --- | --- | --- | --- |
| 0 | 1/0 | D0, last 1 | Hold valid, data, error, and last |
| 1 | 1/0 | D0, last 1 | No beat acceptance or completion |
| 2 | 1/1 | D0, last 1 | Beat accepted; complete |

### 5. Single-beat write and acknowledgement

| Edge | Request V/R | Request | Response V/R | Response | Event |
| --- | --- | --- | --- | --- | --- |
| 0 | 1/1 | Write A, data W, byte mask M, len 0 | 0/1 | — | Request accepted |
| 1 | 0/1 | — | 0/1 | — | Waiting for completion |
| 2 | 0/1 | — | 1/1 | Ack, last 1; rdata ignored | Write complete |
