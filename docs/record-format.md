# Fault record v1

Each record contains 32 bytes. Multibyte integers and the packed slot stream are little endian. Unassigned bits and unused slots read zero. Phase mask bits A, B, C have values 1, 2, 4.

| Byte offsets | Field |
| --- | --- |
| 0 | Version, always `0x01`. |
| 1 | Cause in bits 3–0. Termination in bits 5–4, 1 for FULL and 2 for CAP. Bit 6 marks a trigger during learning. Bit 7 is reserved. |
| 2 | Pre count in bits 1–0, post count in bits 3–2, period valid in bit 4, unresolved group in bit 5, saturation in bit 6, and profile in bit 7. |
| 3 | Expected mask in bits 2–0 and observed trigger mask in bits 5–3. Timer triggers have observed mask zero. |
| 4–6 | Learned period P as a 22-bit integer. Zero when the period is invalid. |
| 7–9 | 22-bit trigger timestamp. |
| 10–12 | 22-bit elapsed time from the trigger to logical completion. |
| 13–31 | Six contiguous 25-bit words, pre slots 0–2 followed by post slots 3–5. Each word contains a 22-bit timestamp followed by a 3-bit channel mask. The remaining two bits are reserved. |

Cause values are **1** startup timeout, **2** late or missing, **3** coincidence, **4** repeated channel, **5** unexpected channel sequence, and **6** early arrival. Each bank is oldest first and left-aligned. A timer trigger consumes zero event slots. An event trigger normally occupies the first post slot. Use the count to distinguish an unused slot from a valid timestamp of zero.

Compute pre-slot ages as `(trigger - slot) mod 2^22` and post-slot offsets as `(slot - trigger) mod 2^22`. Do not sort raw counter values across wrap. Completion elapsed excludes the three-tick publication delay. Byte 1 reports only the first decidable cause. A late expected phase in the retained post groups can support a delay diagnosis. A phase absent from the retained window has unknown later behavior.

Decode a 32-byte dump from a host or use the accepted delayed-B test vector.

```bash
python3 tools/decode_record.py record.bin
python3 tools/decode_record.py --hex '01 12 1F 02 A8 61 00 D3 EA 00 0D 3E 00 1D 86 80 56 4D 01 E2 1C 03 A9 7C 07 34 85 10 10 1C 25 08'
```

For this vector, the learned period is 25,000 ticks, the cause is LATE_OR_MISSING, and the first post group is B at trigger +1,218 ticks.
