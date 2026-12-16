# Copyright (c) 2026 Kamila Szewczyk
# SPDX-License-Identifier: AGPL-3.0-only

module Zlib

using Zlib_jll: libz

const RAW = Cint(-15)
const FINISH = Cint(4)
const STREAM_END = Cint(1)

mutable struct Stream
    next_in::Ptr{UInt8}
    avail_in::Cuint
    total_in::Culong
    next_out::Ptr{UInt8}
    avail_out::Cuint
    total_out::Culong
    msg::Ptr{UInt8}
    state::Ptr{Cvoid}
    zalloc::Ptr{Cvoid}
    zfree::Ptr{Cvoid}
    opaque::Ptr{Cvoid}
    data_type::Cint
    adler::Culong
    reserved::Culong
end

Stream() = Stream(C_NULL, 0, 0, C_NULL, 0, 0, C_NULL, C_NULL, C_NULL, C_NULL, C_NULL, 0, 0, 0)

version() = @ccall libz.zlibVersion()::Cstring

function buffers!(s::Stream, input, output)
    s.next_in, s.avail_in = pointer(input), length(input)
    s.next_out, s.avail_out = pointer(output), length(output)
    return s
end

function deflate(data::Vector{UInt8}, level, strategy)
    s = Stream()
    status = @ccall libz.deflateInit2_(s::Ref{Stream}, level::Cint, 8::Cint, RAW::Cint, 8::Cint, strategy::Cint,
                                       version()::Cstring, sizeof(Stream)::Cint)::Cint
    status == 0 || error("deflateInit2 returned $status")
    out = Vector{UInt8}(undef, 2 * length(data) + 1024)
    GC.@preserve data out begin
        buffers!(s, data, out)
        status = @ccall libz.deflate(s::Ref{Stream}, FINISH::Cint)::Cint
    end
    @ccall libz.deflateEnd(s::Ref{Stream})::Cint
    status == STREAM_END || error("deflate returned $status")
    return resize!(out, s.total_out)
end

function inflate!(out::Vector{UInt8}, input::Vector{UInt8})
    s = Stream()
    status = @ccall libz.inflateInit2_(s::Ref{Stream}, RAW::Cint, version()::Cstring, sizeof(Stream)::Cint)::Cint
    status == 0 || error("inflateInit2 returned $status")
    GC.@preserve input out begin
        buffers!(s, input, out)
        status = @ccall libz.inflate(s::Ref{Stream}, FINISH::Cint)::Cint
    end
    @ccall libz.inflateEnd(s::Ref{Stream})::Cint
    return status == STREAM_END ? Int(s.total_out) : -1
end

function inflate(input::Vector{UInt8}, capacity)
    out = Vector{UInt8}(undef, capacity)
    n = inflate!(out, input)
    return n < 0 ? nothing : resize!(out, n)
end

end
