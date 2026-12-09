"""Decode the recorder's 32-byte v1 wire format without external packages."""

import argparse
import json
from pathlib import Path

from record import MAX_TICK, decode


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("file", type=Path, nargs="?")
    source.add_argument("--hex", help="hexadecimal record with optional whitespace")
    args = parser.parse_args()
    try:
        record = decode(args.file.read_bytes() if args.file is not None else bytes.fromhex(args.hex))
    except (OSError, ValueError) as exc:
        parser.error(str(exc))

    print(json.dumps({
        "profile_hz": (1000, 50)[record.profile],
        "cause": record.cause.name,
        "completion": record.completion.name,
        "period_ticks": record.period,
        "expected_mask": record.expected,
        "observed_mask": record.observed,
        "trigger_tick": record.trigger,
        "elapsed_ticks": record.elapsed,
        "unresolved_group": record.ambiguous,
        "elapsed_saturated": record.saturated,
        "pre": [{"age_ticks": (record.trigger - event.tick) & MAX_TICK, "mask": event.mask}
                for event in record.pre],
        "post": [{"offset_ticks": (event.tick - record.trigger) & MAX_TICK, "mask": event.mask}
                 for event in record.post],
    }, indent=2))


if __name__ == "__main__":
    main()
