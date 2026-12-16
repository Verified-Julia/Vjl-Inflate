# Benchmark

`benchmark.jl` compresses every file of a directory in memory, at zlib levels 1 and 6 and, with
libdeflate, at its level 12. It checks that every decoder restores each file, then prints the
fastest of 15 runs as MB/s of output. The row `all` divides all output by the sum of the times.

```sh
julia --project=benchmark -e 'using Pkg; Pkg.instantiate()'
LIBDEFLATE=/path/to/libdeflate.so ISAL=/path/to/libisalwrap.so \
    taskset -c 5 julia --project=benchmark benchmark/benchmark.jl silesia --output results.tsv
```

`silesia` holds the twelve files of the
[Silesia corpus](https://sun.aei.polsl.pl/~sdeor/index.php?page=silesia). zlib comes with Julia.
`LIBDEFLATE` and `ISAL` are optional; a decoder without its library is left out. `ISAL` is the
wrapper `isal.c`, built against [isa-l](https://github.com/intel/isa-l) compiled with nasm
(`make -f Makefile.unx`):

```sh
gcc -O2 -shared -fPIC -Wl,-Bsymbolic -I isa-l/include benchmark/isal.c isa-l/bin/isa-l.a -o libisalwrap.so
```

CI does not run the benchmark: times on shared runners say little.

`results/` holds the tables, named by date and processor: the sizes in bytes of each file and
its stream, then MB/s for each decoder.
