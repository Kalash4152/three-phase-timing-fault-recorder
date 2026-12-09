# How it works

The recorder observes three logic-level rising-edge inputs, A, B and C, on a nominal 25 MHz clock. After ARM, it learns the period from two qualifying forward cycles. Select 1 kHz with PROFILE low or 50 Hz with PROFILE high. The recorder latches the first fault after ARM and stores up to three preceding groups and up to three groups at or after the trigger. It freezes the capture after three post groups or one period after the trigger. With no learned period, the selected nominal period sets that cap.

The monitored faults include an unexpected phase, a repeated phase, an early arrival, a late or missing arrival, an unresolved close-arrival group, and startup timeout. A deadline wins at equality. An expected phase observed on the deadline can still appear in the first post-trigger slot. Disjoint observations within two sampled ticks of the first member merge into one group. The 40 ns nominal tick and input synchronization determine the observation grid. The record reports group membership and leaves order within a merged group unresolved. The 22-bit timestamp counter wraps every 167.77216 ms at 25 MHz.

# How to test

Use a 25 MHz logic clock and conditioned logic-level inputs. Hold ARM and READ_NEXT low, assert active-low reset, then release it and wait at least eight rising clocks with ARM low. Set PROFILE and hold it stable from at least four clocks before to at least four clocks after the ARM rising edge. Drive each control strobe low, high, and low for at least four clocks per interval. Drive each phase high and low for at least three clocks. The tests use 320 ns phase pulses.

For a 1 kHz example, arm with PROFILE low and supply A, B and C about 333.33 microseconds apart for two complete healthy cycles. After the next A, delay B by 80 microseconds and leave C on cadence. Expect a late-or-missing timer at 9,115 observed ticks after A at the nominal learned period of 25,000 ticks. B should then appear in the post-trigger history. For a startup timeout, arm and keep all inputs low. The trigger occurs after 2,500,000 ticks and the 1 kHz capture freezes after another 25,000 ticks, plus the three-tick group settlement delay.

When RECORD_VALID goes high, read byte zero from `uo_out[7:0]`. Pulse READ_NEXT 31 times, sampling at least five rising clocks after each pulse and before the next. Further pulses hold the last byte. The output is zero while the record is invalid. A new ARM or reset clears the frozen record.

| Tiny Tapeout port | Use |
| --- | --- |
| `clk`, `rst_n` | 25 MHz nominal reference, active-low reset |
| `ui_in[0]`, `[1]`, `[2]` | Phase A, B, C |
| `ui_in[3]` | ARM rising strobe |
| `ui_in[4]` | PROFILE, low for 1 kHz or high for 50 Hz |
| `ui_in[5]` | READ_NEXT rising strobe |
| `ui_in[7:6]` | Unused |
| `uo_out[7:0]` | Byte selected from the frozen 32-byte record |
| `uio[0]` | RECORD_VALID output |
| `uio[7:1]` | Unused, output enable deasserted |

# External hardware

Supply three conditioned digital inputs and a host that can drive the control strobes and read the byte bus. On a Tiny Tapeout development kit, use the correct logic levels and ensure only one driver controls each net. A pattern generator or independent FPGA can provide phase waveforms for repeatable tests.
