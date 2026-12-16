# Copyright (c) 2026 Kamila Szewczyk
# SPDX-License-Identifier: AGPL-3.0-only

"""
A raw DEFLATE (RFC 1951) decoder with a VJL contract: on every input `inflate!` agrees with the
reference semantics of the format in `src/Spec.jl`.
"""
module VjlInflate

using VJLContracts
using VJLContracts.Spec

export inflate!

include("Spec.jl")
include("Decoder.jl")

end
