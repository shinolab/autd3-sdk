# autd3-rs-recipes

Rust recipes that do not fit in the documentation. Each recipe is a binary under `src/bin/<name>/`.

```sh
cargo xtask rust recipe <name> [--sudo] -- <args>
```

## `cyclic`

Makes every device process one frame per fixed period.
`CyclicController` (`src/bin/cyclic/controller.rs`) wraps a `Controller`: a dedicated thread sends the frame of cycle `k` with `ExecAt::At(t0 + k * period)`,
`lead` ahead of that device time, and fills idle cycles with `Nop`. `send(cmd)` queues the frames of a command one per cycle and waits for the replies of each.

The binary keeps sending a zero-intensity `Pattern` through `send` and prints, every second and on Ctrl+C,
how late the host sent, how long after `EXEC_AT` each device finished, how far apart the devices finished, the smallest arrival margin before `EXEC_AT`,
missing replies and the `exec_late` / `fifo_drop` increments.

It raises the calling thread to `SCHED_FIFO` 80 on Linux (needs root or an `rtprio` limit, hence `--sudo`), and to `TimeCritical` on Windows through `thread-priority`. macOS keeps the normal priority. It needs real devices (emulators ignore `EXEC_AT`).

```sh
cargo xtask rust recipe cyclic --sudo -- --interface eth0 --devices 2 --period 1ms --lead 2ms
```

## `nucleo-f439zi-embassy`

Runs `Controller` on a NUCLEO-F439ZI with embassy-net.

`EmbassyNetTransport` implements `Transport` over an embassy-net `UdpSocket` on a static link-local address derived from the chip UID.
It opens `NUM_DEVICES` devices on the on-board Ethernet, reads their firmware versions over defmt RTT and sends `Clear` and `Synchronize`.
A separate task then sends a heartbeat every second without waiting for its replies, while the main loop moves a full-intensity focus around a 30 mm radius circle 150 mm above the geometry center in 100 steps, sending a `Pattern` and then waiting 10 ms at each step.

```sh
cd recipes/nucleo-f439zi-embassy
cargo run --release
```

([`probe-rs`](https://probe.rs/) is required.)
