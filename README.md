# VjlInflate: a verified DEFLATE decoder

`inflate!(buf, nin)` decodes the raw DEFLATE stream (RFC 1951) held in `buf[1:nin]` and
writes the output after it. On success it returns the output length, which matches
`inflate_valid_size`, and the output bytes match `inflate_result` in [src/Spec.jl](src/Spec.jl).
On invalid input, or when the output does not fit, it returns `-1`. The contract assumes
`length(buf) < 2^56`. [VJL](https://github.com/Verified-Julia/Vjl) checks the proof of the
contract for every input.

```julia
using VjlInflate

stream = UInt8[0x4b, 0x4c, 0x4a, 0x06, 0x00]
buf = [stream; zeros(UInt8, 3)]
n = inflate!(buf, length(stream))
String(buf[length(stream)+1:length(stream)+n])     # "abc"
```

## Testing and verifying

```sh
scripts/install-vjl.sh
julia --project -e 'using Pkg; Pkg.instantiate(); Pkg.test()'
```

The script clones VJL into `.vjl/` and installs it there, with Lean and the Mathlib modules
that the proofs import. `scripts/install-vjl.sh REVISION` switches that clone to another
revision. To use another installation of VJL instead, put its `vjl` on `PATH` or name it in
the environment variable `VJL`. Using the decoder needs neither VJL nor Lean, only the small
Julia package `VJLContracts`, which `Pkg` takes from VJL's repository.

`Pkg.test()` compares the decoder with zlib on compressed and on damaged streams, then runs
`vjl verify --package` and checks that the running process calls the verified method. The
verdict takes about three minutes on a large machine. For the verdict alone, or for one proof
module:

```sh
.vjl/bin/vjl verify --package .
.vjl/bin/vjl check --package . src/Decoder.jl --module VjlInflate.LittabP
```

## Speed

Silesia corpus, raw deflate at zlib levels 1 and 6 and libdeflate level 12; MB/s of output on
one pinned core of a Ryzen 9 5950X with Julia 1.13.4, best of 15 runs, all decoders measured
in the same process on 16 December 2026. The other decoders are zlib 1.3.2, libdeflate 1.27
and isa-l at commit 5f6e817.
[benchmark/](benchmark/README.md) holds the program and the
[result of every stream](benchmark/results/2026-12-16-ryzen-9-5950x.tsv).

| | zlib | libdeflate | isa-l | VjlInflate |
| --- | ---: | ---: | ---: | ---: |
| all 36 streams | 557 | 1358 | 1218 | 1299 |
| all files, zlib -1 | 528 | 1285 | 1150 | 1274 |
| all files, zlib -6 | 565 | 1397 | 1255 | 1332 |
| all files, libdeflate -12 | 581 | 1398 | 1254 | 1292 |
| dickens, zlib -6 | 467 | 1359 | 1231 | 1490 |
| mozilla, zlib -6 | 493 | 1069 | 987 | 1089 |
| mr, zlib -6 | 498 | 1308 | 1135 | 1304 |
| nci, zlib -6 | 1436 | 4972 | 4280 | 3325 |
| ooffice, zlib -6 | 341 | 762 | 718 | 854 |
| osdb, zlib -6 | 580 | 1402 | 1166 | 1049 |
| reymont, zlib -6 | 561 | 1836 | 1664 | 1832 |
| samba, zlib -6 | 705 | 1873 | 1608 | 1616 |
| sao, zlib -6 | 395 | 647 | 562 | 599 |
| webster, zlib -6 | 533 | 1663 | 1501 | 1545 |
| x-ray, zlib -6 | 314 | 610 | 559 | 658 |
| xml, zlib -6 | 1113 | 3617 | 3146 | 2796 |

Over all streams VjlInflate is 7% faster than isa-l, 2.3 times as fast as zlib and 4% slower
than libdeflate. It beats libdeflate on 16 of the 36 streams, among them all of dickens and
ooffice, and isa-l on 27. It loses most on nci and xml, whose long matches mostly need the
two-lookup path, and on osdb and samba, which are three quarters literals: a uniform entry
spends about 38 instructions on a literal where libdeflate spends about 10. A second run
gave the same totals to within 1 MB/s.

## Specification

[src/Spec.jl](src/Spec.jl) is a state machine over bit positions. The state `h` is `-1` between
blocks, `-2` after the final block, and otherwise the header position of the current block.
Each step returns the next position, the next state, and what to emit: a literal, a match,
a stored copy, nothing, done, or an error. Huffman decoding follows the RFC literally. At
code length `n`, find the symbol whose canonical code equals the next `n` bits read most
significant bit first. Code-length rules follow zlib and puff. An incomplete code is allowed
only when every length is at most 1. The code-length code must be complete. End of block
must have a code.

Every spec function is total in VJL's syntactic sense. Guarded indexing and literal divisors
are total, so `inflate_byte` and `inflate_table` index under a guard. Header fields and extra
bits are read with the contract library's `lsb_bits(d, p, n)`, the `n` bits from position
`p` on, least significant first; `inflate_code_bits` reads a Huffman code from the same bits
most significant first. A step returns a named tuple `(next, block, kind, arg1, arg2)`, and
a decoded symbol is `(sym, len)`, so the spec reads `s.kind` and `t.len` instead of
positional fields.

## Proof structure

| File | Content |
| --- | --- |
| `Bits.lean` | the spec's `lsb_bits` as the library's `streamBits`, bit windows, u64 shift/or/and lemmas |
| `Huffman.lean` | the impl's canonical decoder `idec` equals the spec's `huff_decode` |
| `Tables.lean` | entry encodings, loop invariants for the table builders, bit-field lemmas |
| `Copy.lean` | the LZ77 list model `lzc`, equal to the spec's `inflate_repeat` |
| `Semantics.lean` | one spec step per decoded symbol; the relation `Rel` between decoder states |
| `ClSem.lean`, `ClSteps.lean` | the spec's code-length decoder, step by step; the `inflate_lens!` invariants |
| `DynSem.lean`, `DynSteps.lean` | the spec's code-length list and header fields, read from the bit window |
| `Steps.lean` | the decoder's bit window and one spec step per literal, length or failure |
| `Stored.lean`, `Top.lean` | stored blocks, and the steps of the top-level block loop: headers, block ends, failures |
| `Main.lean` | the fixed code lengths and the invariants of `inflate!`'s table setup loops |
| `Program.lean` | every helper's contract and loop invariant |
| `*P.lean`, `Refill.lean`, `Load.lean`, `Counts.lean`, `Sort.lean`, `Slow.lean`, `Misc.lean` | one module per function's obligations |
| `Accel.lean` | the fused entry `fuseU`, its form `fuseF` from the distance summaries `dd` and `ee`, invariants of the fast path's copy, table and run loops |
| `FastSem.lean` | what a fused entry means: one spec step for a literal, two for a fused match (`uni_entry`, `len_entry`), and the failure lemmas; bit-field normal forms for the entry fields |
| `DprepP.lean`, `FconstP.lean`, `FvalP.lean`, `LittabP.lean`, `LitcodeP.lean` | the one-pass literal and fused table builder; `LittabP` reuses the table builder's invariants and adds one: every slot of the fused table is `fuseF` of the literal table's current entry |
| `CopyUP.lean`, `UentP.lean`, `LentP.lean`, `RunP.lean`, `StepP.lean`, `FastP.lean` | obligations of the fast path's functions |
