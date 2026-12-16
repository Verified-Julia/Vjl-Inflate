# Copyright (c) 2026 Kamila Szewczyk
# SPDX-License-Identifier: AGPL-3.0-only

using Libdl, VjlInflate

include(joinpath(@__DIR__, "..", "test", "zlib.jl"))

const USAGE = """
usage: julia --project=benchmark benchmark/benchmark.jl CORPUS [--reps N] [--filter TEXT] [--output FILE.tsv]

Compresses every file of the directory CORPUS to raw DEFLATE and times the decoders on it.
LIBDEFLATE and ISAL name the shared libraries to compare with (see benchmark/README.md)."""

library(name) = haskey(ENV, name) ? dlopen(ENV[name]) : nothing

function libdeflate_compress(lib, data, level)
    compressor = @ccall $(dlsym(lib, :libdeflate_alloc_compressor))(level::Cint)::Ptr{Cvoid}
    out = Vector{UInt8}(undef, 2 * length(data) + 1024)
    n = @ccall $(dlsym(lib, :libdeflate_deflate_compress))(compressor::Ptr{Cvoid}, data::Ptr{UInt8}, length(data)::Csize_t,
                                                           out::Ptr{UInt8}, length(out)::Csize_t)::Csize_t
    @ccall $(dlsym(lib, :libdeflate_free_compressor))(compressor::Ptr{Cvoid})::Cvoid
    n == 0 && error("libdeflate did not compress the input")
    return resize!(out, n)
end

function libdeflate_decoder(lib)
    decompressor = @ccall $(dlsym(lib, :libdeflate_alloc_decompressor))()::Ptr{Cvoid}
    decompress = dlsym(lib, :libdeflate_deflate_decompress)
    return function (out, input)
        n = Ref{Csize_t}(0)
        status = @ccall $decompress(decompressor::Ptr{Cvoid}, input::Ptr{UInt8}, length(input)::Csize_t,
                                    out::Ptr{UInt8}, length(out)::Csize_t, n::Ref{Csize_t})::Cint
        return status == 0 ? Int(n[]) : -1
    end
end

function isal_decoder(lib)
    decompress = dlsym(lib, :isal_raw_inflate)
    return function (out, input)
        n = Ref{Csize_t}(0)
        status = @ccall $decompress(input::Ptr{UInt8}, length(input)::Csize_t, out::Ptr{UInt8}, length(out)::Csize_t,
                                    n::Ref{Csize_t})::Cint
        return status == 0 ? Int(n[]) : -1
    end
end

function fastest(decode, reps)
    decode()
    best = typemax(UInt64)
    for _ in 1:reps
        started = time_ns()
        decode()
        best = min(best, time_ns() - started)
    end
    return best / 1e9
end

function measure(decoders, data, input, reps)
    seconds = Float64[]
    for (name, decode) in decoders
        out = zeros(UInt8, length(data))
        decode(out, input) == length(data) && out == data || error("$name decodes the stream wrongly")
        push!(seconds, fastest(() -> decode(out, input), reps))
    end
    buf = [input; zeros(UInt8, length(data))]
    n = inflate!(buf, length(input))
    n == length(data) && view(buf, length(input)+1:length(buf)) == data || error("VjlInflate decodes the stream wrongly")
    push!(seconds, fastest(() -> inflate!(buf, length(input)), reps))
    return seconds
end

function arguments(args)
    options = Dict("--reps" => "15", "--filter" => "", "--output" => "")
    corpus = nothing
    k = 1
    while k <= length(args)
        if haskey(options, args[k]) && k < length(args)
            options[args[k]] = args[k+1]
            k += 2
        elseif corpus === nothing && isdir(args[k])
            corpus = args[k]
            k += 1
        else
            corpus = nothing
            break
        end
    end
    corpus === nothing && (println(stderr, USAGE); exit(2))
    return corpus, parse(Int, options["--reps"]), options["--filter"], options["--output"]
end

function main(args)
    corpus, reps, filter_text, output = arguments(args)
    libdeflate, isal = library("LIBDEFLATE"), library("ISAL")
    decoders = Pair{String,Any}["zlib" => Zlib.inflate!]
    encoders = Pair{String,Any}["zlib -1" => d -> Zlib.deflate(d, 1, 0), "zlib -6" => d -> Zlib.deflate(d, 6, 0)]
    if libdeflate !== nothing
        push!(decoders, "libdeflate" => libdeflate_decoder(libdeflate))
        push!(encoders, "libdeflate -12" => d -> libdeflate_compress(libdeflate, d, 12))
    end
    isal === nothing || push!(decoders, "isa-l" => isal_decoder(isal))
    names = [first.(decoders); "VjlInflate"]
    rows = [join(["file"; "encoder"; "bytes"; "compressed"; names], '\t')]
    total, bytes = zeros(length(names)), 0
    println("Julia $VERSION, zlib $(unsafe_string(Zlib.version())), $(first(Sys.cpu_info()).model); MB/s of output, best of $reps")
    println(rpad("file", 12), rpad("encoder", 16), join(lpad.(names, 12)))
    speeds(n, seconds) = round.(Int, n / 1e6 ./ seconds)
    for file in sort(readdir(corpus))
        isfile(joinpath(corpus, file)) && occursin(filter_text, file) || continue
        data = read(joinpath(corpus, file))
        for (encoder, encode) in encoders
            input = encode(data)
            seconds = measure(decoders, data, input, reps)
            total .+= seconds
            bytes += length(data)
            push!(rows, join([file; encoder; length(data); length(input); speeds(length(data), seconds)], '\t'))
            println(rpad(file, 12), rpad(encoder, 16), join(lpad.(speeds(length(data), seconds), 12)))
        end
    end
    push!(rows, join(["all"; ""; bytes; ""; speeds(bytes, total)], '\t'))
    println(rpad("all", 28), join(lpad.(speeds(bytes, total), 12)))
    isempty(output) || write(output, join(rows, '\n') * "\n")
    return 0
end

exit(main(ARGS))
