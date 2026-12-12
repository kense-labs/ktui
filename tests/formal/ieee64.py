"""Ground binary64 arithmetic for the independent layout tableau.

Z3 performs addition, multiplication, division and rounding, including conversion from the shortest decimal
text captured in Rust. Python floats store the exact finite results for
ordering and sparse dictionary lookups. Cache on bytes to keep signed zeros
distinct. Reject non-finite results before extracting the bit pattern.
"""
from functools import lru_cache
import struct

from z3 import (BitVecVal, Float64, RealVal, RNE, fpAdd, fpBVToFP, fpDiv,
                fpIsInf, fpIsNaN, fpMul, fpRealToFP, fpToIEEEBV, is_false,
                simplify)

F64 = Float64()
ROUND = RNE()


def finite(expr):
    value = simplify(expr)
    if not is_false(simplify(fpIsNaN(value))) or not is_false(simplify(fpIsInf(value))):
        raise ArithmeticError(f"non-finite tableau result: {value}")
    raw = simplify(fpToIEEEBV(value)).as_long()
    return struct.unpack(">d", raw.to_bytes(8, "big"))[0]


@lru_cache(maxsize=8192)
def rounded(text):
    # A Z3 Real has no negative zero. Preserve its sign in Rust literals.
    value = finite(fpRealToFP(ROUND, RealVal(text), F64))
    return -0.0 if value == 0 and text.startswith("-") else value


@lru_cache(maxsize=8192)
def operand(raw):
    return simplify(fpBVToFP(BitVecVal(int.from_bytes(raw, "big"), 64), F64))


@lru_cache(maxsize=65536)
def evaluate(operation, a, b):
    return finite(operation(ROUND, operand(a), operand(b)))


def binary(operation):
    def run(a, b):
        return evaluate(operation, struct.pack(">d", a), struct.pack(">d", b))
    return run


plus = binary(fpAdd)
times = binary(fpMul)
divide = binary(fpDiv)
