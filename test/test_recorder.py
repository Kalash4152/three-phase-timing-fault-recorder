"""Replay frozen vectors through the public parallel port and compare every byte."""

from dataclasses import replace
import json
from pathlib import Path

import cocotb
from cocotb.triggers import FallingEdge, RisingEdge, Timer

from record import Event, MAX_TICK, decode, encode


TICK_NS = 40


def shift_packet(payload, origin):
    record = decode(bytes.fromhex(payload))
    return encode(replace(
        record,
        trigger=(record.trigger + origin) & MAX_TICK,
        pre=tuple(Event((event.tick + origin) & MAX_TICK, event.mask) for event in record.pre),
        post=tuple(Event((event.tick + origin) & MAX_TICK, event.mask) for event in record.post),
    ))


def pin_levels(events):
    transitions = {}
    for tick, mask in events:
        transitions[tick] = transitions.get(tick, 0) ^ mask
        transitions[tick + 8] = transitions.get(tick + 8, 0) ^ mask
    levels = 0
    for tick, toggle in sorted(transitions.items()):
        levels ^= toggle
        yield tick, levels


async def observe_publications(tb, publications):
    while True:
        await RisingEdge(tb.record_valid)
        publications.append(int(tb.reference_tick.value))


async def wait_ticks(count):
    assert count >= 0
    if count:
        await Timer(count * TICK_NS, unit="ns")


@cocotb.test()
async def frozen_record_vectors(tb):
    vectors = json.loads(Path(__file__).with_name("vectors.json").read_text())["vectors"]
    assert len(vectors) == 9
    publications = []
    cocotb.start_soon(observe_publications(tb, publications))
    await wait_ticks(25)
    await FallingEdge(tb.clk)
    tb.rst_n.value = 1
    await wait_ticks(18)
    assert int(tb.uio_oe.value) == 1
    assert int(tb.uio_out.value) == int(tb.uo_out.value) == 0

    captured = 0
    for vector in vectors:
        label = vector["id"]
        control = vector["profile"] << 4
        tb.ui_in.value = control
        await wait_ticks(4)
        tb.ui_in.value = control | 0x08
        arm = int(tb.reference_tick.value) + 3
        first_publication = len(publications)
        await wait_ticks(4)
        tb.ui_in.value = control
        await wait_ticks(4)
        assert int(tb.uio_out.value) == int(tb.uo_out.value) == 0, label

        for offset, levels in pin_levels(vector["events"]):
            target = arm + offset - 3
            await wait_ticks(target - int(tb.reference_tick.value))
            tb.ui_in.value = control | levels
        horizon = arm + vector["through_tick"]
        await wait_ticks(max(0, horizon - int(tb.reference_tick.value)))
        expected = vector["expected"]
        if expected["record_valid"]:
            assert publications[first_publication:] == [arm + expected["valid_from_tick"]], label
            actual = bytearray()
            for _ in range(32):
                assert int(tb.uio_out.value) == int(tb.uio_oe.value) == 1, label
                actual.append(int(tb.uo_out.value))
                tb.ui_in.value = control | 0x20
                await wait_ticks(4)
                tb.ui_in.value = control
                await wait_ticks(4)
            wanted = shift_packet(expected["bytes_hex"], arm)
            assert actual == wanted, f"{label}: got {actual.hex()}, expected {wanted.hex()}"
            assert int(tb.uo_out.value) == wanted[-1], f"{label}: pointer did not saturate"
            captured += 1
            tb._log.info("%s: publication %d, 32 exact bytes", label, publications[-1])
        else:
            assert publications[first_publication:] == [], label
            assert int(tb.uio_out.value) == int(tb.uo_out.value) == 0, label
            tb._log.info("%s: clear through tick %d", label, horizon)
    assert captured == 7
    tb._log.info("Completed 9 pin vectors, 7 captures, 224 exact record bytes")
