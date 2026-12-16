# Copyright (c) 2026 Kamila Szewczyk
# SPDX-License-Identifier: AGPL-3.0-only

using Random, Test, VJLContracts, VjlInflate

include("zlib.jl")

const CHECKOUT = joinpath(pkgdir(VjlInflate), ".vjl", "bin", "vjl")
isfile(CHECKOUT) && get!(ENV, "VJL", CHECKOUT)

function decode(input, capacity)
    buf = [input; zeros(UInt8, capacity)]
    n = inflate!(buf, length(input))
    @test buf[1:length(input)] == input
    return n < 0 ? nothing : buf[length(input)+1:length(input)+n]
end

function sample(rng)
    n = rand(rng, (0, 1, 2, 7, 100, 1000, 40_000))
    kind = rand(rng, 1:4)
    kind == 1 && return rand(rng, UInt8, n)
    kind == 2 && return rand(rng, UInt8('a'):UInt8('h'), n)
    kind == 3 && return fill(rand(rng, UInt8), n)
    data = rand(rng, UInt8, 64)
    while length(data) < n
        from = rand(rng, 1:length(data))
        append!(data, data[from:min(end, from + rand(rng, 3:300))])
        push!(data, rand(rng, UInt8))
    end
    return data
end

function damage!(rng, stream)
    for _ in 1:rand(rng, 1:3)
        stream[rand(rng, eachindex(stream))] ⊻= 0x01 << rand(rng, 0:7)
    end
    return rand(rng, Bool) ? stream : stream[1:rand(rng, 0:length(stream))]
end

@testset "fixed streams" begin
    @test decode(UInt8[0x03, 0x00], 0) == UInt8[]
    @test decode(UInt8[0x01, 0x03, 0x00, 0xfc, 0xff, 0x61, 0x62, 0x63], 3) == b"abc"
    @test decode(UInt8[0x4b, 0x4c, 0x4a, 0x06, 0x00], 3) == b"abc"
    @test decode(UInt8[], 10) === nothing
    @test decode(UInt8[0x07, 0x00], 10) === nothing
end

@testset "agrees with zlib" begin
    rng = Xoshiro(1951)
    for level in 0:9, strategy in 0:4, _ in 1:20
        data = sample(rng)
        stream = Zlib.deflate(data, level, strategy)
        @test decode(stream, length(data)) == data
        isempty(data) || @test decode(stream, length(data) - 1) === nothing
        for _ in 1:10
            damaged = damage!(rng, copy(stream))
            @test decode(damaged, 1 << 16) == Zlib.inflate(damaged, 1 << 16)
        end
    end
end

@testset "contracts" begin
    @test VJLContracts.verify_package(VjlInflate)
    @test isempty(VJLContracts.check_environment(VjlInflate))
end
