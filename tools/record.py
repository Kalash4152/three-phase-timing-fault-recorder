"""Wire codec for the frozen version 1 fault record."""

from dataclasses import dataclass
from enum import IntEnum


MODULUS = 1 << 22
MAX_TICK = MODULUS - 1
RECORD_SIZE = 32
NOMINAL = (25_000, 500_000)
PERIOD_RANGES = ((21_875, 28_125), (437_500, 562_500))
STARTUP_TICKS = 2_500_000
SUCCESSOR = {1: 2, 2: 4, 4: 1}


class Cause(IntEnum):
    STARTUP_TIMEOUT = 1
    LATE_OR_MISSING = 2
    COINCIDENT = 3
    REPEAT = 4
    SEQUENCE = 5
    EARLY = 6


class Completion(IntEnum):
    FULL = 1
    CAP = 2


@dataclass(frozen=True, slots=True)
class Event:
    tick: int
    mask: int


@dataclass(frozen=True, slots=True)
class Record:
    cause: Cause
    completion: Completion
    profile: int
    period: int | None
    expected: int
    observed: int
    trigger: int
    elapsed: int
    pre: tuple[Event, ...]
    post: tuple[Event, ...]
    saturated: bool = False

    @property
    def ambiguous(self) -> bool:
        return any(event.mask.bit_count() > 1 for event in (*self.pre, *self.post))


def elapsed_field(elapsed: int) -> tuple[int, bool]:
    """Saturate an elapsed duration, leaving modulo timestamps untouched."""
    if type(elapsed) is not int or elapsed < 0:
        raise ValueError("elapsed must be a nonnegative integer")
    return min(elapsed, MAX_TICK), elapsed > MAX_TICK


def _require(condition: bool, message: str) -> None:
    if not condition:
        raise ValueError(message)


def _validate(record: Record) -> None:
    _require(isinstance(record.cause, Cause) and isinstance(record.completion, Completion),
             "unknown cause or completion")
    _require(all(type(value) is int for value in (record.profile, record.expected,
                                                   record.observed, record.trigger,
                                                   record.elapsed)), "numeric field is not an integer")
    _require(type(record.saturated) is bool, "invalid saturation flag")
    _require(record.profile in (0, 1), "unknown profile")
    known = record.period is not None
    cap = NOMINAL[record.profile]
    if known:
        low, high = PERIOD_RANGES[record.profile]
        _require(type(record.period) is int and low <= record.period <= high,
                 "period outside profile")
        cap = record.period

    _require(0 <= record.trigger <= MAX_TICK and 0 <= record.elapsed <= MAX_TICK,
             "timestamp or elapsed outside 22-bit range")
    _require(not record.saturated or record.elapsed == MAX_TICK,
             "saturation flag requires maximum elapsed")
    _require(len(record.pre) <= 3 and len(record.post) <= 3, "too many occupied slots")
    _require((record.completion == Completion.FULL) == (len(record.post) == 3),
             "completion conflicts with post count")
    _require(record.expected in (0, 1, 2, 4) and 0 <= record.observed <= 7,
             "invalid trigger masks")

    for event in (*record.pre, *record.post):
        _require(type(event.tick) is int and type(event.mask) is int
                 and 0 <= event.tick <= MAX_TICK and 1 <= event.mask <= 7,
                 "invalid occupied slot")

    expected = SUCCESSOR.get(record.pre[-1].mask, 0) if record.pre else 0
    _require(record.expected == expected, "expected mask disagrees with pre history")
    _require(all(event.mask in SUCCESSOR for event in record.pre),
             "pre slot contains an unresolved group")
    _require(all(SUCCESSOR[previous.mask] == current.mask
                 for previous, current in zip(record.pre, record.pre[1:])),
             "pre slots do not follow forward order")
    if known:
        _require(len(record.pre) == 3, "learned period requires three pre slots")

    ages = [(record.trigger - event.tick) % MODULUS for event in record.pre]
    max_age = 3 * 206_000 if known else STARTUP_TICKS
    _require(all(0 < age <= max_age for age in ages)
             and all(left > right for left, right in zip(ages, ages[1:])),
             "invalid pre chronology")
    offsets = [(event.tick - record.trigger) % MODULUS for event in record.post]
    _require(all(age <= min(record.elapsed, cap) for age in offsets)
             and all(left < right for left, right in zip(offsets, offsets[1:])),
             "invalid post chronology")
    if not record.saturated:
        end = offsets[-1] if record.completion == Completion.FULL else cap
        _require(record.elapsed == end, "elapsed conflicts with capture termination")

    if record.cause == Cause.STARTUP_TIMEOUT:
        _require(not known and record.observed == 0, "invalid startup timeout")
    elif record.cause == Cause.LATE_OR_MISSING:
        _require(known and record.observed == 0, "invalid live timeout")
    else:
        _require(bool(record.post) and record.post[0] == Event(record.trigger, record.observed),
                 "trigger group disagrees with first post slot")
        if record.cause == Cause.COINCIDENT:
            _require(record.observed.bit_count() >= 2, "coincidence requires multiple labels")
        else:
            _require(record.observed in SUCCESSOR and bool(record.pre),
                     "single-event trigger requires a predecessor and a label")
            prior = record.pre[-1].mask
            if record.cause == Cause.REPEAT:
                _require(record.observed == prior, "repeat must match preceding label")
            elif record.cause == Cause.SEQUENCE:
                _require(record.observed not in (prior, expected), "invalid sequence trigger")
            else:
                _require(known and record.observed == expected, "invalid early trigger")

    if known:
        span = 3 * (record.period // 32)
        deadline = (record.period + span) // 3 + 1
        if record.cause == Cause.LATE_OR_MISSING:
            _require(ages[-1] == deadline, "live timeout is at the wrong tick")
        else:
            _require(ages[-1] < deadline, "event trigger follows live deadline")
        if record.cause == Cause.EARLY:
            _require(3 * ages[-1] < record.period - span, "early trigger is in band")


def encode(record: Record) -> bytes:
    """Validate and encode a v1 record in host read order."""
    _validate(record)
    known = record.period is not None
    header = bytes((
        1,
        int(record.cause) | (int(record.completion) << 4) | (int(not known) << 6),
        len(record.pre) | (len(record.post) << 2) | (int(known) << 4)
        | (int(record.ambiguous) << 5) | (int(record.saturated) << 6) | (record.profile << 7),
        record.expected | (record.observed << 3),
    ))
    timings = b"".join(value.to_bytes(3, "little")
                       for value in (record.period or 0, record.trigger, record.elapsed))
    packed = 0
    for bank_start, bank in ((0, record.pre), (3, record.post)):
        for index, event in enumerate(bank, bank_start):
            packed |= (event.tick | (event.mask << 22)) << (25 * index)
    return header + timings + packed.to_bytes(19, "little")


def decode(data: bytes) -> Record:
    """Reject malformed v1 fields and return validated record data."""
    _require(len(data) == RECORD_SIZE, "incorrect record length")
    _require(data[0] == 1, "unsupported record version")
    _require(not (data[1] & 0x80 or data[3] & 0xC0 or data[6] & 0xC0
                  or data[9] & 0xC0 or data[12] & 0xC0 or data[31] & 0xC0),
             "reserved bits are nonzero")
    cause = Cause(data[1] & 15)
    completion = Completion((data[1] >> 4) & 3)
    flags = data[2]
    period_valid = bool(flags & 16)
    _require(bool(data[1] & 64) != period_valid, "LEARN flag conflicts with P validity")
    period, trigger, elapsed = (int.from_bytes(data[i:i+3], "little") for i in (4, 7, 10))
    _require(period_valid or period == 0, "invalid P field must be zero")
    packed = int.from_bytes(data[13:], "little")
    banks = []
    for bank_start, count in ((0, flags & 3), (3, (flags >> 2) & 3)):
        occupied = []
        for i in range(3):
            word = (packed >> (25 * (bank_start + i))) & ((1 << 25) - 1)
            if i < count:
                occupied.append(Event(word & MAX_TICK, word >> 22))
            else:
                _require(word == 0, "unused slot is nonzero")
        banks.append(tuple(occupied))
    record = Record(cause, completion, flags >> 7, period if period_valid else None,
                    data[3] & 7, (data[3] >> 3) & 7, trigger, elapsed,
                    banks[0], banks[1], bool(flags & 64))
    _validate(record)
    _require(record.ambiguous == bool(flags & 32), "ambiguity flag conflicts with slots")
    return record

