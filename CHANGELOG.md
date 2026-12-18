# Changelog

# Rust

## [0.16.0] - 2026-12-16

### 💥 Breaking Changes

- [**breaking**] Support no_std in autd3-rs-core and autd3-rs with a pluggable Transport
- [**breaking**] Retry open exchanges until answered instead of failing after a fixed count

### 🚀 Features

- Accept SyncIdx, SysTime and Gpio transitions into infinite-loop banks
- Make the ultrasound frequency selectable via the dynamic-freq feature

### 🐛 Bug Fixes

- *(deps)* Bump serde to 1.0.230, serde_json to 1.0.157 and dompurify for audit

### 📦 Dependencies

- *(deps)* Update outdated dependencies
- *(deps)* Bump if-addrs from 0.15.0 to 0.16.0 in /bindings/ffi

## [0.15.0] - 2026-12-01

### 💥 Breaking Changes

- [**breaking**] Remove NetworkCause and hold UdpError in Error::Network
- *(fpga)* [**breaking**] Split transition pending into pattern and modulation bits
- *(wire)* [**breaking**] Drop reserved bytes from payloads and FrameReply
- *(udp)* [**breaking**] Remove open_timeout from TransportOption
- [**breaking**] Reject odd-length modulation buffer writes
- [**breaking**] Split low-level buffer writes across frames, pad odd modulation data and remove their max lengths
- *(bindings)* [**breaking**] Remove unused block_on, Handle and C# Frame
- [**breaking**] Reject transition modes that do not match the loop of the target bank
- [**breaking**] Remove unused UdpError::SyncTimeout

### 🐛 Bug Fixes

- *(emulator)* Avoid overflow for foci farther than 1.16 m
- *(udp)* Do not report an earlier device's ICMP error on the send to the next device
- *(emulator)* Wrap silencer phase to 16 bits like FPGA
- Report duty ratio error when from_duty rounds up to the period
- *(modulation)* Keep Sine phase precise with many samples
- *(holo)* Validate dst transducer count per device
- *(emulator)* Keep silencer state across reconfiguration and clear stale tic offsets in ext mode
- *(client)* Count frames a cancelled send left unanswered before sending more
- *(fpga)* Gate failsafe after the pulse width table
- *(holo)* Reject a focus placed on an emitting transducer
- *(fpga)* Keep finite loop running while another bank transition is pending
- *(emulator)* Fire GPIO transition on index change as the FPGA does
- *(emulator)* Never fire swapchain transitions or stop finite loops on single-entry banks

### ⚡ Performance

- *(pattern)* Inline bessel_phase

### 📦 Dependencies

- *(deps)* Replace unmaintained humantime with jiff for duration arguments
- *(deps)* Bump etherparse to 0.21.1 for RUSTSEC-2026-0596

## [0.14.1] - 2026-11-10

### 🚀 Features

- Disable open_timeout from TransportOption

### 🐛 Bug Fixes

- *(udp)* Fail a send to an unreachable device instead of waiting forever
- *(bindings)* Make Client open asynchronous

## [0.14.0] - 2026-11-09

### 💥 Breaking Changes

- *(client)* [**breaking**] Build the client on tokio
- [**breaking**] Merge CommandOperation into Operation
- [**breaking**] Rename radiation_pressure_inplace to radiation_pressure
- [**breaking**] Close the client when any device is lost
- *(autd3-rs)* [**breaking**] Make Client a thin socket without background tasks or timeouts
- *(autd3-rs)* [**breaking**] Return telemetry and FPGA state with each reply instead of separate reads
- *(autd3-rs)* [**breaking**] Replace Response accessors with per-device replies()
- *(bindings)* [**breaking**] Make C#/Python/FFI clients thin sockets without timeouts or background tasks
- *(autd3-rs)* [**breaking**] Make Client a thin socket without timeouts or background tasks
- [**breaking**] Remove ExecAt::Lead in favor of ExecAt::At

### 🚀 Features

- Add heartbeat_interval to UdpOption for periodic heartbeat
- Raise the default ack_timeout to 200 ms and lost_timeout to 500 ms and drop the deadline re-read socket
- *(autd3-rs)* Add InflightFrames to collect replies in send order
- *(autd3-rs)* Estimate device time from the grandmaster clock rate
- Accept lists, arrays and tuples of commands as a sequence
- *(csharp)* Add PhaseBuffer/IntensityBuffer.CopyFrom for bulk writes
- *(bindings)* Pipeline concurrent sends across calls
- Let each take multi-frame commands
- *(autd3-rs)* Estimate device clock from round-trip bounds
- *(autd3-rs)* Add device_time_at for host instants before the clock origin
- *(autd3-rs)* Make FPGA sync phase-lock gains configurable in FpgaConfig

### 🐛 Bug Fixes

- Round SamplingConfig::from_freq to the nearest divider within f32 error
- *(core)* Reject NaN focus coordinates in ControlPoint
- *(client)* Report devices as Syncing until the first reply when sync_on_open is false
- *(autd3-rs)* Fail only the overdue head frame on ack timeout and free in-flight slots out of order
- *(autd3-rs)* Stamp device clock samples with the kernel arrival time

## [0.13.0] - 2026-10-27

### 💥 Breaking Changes

- *(core)* [**breaking**] Accept any IntoIterator in Geometry::new
- [**breaking**] Remove UdpOption::for_emulator
- *(modulation)* [**breaking**] Take SamplingConfig as a required argument of sine/square/fourier
- *(modulation)* [**breaking**] Unify value out-of-range errors and report NaN samples
- [**breaking**] Make silent_stop private and call it only from close
- [**breaking**] Remove unused thread_waker, UdpEmulator::ptp_config and Audit fault injection/heartbeat
- [**breaking**] Remove server link and rename UdpOption to TransportOption
- [**breaking**] Make heartbeat user-driven and disable the host failsafe by default
- [**breaking**] Stop sending Clear/Synchronize on open and remove exec_lead, send_streaming, firmware check, resync rounds and timer_resolution
- [**breaking**] Remove ClientConfig, fix the window at MAX_INFLIGHT and move ack_timeout to TransportOption
- [**breaking**] Rename transport options, heartbeat, Response accessors and internal client/udp types to descriptive names
- [**breaking**] Remove the command-layer SEQ, Reset and dedup, and make Client::open synchronous
- [**breaking**] Trim public surface (consolidate open timeouts, drop STM generators and runtime re-exports)
- [**breaking**] Remove simulator knowledge from the client and move geometry sending to autd3-rs-simulator-control
- [**breaking**] Report PTP lock and PTP failsafe per device in DeviceStatus
- [**breaking**] Remove udp::discover
- [**breaking**] Report an out-of-range geometry device count on open as UdpError::InvalidDeviceCount instead of PayloadError
- [**breaking**] Remove the unused UdpError::FrameCountMismatch and InvalidFrameLength variants
- *(udp)* [**breaking**] Interface::Auto picks the first interface with a responding device
- [**breaking**] Remove TransitionMode::Later in favour of the low-level Write* + Config* ops
- [**breaking**] Wrap the wire error types in PayloadError instead of mirroring their variants
- [**breaking**] Validate SamplingConfig and PulseWidth on construction and drop StmConfig
- *(core)* [**breaking**] Keep only the latest DeviceClock sample instead of a max filter
- [**breaking**] Make close() one-shot and close the client even when the stop frames fail
- *(firmware)* [**breaking**] Interleave raw pattern data, move bitstream parsing to fpga_bitstream, unpack phase depths in wire and check payload layouts with a macro
- *(core)* [**breaking**] Drop unused and test-only re-exports from params
- *(firmware)* [**breaking**] Drop Disposition, consume the config reset request without an RMW and check wire layouts with assert_layout
- [**breaking**] Remove send_rate_limit_percent and the host-side pacer
- [**breaking**] Remove TransducerGroups and the group pattern functions
- [**breaking**] Remove recovery from Lost; a Lost device stays lost until reopened
- [**breaking**] Restrict each to single-frame operations
- [**breaking**] Make WriteModulationBuffer and WriteFociBuffer single-frame operations
- [**breaking**] Write Operation::encode output directly into a Datagram and remove Encoded
- [**breaking**] Drop the unused lifetime from Command and Expansion
- *(holo)* [**breaking**] Remove parallel feature and option
- [**breaking**] Make close synchronous and stop sending the stop frame
- [**breaking**] Make the number of foci per FociStm sample a runtime value
- *(client)* [**breaking**] Implement Deref<Target = Controller> for Client instead of delegating each method
- [**breaking**] Restrict NetworkCause to UdpError
- *(client)* [**breaking**] Make DeviceClock a plain value owned by SessionState
- *(holo)* [**breaking**] Take the transducer update order for greedy from the caller
- [**breaking**] Replace StateChecker and BusStats with per-device device_status and drop implicit checks and aliases
- [**breaking**] Drop sugar and duplicate APIs from core, pattern, holo and modulation and make Freq f32-only
- [**breaking**] Drop the simulator control port, emulator GPU/polars/ClientApi and console self-updater
- [**breaking**] Drop firmware-side transition checks, retries, ICMPv6 echo and internal CpuConfig fields and replace UpdateActivate with Reboot
- *(bindings)* [**breaking**] Pass FFI configs and modulation options by value and drop binding-only duplicate APIs
- *(bindings)* [**breaking**] Take PhaseBuffer in SetPhaseCorrection instead of nested arrays
- [**breaking**] Fail a frame immediately when a datagram cannot reach a device
- [**breaking**] Own the data of SetPulseWidthTable, SetOutputMask and SetPhaseCorrection
- *(holo)* [**breaking**] Remove the batch API and the batch dimension of LinAlgBackend
- *(firmware-emulator)* [**breaking**] Remove fault injection, main loop pause, counters and test_utils
- *(cpu-config)* [**breaking**] Leave ptp.max_freq_ppb and path_delay_filter_shift range checks to the device
- [**breaking**] Remove command tuples and sequences, send commands one at a time
- [**breaking**] Report failsafe_active for any failsafe cause in DeviceStatus
- *(modulation)* [**breaking**] Remove Nearest and SamplingMode
- *(core)* [**breaking**] Mark FpgaImageError as non_exhaustive
- [**breaking**] Make BoxedCommand Send

### 🚀 Features

- *(fpga)* Phase-lock the system clock to SYNC_IN with MMCM fine phase shift
- Add ack/lost timeout accessors to Client

### 🐛 Bug Fixes

- *(client)* Fail a frame at once when the socket stays full instead of letting it time out
- *(pattern-holo)* Return an error for an out-of-range order index instead of panicking

### ⚡ Performance

- *(core)* Quantize Phase with round-half-to-even and a constant multiply
- *(pattern)* Evaluate the Hermite/Laguerre-Gaussian log amplitude once per transducer

### 📦 Dependencies

- *(deps)* Update dependencies and align default-features

## [0.12.0] - 2026-10-19

### 💥 Breaking Changes

- *(udp)* [**breaking**] Fail Interface::Auto when both the simulator and devices answer
- [**breaking**] Take the port in Interface::Simulator
- [**breaking**] Add exec_lead to start processing a frame on the same 1 ms boundary on every device
- [**breaking**] Send Pattern as a single WritePatternFused frame
- [**breaking**] Add Client::config and Client::set_config to change the client config at runtime

### 🚀 Features

- Stamp EXEC_AT in microseconds and start the frame exactly at it
- Add Client::send_frame_at to override the execution time of a single frame

### 🐛 Bug Fixes

- Reject a zero server port and check a zero ServerLink timeout at open
- Align Python/C# bindings and docs with the Rust API

## [0.11.0] - 2026-10-15

### 💥 Breaking Changes

- [**breaking**] Bound PtpConfig max_freq_ppb and path_delay_filter_shift with MaxFreqPpb/PathDelayFilterShift types
- [**breaking**] Rename BusStats::missed_replies to missed_heartbeat_replies
- [**breaking**] Stop the output from the FPGA when the CPU firmware stops (CPU watchdog)
- [**breaking**] Add Link with ServerLink and autd3-server, rename TransportOption to UdpOption

### 🚀 Features

- Add opt-in automatic recovery of lost devices

### 📦 Dependencies

- *(deps)* Bump zip from 8.6.0 to 9.0.0
- *(deps)* Bump enum-map from 2.7.3 to 3.1.0

## [0.10.1] - 2026-10-12

### 🐛 Bug Fixes

- *(firmware-ota)* Refuse pre-UDP releases and enumerate the chain in a single pass
- Retry a datagram send interrupted by a signal
- *(modulation)* Reject a fourier period before the lcm overflows
- *(firmware-emulator)* Make the UDP emulator follow the device on readdressing, PTP unlock, send failures and main-loop stalls

## [0.10.0] - 2026-10-11

### 💥 Breaking Changes

- [**breaking**] Replace Emission with separate phase and intensity buffers
- [**breaking**] Accept a uniform or shared intensity instead of one buffer per pattern index
- *(holo)* [**breaking**] Unify LinAlgBackend on the batched API
- *(modulation)* [**breaking**] Return sample count as usize and drop SampleCountOverflow
- [**breaking**] Remove the appliance
- [**breaking**] Remove the EtherCAT links
- [**breaking**] Drop legacy firmware support
- [**breaking**] Talk to the devices over UDP and let the user run the Driver
- *(holo)* [**breaking**] Greedy takes user intensities and writes phase only
- *(pattern)* [**breaking**] Require a key for every transducer in TransducerGroups and drop group_compute_with

### 🚀 Features

- *(geometry)* Add output_mask_buffer

### 🐛 Bug Fixes

- *(pattern)* Compute Bessel beam phase along the given direction
- *(autd3-rs)* Reject a modulation write whose offset overflows instead of panicking
- *(modulation)* Reject fourier whose common period exceeds the modulation buffer
- *(bindings)* Keep a command handle with the caller when encoding or streaming fails

## [0.9.0] - 2026-09-19

### 💥 Breaking Changes

- [**breaking**] Add per-transducer pattern grouping and move TransducerMask to core
- *(cpu)* [**breaking**] Close the ISR/main-loop drain and tx publish races
- *(cpu)* [**breaking**] Update the CPU firmware over EtherCAT with A/B slots and rollback
- [**breaking**] Make pattern functions write phase only and leave intensity to the user
- *(pattern)* [**breaking**] Add Laguerre-Gaussian and Hermite-Gaussian beams, replacing vortex and twin_trap

### 🚀 Features

- *(link-remote)* Discover the simulator over mDNS alongside the appliance
- *(fpga)* Update the FPGA bitstream over EtherCAT with a golden fallback image

### 🐛 Bug Fixes

- *(core)* Disable ANSI colors in init_tracing when the output is not a terminal
- *(fpga)* Make the output mask independent of the bank
- *(fpga)* Hold same-bank finite loop requests in the swapchain

## [0.8.0] - 2026-09-11

### 💥 Breaking Changes

- [**breaking**] Judge tune candidates by the measured exchange time instead of a wire-time estimate
- [**breaking**] Remove the EtherCrab-backed Link and all of its bindings
- [**breaking**] Make IntoLink::into_link and StateCheck::check synchronous
- [**breaking**] Keep the link error cause as a type

### 🚀 Features

- *(geometry)* Convert Geometry to and from JSON
- *(pattern)* Add twin_trap and vortex patterns
- *(appliance)* Add a diagnostic EtherCAT capture and an offline wiretrace tool
- Stop the output in Client::close
- *(link)* Add a close hook to the Link trait and expose link stats on Client
- Expose the client's geometry through Client::geometry()
- *(echocat)* Report a missing raw-socket privilege
- *(core)* Add runtime-agnostic waiting primitives and a minimal executor

### 🐛 Bug Fixes

- Keep the link stats mean within the recorded samples

### ⚡ Performance

- Quantize Phase without libm calls or saturating casts

### 📦 Dependencies

- *(deps)* Bump anyhow, crossbeam-epoch and chacha20 to clear RustSec advisories

## [0.7.0] - 2026-08-31

### 💥 Breaking Changes

- [**breaking**] Remove the SOEM link and its bindings
- [**breaking**] Make echocat SleepStrategy a Rust-only option
- [**breaking**] Return a Result from DcSysTime::now instead of saturating a bad host clock
- [**breaking**] Mark growable public error enums and observation snapshots as non_exhaustive
- [**breaking**] Wrap thread-priority in an RtPriority newtype and re-export the 0.x crates on the public surface
- [**breaking**] Narrow the public surface — hide echocat internals, encode-layer types, and dead re-exports
- [**breaking**] Unify unit accessors on the DSL symbol names across Rust, C#, and Python
- [**breaking**] Type and name the remaining API rough edges (CycleOutcome, samples_per_period, Nyquist error, uniform_transducer)
- [**breaking**] Drop redundant single-item modules and re-export autd3-cpu-fw from the emulator
- [**breaking**] Tie the C ABI version to the crate version and require an exact match

### 🚀 Features

- *(echocat)* Make the frame landing phase in the SYNC0 period configurable
- *(tune)* Gate candidates on the exchange budget and report device frame counters
- *(client)* Read the firmware version at open so a foreign series always warns
- *(link-remote)* Enable the discovery feature by default

### 🐛 Bug Fixes

- *(echocat)* Validate the link option before sync0_period divides by zero
- *(remote)* Surface a bus-thread panic as a failed state instead of a silent stop
- Reject the inputs that reach a panic in the pattern, sampling and holo paths
- *(echocat)* Carry the OP recovery on the cyclic frames instead of acyclic transfers
- Hold every native handle in a SafeHandle

### 📦 Dependencies

- *(deps)* Bump pcap in the cargo-minor group across 1 directory

## [0.6.1] - 2026-08-24

### 🐛 Bug Fixes

- Restore FIFO mode when low_latency is disabled
- *(tools)* Spawn the resolved vivado/J-Link path so Windows .bat launchers are found (#193)

### 📦 Dependencies

- *(deps)* Bump mdns-sd from 0.20.3 to 0.21.0 in /bindings/ffi

## [0.6.0] - 2026-08-04

### 💥 Breaking Changes

- [**breaking**] Return RemoteLinkOption from discover() in Python/C# bindings
- [**breaking**] Make wire enums non-exhaustive and rename Telemetry::COUNT
- [**breaking**] Mark the public enums non-exhaustive
- [**breaking**] Rename TransitionMode::as_u8 to try_as_u8
- [**breaking**] Give LinkError a message accessor and an error source
- [**breaking**] Encapsulate LinkStatus and CycleOutcome behind accessors
- [**breaking**] Replace the core_affinity CoreId re-export with a core newtype
- [**breaking**] Seal the Operation trait
- [**breaking**] Require a non-zero ClientConfig::timeout_cycles
- [**breaking**] Rename the holo ControlPoint to AmplitudeTarget
- [**breaking**] Replace Response::data_mut with Response::merge
- [**breaking**] Return the emission from null_transducer
- [**breaking**] Stop re-exporting the value types at the autd3-rs root
- [**breaking**] Rebuild the C ABI on opaque option handles
- [**breaking**] Follow the C ABI rework in the C# bindings
- [**breaking**] Return the reason a link opener could not be created

### 🚀 Features

- Detect firmware outside the supported series
- Re-export nalgebra from the core and holo crates

### 🐛 Bug Fixes

- *(console)* Bundle twincat-cli again by building it in CI
- Distinguish a rejected telemetry counter from a counter value of 2

## [0.5.0] - 2026-08-03

### 💥 Breaking Changes

- [**breaking**] Pass the holo LinAlgBackend as an argument, not an option field
- [**breaking**] Add a wgpu LinAlgBackend for holo with batched APIs and backend-side quantization
- [**breaking**] Correct SysTime drift by retiming onto the EtherCAT bus clock
- [**breaking**] Let bindings select the default, an explicit, or no RT priority
- [**breaking**] Rename legacy drive terminology to emission
- *(holo)* [**breaking**] Take Angle in Directivity::value instead of raw radians
- *(appliance)* [**breaking**] Ship the EtherCAT master as a zero-config appliance

### 🚀 Features

- *(holo)* Take batch foci as a single flat slice
- *(link-echocat)* Add echocat, an EtherCAT main device for AUTD3
- Add TransitionMode::Later to stage a bank without switching to it
- *(legacy)* Add a compatibility client for the legacy firmware v12.1.0
- Make echocat the default link and add its bindings
- *(link)* Report phase excursions and process-data exchange time through LinkStats

### 🐛 Bug Fixes

- *(client)* Return the frame slot when a send races the RT teardown
- *(legacy)* Always run the full mute sequence on close and drop
- Retime legacy SysTime onto the EtherCAT bus clock
- *(echocat)* Bound cyclic receive to one cycle and report a silent bus as lost
- Harden the legacy client and reject indivisible STM periods
- *(legacy)* Advance the emulator clock and match the firmware v12.1.0 quirks
- Harden the DC clock offset and rename dc_sys_time to bus_time_now
- Apply RT scheduling to the client and tx/rx threads by default outside Windows
- Desync the state mirror on device errors observed through the raw send path
- Write logs through a non-blocking writer in every binary

### ⚡ Performance

- Remove hypot and atan2 from holo hot paths
- *(holo)* Fuse the GSPAT iteration into a single GPU dispatch

## [0.4.0] - 2026-07-27

### 💥 Breaking Changes

- [**breaking**] Configure RT thread scheduling policy
- [**breaking**] Report firmware emulator via FirmwareVersion::is_emulator and [Emulator] display
- [**breaking**] Remove the XorHash command and fold patternsoak into perftest
- [**breaking**] Pass Device to Operation::encode and validate transducer counts per device
- [**breaking**] Pass `&Device` to `push_each` assign closure instead of device index
- [**breaking**] Make Operation single-frame and expand buffer writes as Commands
- [**breaking**] Reject modulation/STM buffers smaller than two samples
- [**breaking**] Remove ClientConfig::send_interval_cycles
- [**breaking**] Unify in_flight naming to inflight
- [**breaking**] Make ClientConfig::reset_resend_cycles NonZeroU32

### 🚀 Features

- Expose SYNC0 resync count via SyncResync telemetry
- Fuse pattern/modulation write+config+bank-change into one frame
- *(autd3-rs)* Add tracing instrumentation to send path and datagram builder

### 🐛 Bug Fixes

- Correct FOCUS_TR_X_MAX off-by-one by deriving coord/emission constants from FPGA sources
- Convert foci into device-local coordinates and send phase offsets relative to the first focus
- Check every compressed pattern group for the requested device index
- *(client)* Recover slots on link error and desync the mirror on any send failure
- Make stop() write a null pattern instead of clearing the output mask
- *(link)* Default Windows EtherCAT to a 2ms cycle with zero shift
- *(client)* Default RT thread to TimeCritical priority on Windows
- *(holo)* Account for emission intensity in greedy search

### ⚡ Performance

- Encode datagrams in place when building frames

### 📦 Dependencies

- *(deps)* Move single-crate deps out of workspace.dependencies
- *(deps)* Bump the cargo-minor group across 5 directories with 2 updates
- *(deps)* Bump cc in the cargo-minor group across 1 directory

## [0.3.0] - 2026-07-14

### 💥 Breaking Changes

- [**breaking**] Make the EtherCrab bus cycle allocation-free
- [**breaking**] Make the client send path allocation-free
- [**breaking**] Add CPU emergency stop, EtherCAT-loss failsafe and receive telemetry

### 🚀 Features

- Derive Sync0 cycle from the ESC register instead of estimating it in the FPGA
- *(csharp)* Add StmConfig.IntoSamplingConfig
- Expose pattern/mod stop and transition-pending bits in FpgaState
- *(csharp)* Add link option presets, PatternCompression.PerFrame, Device.IsEmpty and implicit StmConfig conversions

### 🐛 Bug Fixes

- *(emulator)* Keep next_sync0 ahead of the emulated sys time
- Map ERR_FPGA_TIMEOUT/ERR_SYNC_NOT_READY in the client error detail
- Use DcSysTime::now() as the EtherCAT system time source
- *(gpio)* Respect EmulateGpioIn in TransitionMode::Gpio

### ⚡ Performance

- *(ethercrab)* Stop boxing the per-device state-check future
- *(ethercrab)* Make the macOS bus cycle allocation-free

## [0.2.0] - 2026-07-09

### 💥 Breaking Changes

- [**breaking**] Scale GpioOut::SysTimeEq to FPGA time units and take DcSysTime
- [**breaking**] Read FPGA firmware version alongside CPU in read_firmware_version
- [**breaking**] Remove Autd3Unity and fix core to the right-handed/mm canonical frame

### 🚀 Features

- Decode modulation/pattern bank and STM mode from FPGA state
- *(simulator)* Add GPIO output display, MSAA, and slice rotation controls

### 🐛 Bug Fixes

- Recompute swapchain index on bank switch to avoid emulator out-of-bounds panic
- Treat ERR_UNKNOWN_CMD as unknown FPGA firmware version

## [0.1.0] - 2026-07-06

### 🚀 Features

- Initial implementation of autd3-sdk
- *(twincat)* Auto-detect device count from EtherCAT master CfgSlaveCount
- *(ffi)* Add C ABI bindings for autd3-rs
- *(emulator)* Add autd3-rs-firmware-emulator crate with Audit test link
- *(pattern)* Add uniform/plane/bessel patterns with option structs
- Add Silencer command
- Add square and fourier modulation
- Add generic client-side state validation and Clear command
- Add radiation_pressure modulation processor
- Add per-device push_each command routing with Nop padding
- Add high-level STM API (foci/gain STM, circle/line)
- Fuse adjacent disjoint push_each into shared frames
- Add gain-holo crate for multi-focus hologram optimization
- Add compressed Gain STM send via WritePatternCompressed
- Add control datagrams (force fan, FPGA state read, output mask, phase correction, PWE table, GPIO)
- Decode device firmware error codes in DeviceError message
- Add Remote Link (TCP transport) and server
- Expose LoopBehavior and TransitionMode on playback commands
- *(simulator)* Add browser-based sound-field simulator tool
- Send client geometry over RemoteLink and expand the simulator
- *(csahrp)* Add full features to FFI and C#
- Add SetSilencer::disable() constructor
- *(link-soem)* Build on macOS with a custom SOEM platform layer
- Add Emission::NULL constant
- Add into_nearest() to STM config and FociStm/PatternStm
- Add Device pose accessors and Geometry::num_transducers
- Add timeout option to RemoteLink
- Add PulseWidth type and default pulse width table
- Add Nop link for examples
- *(pattern)* Make bessel theta the cone half-apex angle
- Allocate output buffers via Geometry::pattern_buffer and modulation_buffer helper instead of Client
- *(emulator)* Port hardware-free emulator with drive recording and sound field
- Derive simulator device count from client geometry
- *(twincat)* Drop TwinCATRoute for auto fallback and add *_with_timeouts constructors
- *(core)* Add now/from_utc/to_utc and Duration arithmetic to DcSysTime
- Validate transition mode against loop behavior with sys-time margin
- *(modulation)* Add constant modulation
- *(bindings)* Bring C# bindings to full parity with the library

### 🐛 Bug Fixes

- *(soem)* Return an error when DC configuration fails
- Harden client send path and structure payload errors
- *(ethercrab)* Support 3+ devices by splitting frames into groups of two
- Set static Pattern sampling divider to max to satisfy strict silencer
- Windows build (soem Packet.lib, firmware-emulator clang, ethercrab duration sub)
- Rename GpioOut::IsPatternMode to IsStmMode
- *(ffi)* Sync C ABI with autd3-rs response/checker API and add pattern buffer accessors

# Python

## [0.16.0] - 2026-12-16

### 💥 Breaking Changes

- [**breaking**] Support no_std in autd3-rs-core and autd3-rs with a pluggable Transport

### 🐛 Bug Fixes

- *(deps)* Bump serde to 1.0.230, serde_json to 1.0.157 and dompurify for audit

### 📦 Dependencies

- *(deps)* Update outdated dependencies
- *(deps)* Bump if-addrs from 0.15.0 to 0.16.0 in /bindings/python

## [0.15.0] - 2026-12-01

### 💥 Breaking Changes

- *(fpga)* [**breaking**] Split transition pending into pattern and modulation bits
- *(udp)* [**breaking**] Remove open_timeout from TransportOption
- [**breaking**] Split low-level buffer writes across frames, pad odd modulation data and remove their max lengths

### 🐛 Bug Fixes

- *(holo)* Reject a focus placed on an emitting transducer
- *(python)* Reject unrepresentable values in Duration.from_secs_f64

### 📦 Dependencies

- *(deps)* Bump etherparse to 0.21.1 for RUSTSEC-2026-0596

## [0.14.1] - 2026-11-10

### 🐛 Bug Fixes

- *(bindings)* Make Client open asynchronous

## [0.14.0] - 2026-11-09

### 💥 Breaking Changes

- *(client)* [**breaking**] Build the client on tokio
- [**breaking**] Merge CommandOperation into Operation
- [**breaking**] Rename radiation_pressure_inplace to radiation_pressure
- [**breaking**] Close the client when any device is lost
- *(bindings)* [**breaking**] Make C#/Python/FFI clients thin sockets without timeouts or background tasks
- *(autd3-rs)* [**breaking**] Make Client a thin socket without timeouts or background tasks

### 🚀 Features

- Add heartbeat_interval to UdpOption for periodic heartbeat
- Raise the default ack_timeout to 200 ms and lost_timeout to 500 ms and drop the deadline re-read socket
- Accept lists, arrays and tuples of commands as a sequence
- Let each take multi-frame commands
- *(autd3-rs)* Make FPGA sync phase-lock gains configurable in FpgaConfig

### 🐛 Bug Fixes

- *(autd3-rs)* Stamp device clock samples with the kernel arrival time

## [0.13.0] - 2026-10-27

### 💥 Breaking Changes

- *(core)* [**breaking**] Accept any IntoIterator in Geometry::new
- [**breaking**] Remove UdpOption::for_emulator
- *(modulation)* [**breaking**] Take SamplingConfig as a required argument of sine/square/fourier
- [**breaking**] Make silent_stop private and call it only from close
- [**breaking**] Remove server link and rename UdpOption to TransportOption
- [**breaking**] Make heartbeat user-driven and disable the host failsafe by default
- [**breaking**] Stop sending Clear/Synchronize on open and remove exec_lead, send_streaming, firmware check, resync rounds and timer_resolution
- [**breaking**] Remove ClientConfig, fix the window at MAX_INFLIGHT and move ack_timeout to TransportOption
- [**breaking**] Rename transport options, heartbeat, Response accessors and internal client/udp types to descriptive names
- [**breaking**] Remove the command-layer SEQ, Reset and dedup, and make Client::open synchronous
- [**breaking**] Trim public surface (consolidate open timeouts, drop STM generators and runtime re-exports)
- [**breaking**] Remove simulator knowledge from the client and move geometry sending to autd3-rs-simulator-control
- [**breaking**] Report PTP lock and PTP failsafe per device in DeviceStatus
- [**breaking**] Remove TransitionMode::Later in favour of the low-level Write* + Config* ops
- [**breaking**] Wrap the wire error types in PayloadError instead of mirroring their variants
- [**breaking**] Remove send_rate_limit_percent and the host-side pacer
- [**breaking**] Remove TransducerGroups and the group pattern functions
- [**breaking**] Remove recovery from Lost; a Lost device stays lost until reopened
- [**breaking**] Restrict each to single-frame operations
- [**breaking**] Make WriteModulationBuffer and WriteFociBuffer single-frame operations
- [**breaking**] Drop the unused lifetime from Command and Expansion
- *(holo)* [**breaking**] Remove parallel feature and option
- [**breaking**] Make close synchronous and stop sending the stop frame
- [**breaking**] Make the number of foci per FociStm sample a runtime value
- *(holo)* [**breaking**] Take the transducer update order for greedy from the caller
- [**breaking**] Replace StateChecker and BusStats with per-device device_status and drop implicit checks and aliases
- [**breaking**] Drop sugar and duplicate APIs from core, pattern, holo and modulation and make Freq f32-only
- [**breaking**] Drop the simulator control port, emulator GPU/polars/ClientApi and console self-updater
- [**breaking**] Drop firmware-side transition checks, retries, ICMPv6 echo and internal CpuConfig fields and replace UpdateActivate with Reboot
- *(bindings)* [**breaking**] Pass FFI configs and modulation options by value and drop binding-only duplicate APIs
- *(bindings)* [**breaking**] Take PhaseBuffer in SetPhaseCorrection instead of nested arrays
- [**breaking**] Own the data of SetPulseWidthTable, SetOutputMask and SetPhaseCorrection
- *(holo)* [**breaking**] Remove the batch API and the batch dimension of LinAlgBackend
- *(cpu-config)* [**breaking**] Leave ptp.max_freq_ppb and path_delay_filter_shift range checks to the device
- [**breaking**] Remove command tuples and sequences, send commands one at a time
- [**breaking**] Report failsafe_active for any failsafe cause in DeviceStatus
- *(modulation)* [**breaking**] Remove Nearest and SamplingMode
- *(python)* [**breaking**] Unify the exception hierarchy, rename TransducerMask.Masked and remove Interface.name()

### 🚀 Features

- *(fpga)* Phase-lock the system clock to SYNC_IN with MMCM fine phase shift
- *(python)* Accept ndarray and single ControlPoint in ControlPoints
- Add ack/lost timeout accessors to Client

### 🐛 Bug Fixes

- *(python)* Keep Client.__exit__ from raising after a failed session

### 📦 Dependencies

- *(deps)* Update dependencies and align default-features

## [0.12.0] - 2026-10-19

### 💥 Breaking Changes

- [**breaking**] Take the port in Interface::Simulator
- [**breaking**] Add exec_lead to start processing a frame on the same 1 ms boundary on every device
- [**breaking**] Add Client::config and Client::set_config to change the client config at runtime

### 🚀 Features

- *(py)* Ship abi3t wheels for free-threaded Python 3.15
- Add Client::send_frame_at to override the execution time of a single frame

### 🐛 Bug Fixes

- Reject a zero server port and check a zero ServerLink timeout at open
- Align Python/C# bindings and docs with the Rust API

### 📦 Dependencies

- *(deps)* Bump pyo3 from 0.29.3 to 0.30.1 in /bindings/python (#359)

## [0.11.0] - 2026-10-15

### 💥 Breaking Changes

- [**breaking**] Bound PtpConfig max_freq_ppb and path_delay_filter_shift with MaxFreqPpb/PathDelayFilterShift types
- [**breaking**] Rename BusStats::missed_replies to missed_heartbeat_replies
- [**breaking**] Stop the output from the FPGA when the CPU firmware stops (CPU watchdog)
- [**breaking**] Add Link with ServerLink and autd3-server, rename TransportOption to UdpOption

### 🚀 Features

- Add opt-in automatic recovery of lost devices

### 📦 Dependencies

- *(deps)* Bump enum-map from 2.7.3 to 3.1.0

## [0.10.0] - 2026-10-11

### 💥 Breaking Changes

- [**breaking**] Replace Emission with separate phase and intensity buffers
- [**breaking**] Accept a uniform or shared intensity instead of one buffer per pattern index
- *(emulator)* [**breaking**] Replace the fifteen Range types with a single Grid and share the backend plumbing
- [**breaking**] Talk to the devices over UDP and let the user run the Driver
- *(holo)* [**breaking**] Greedy takes user intensities and writes phase only
- *(pattern)* [**breaking**] Require a key for every transducer in TransducerGroups and drop group_compute_with

### 🚀 Features

- *(geometry)* Add output_mask_buffer

### 🐛 Bug Fixes

- *(bindings)* Keep a command handle with the caller when encoding or streaming fails
- *(emulator)* Reject invalid sound-field grids instead of computing on them

### ⚡ Performance

- *(python)* Add numpy bulk I/O to PhaseBuffer/IntensityBuffer and speed up Device.positions/directions

## [0.9.0] - 2026-09-19

### 💥 Breaking Changes

- [**breaking**] Add per-transducer pattern grouping and move TransducerMask to core
- *(cpu)* [**breaking**] Update the CPU firmware over EtherCAT with A/B slots and rollback
- [**breaking**] Make pattern functions write phase only and leave intensity to the user
- *(pattern)* [**breaking**] Add Laguerre-Gaussian and Hermite-Gaussian beams, replacing vortex and twin_trap

### 🚀 Features

- *(link-remote)* Discover the simulator over mDNS alongside the appliance

### 🐛 Bug Fixes

- *(fpga)* Make the output mask independent of the bank

## [0.8.0] - 2026-09-11

### 💥 Breaking Changes

- [**breaking**] Remove the EtherCrab-backed Link and all of its bindings
- [**breaking**] Make IntoLink::into_link and StateCheck::check synchronous
- [**breaking**] Keep the link error cause as a type

### 🚀 Features

- *(geometry)* Convert Geometry to and from JSON
- *(pattern)* Add twin_trap and vortex patterns
- Expose the client's geometry through Client::geometry()
- *(python)* Make Client and LegacyClient async context managers
- *(core)* Add runtime-agnostic waiting primitives and a minimal executor

### 📦 Dependencies

- *(deps)* Bump anyhow, crossbeam-epoch and chacha20 to clear RustSec advisories

## [0.7.0] - 2026-08-31

### 💥 Breaking Changes

- [**breaking**] Remove the SOEM link and its bindings
- [**breaking**] Make echocat SleepStrategy a Rust-only option
- [**breaking**] Return a Result from DcSysTime::now instead of saturating a bad host clock
- [**breaking**] Wrap thread-priority in an RtPriority newtype and re-export the 0.x crates on the public surface
- [**breaking**] Unify unit accessors on the DSL symbol names across Rust, C#, and Python
- [**breaking**] Type and name the remaining API rough edges (CycleOutcome, samples_per_period, Nyquist error, uniform_transducer)

### 🚀 Features

- *(echocat)* Make the frame landing phase in the SYNC0 period configurable
- *(link-remote)* Enable the discovery feature by default

### 📦 Dependencies

- *(deps)* Bump pcap in the cargo-minor group across 1 directory

## [0.6.1] - 2026-08-24

### 📦 Dependencies

- *(deps)* Bump mdns-sd from 0.20.3 to 0.21.0 in /bindings/python

## [0.6.0] - 2026-08-04

### 💥 Breaking Changes

- [**breaking**] Return RemoteLinkOption from discover() in Python/C# bindings
- [**breaking**] Make wire enums non-exhaustive and rename Telemetry::COUNT
- [**breaking**] Encapsulate LinkStatus and CycleOutcome behind accessors
- [**breaking**] Replace the core_affinity CoreId re-export with a core newtype
- [**breaking**] Require a non-zero ClientConfig::timeout_cycles
- [**breaking**] Rename the holo ControlPoint to AmplitudeTarget
- [**breaking**] Follow the C ABI rework in the Python bindings
- [**breaking**] Return the reason a link opener could not be created

## [0.5.0] - 2026-08-03

### 💥 Breaking Changes

- [**breaking**] Pass the holo LinAlgBackend as an argument, not an option field
- [**breaking**] Add a wgpu LinAlgBackend for holo with batched APIs and backend-side quantization
- [**breaking**] Correct SysTime drift by retiming onto the EtherCAT bus clock
- [**breaking**] Let bindings select the default, an explicit, or no RT priority
- [**breaking**] Rename legacy drive terminology to emission
- *(emulator)* [**breaking**] Type record option sound_speed as Velocity
- *(appliance)* [**breaking**] Ship the EtherCAT master as a zero-config appliance

### 🚀 Features

- Add TransitionMode::Later to stage a bank without switching to it
- *(legacy)* Add a compatibility client for the legacy firmware v12.1.0
- Make echocat the default link and add its bindings

### 🐛 Bug Fixes

- Retime legacy SysTime onto the EtherCAT bus clock
- *(echocat)* Bound cyclic receive to one cycle and report a silent bus as lost
- Harden the legacy client and reject indivisible STM periods

## [0.4.0] - 2026-07-27

### 💥 Breaking Changes

- [**breaking**] Configure RT thread scheduling policy
- [**breaking**] Report firmware emulator via FirmwareVersion::is_emulator and [Emulator] display
- [**breaking**] Pass Device to Operation::encode and validate transducer counts per device
- [**breaking**] Pass `&Device` to `push_each` assign closure instead of device index
- [**breaking**] Reject modulation/STM buffers smaller than two samples
- [**breaking**] Remove ClientConfig::send_interval_cycles
- [**breaking**] Unify in_flight naming to inflight
- [**breaking**] Make ClientConfig::reset_resend_cycles NonZeroU32

### 📦 Dependencies

- *(deps)* Bump the cargo-minor group across 5 directories with 2 updates
- *(deps)* Bump cc in the cargo-minor group across 1 directory

## [0.3.0] - 2026-07-14

### 💥 Breaking Changes

- [**breaking**] Make the EtherCrab bus cycle allocation-free
- [**breaking**] Make the client send path allocation-free
- [**breaking**] Add CPU emergency stop, EtherCAT-loss failsafe and receive telemetry

### 🚀 Features

- Expose pattern/mod stop and transition-pending bits in FpgaState
- *(python)* Accept an Angle in Phase

### 📦 Dependencies

- *(deps)* Bump pollster from 0.4.0 to 1.0.1 in /bindings/python

## [0.2.0] - 2026-07-09

### 💥 Breaking Changes

- [**breaking**] Scale GpioOut::SysTimeEq to FPGA time units and take DcSysTime

### 🚀 Features

- *(py)* Accept EulerAngles and scipy Rotation for Autd3 rotation
- Add Python bindings for the emulator

## [0.1.0] - 2026-07-06

### 🚀 Features

- *(python)* Add PyO3 bindings for autd3-rs
- *(python)* Bring bindings to parity with the library (holo, STM, commands, remote/twincat links)
- Add SetSilencer::disable() constructor
- Add Device pose accessors and Geometry::num_transducers
- Add timeout option to RemoteLink
- Add PulseWidth type and default pulse width table
- Add Nop link for examples
- Allocate output buffers via Geometry::pattern_buffer and modulation_buffer helper instead of Client
- *(twincat)* Drop TwinCATRoute for auto fallback and add *_with_timeouts constructors
- *(core)* Add now/from_utc/to_utc and Duration arithmetic to DcSysTime
- *(modulation)* Add constant modulation
- *(py)* Add unit-type DSL, euler-angle rotations, and full Rust API parity
- *(py)* Add sequence-protocol indexing to PatternBuffer and ModulationBuffer

### 🐛 Bug Fixes

- Rename GpioOut::IsPatternMode to IsStmMode
- *(py)* Join tokio runtime at interpreter exit to avoid SIGSEGV on CPython 3.12
- *(py)* Return Response from awaited send instead of implicit check

# C#

## [0.15.0] - 2026-12-01

### 💥 Breaking Changes

- *(fpga)* [**breaking**] Split transition pending into pattern and modulation bits
- *(udp)* [**breaking**] Remove open_timeout from TransportOption
- [**breaking**] Split low-level buffer writes across frames, pad odd modulation data and remove their max lengths
- *(bindings)* [**breaking**] Remove unused block_on, Handle and C# Frame

### 🐛 Bug Fixes

- *(holo)* Reject a focus placed on an emitting transducer
- *(unity)* Return Autd3.DeviceWidth/DeviceHeight in meters

## [0.14.1] - 2026-11-10

### 🐛 Bug Fixes

- *(bindings)* Make Client open asynchronous

## [0.14.0] - 2026-11-09

### 💥 Breaking Changes

- [**breaking**] Rename radiation_pressure_inplace to radiation_pressure
- [**breaking**] Close the client when any device is lost
- *(bindings)* [**breaking**] Make C#/Python/FFI clients thin sockets without timeouts or background tasks
- *(autd3-rs)* [**breaking**] Make Client a thin socket without timeouts or background tasks

### 🚀 Features

- Add heartbeat_interval to UdpOption for periodic heartbeat
- Raise the default ack_timeout to 200 ms and lost_timeout to 500 ms and drop the deadline re-read socket
- Accept lists, arrays and tuples of commands as a sequence
- *(csharp)* Add PhaseBuffer/IntensityBuffer.CopyFrom for bulk writes
- Let each take multi-frame commands
- *(autd3-rs)* Make FPGA sync phase-lock gains configurable in FpgaConfig

## [0.13.0] - 2026-10-27

### 💥 Breaking Changes

- *(modulation)* [**breaking**] Take SamplingConfig as a required argument of sine/square/fourier
- [**breaking**] Make silent_stop private and call it only from close
- [**breaking**] Remove server link and rename UdpOption to TransportOption
- [**breaking**] Make heartbeat user-driven and disable the host failsafe by default
- [**breaking**] Stop sending Clear/Synchronize on open and remove exec_lead, send_streaming, firmware check, resync rounds and timer_resolution
- [**breaking**] Remove ClientConfig, fix the window at MAX_INFLIGHT and move ack_timeout to TransportOption
- [**breaking**] Rename transport options, heartbeat, Response accessors and internal client/udp types to descriptive names
- [**breaking**] Remove the command-layer SEQ, Reset and dedup, and make Client::open synchronous
- [**breaking**] Trim public surface (consolidate open timeouts, drop STM generators and runtime re-exports)
- [**breaking**] Remove simulator knowledge from the client and move geometry sending to autd3-rs-simulator-control
- [**breaking**] Report PTP lock and PTP failsafe per device in DeviceStatus
- [**breaking**] Remove TransitionMode::Later in favour of the low-level Write* + Config* ops
- [**breaking**] Remove send_rate_limit_percent and the host-side pacer
- [**breaking**] Remove TransducerGroups and the group pattern functions
- [**breaking**] Remove recovery from Lost; a Lost device stays lost until reopened
- [**breaking**] Restrict each to single-frame operations
- [**breaking**] Make WriteModulationBuffer and WriteFociBuffer single-frame operations
- *(holo)* [**breaking**] Remove parallel feature and option
- [**breaking**] Make close synchronous and stop sending the stop frame
- *(holo)* [**breaking**] Take the transducer update order for greedy from the caller
- [**breaking**] Replace StateChecker and BusStats with per-device device_status and drop implicit checks and aliases
- [**breaking**] Drop sugar and duplicate APIs from core, pattern, holo and modulation and make Freq f32-only
- [**breaking**] Drop firmware-side transition checks, retries, ICMPv6 echo and internal CpuConfig fields and replace UpdateActivate with Reboot
- *(bindings)* [**breaking**] Pass FFI configs and modulation options by value and drop binding-only duplicate APIs
- *(bindings)* [**breaking**] Take PhaseBuffer in SetPhaseCorrection instead of nested arrays
- *(holo)* [**breaking**] Remove the batch API and the batch dimension of LinAlgBackend
- *(cpu-config)* [**breaking**] Leave ptp.max_freq_ppb and path_delay_filter_shift range checks to the device
- [**breaking**] Remove command tuples and sequences, send commands one at a time
- [**breaking**] Report failsafe_active for any failsafe cause in DeviceStatus
- *(modulation)* [**breaking**] Remove Nearest and SamplingMode

### 🚀 Features

- *(fpga)* Phase-lock the system clock to SYNC_IN with MMCM fine phase shift
- Add ack/lost timeout accessors to Client

### 🐛 Bug Fixes

- *(csharp)* Load AUTD3.Pattern/Modulation without autd3capi and keep Dispose from throwing after a failed session

### ⚡ Performance

- *(core)* Quantize Phase with round-half-to-even and a constant multiply

## [0.12.0] - 2026-10-19

### 💥 Breaking Changes

- [**breaking**] Take the port in Interface::Simulator
- [**breaking**] Add exec_lead to start processing a frame on the same 1 ms boundary on every device
- [**breaking**] Send Pattern as a single WritePatternFused frame
- [**breaking**] Add Client::config and Client::set_config to change the client config at runtime

### 🚀 Features

- Add Client::send_frame_at to override the execution time of a single frame

### 🐛 Bug Fixes

- Reject a zero server port and check a zero ServerLink timeout at open
- Align Python/C# bindings and docs with the Rust API

## [0.11.0] - 2026-10-15

### 💥 Breaking Changes

- [**breaking**] Bound PtpConfig max_freq_ppb and path_delay_filter_shift with MaxFreqPpb/PathDelayFilterShift types
- [**breaking**] Rename BusStats::missed_replies to missed_heartbeat_replies
- [**breaking**] Stop the output from the FPGA when the CPU firmware stops (CPU watchdog)
- [**breaking**] Add Link with ServerLink and autd3-server, rename TransportOption to UdpOption

### 🚀 Features

- Add opt-in automatic recovery of lost devices

## [0.10.0] - 2026-10-11

### 💥 Breaking Changes

- [**breaking**] Replace Emission with separate phase and intensity buffers
- [**breaking**] Accept a uniform or shared intensity instead of one buffer per pattern index
- *(csharp)* [**breaking**] Replace option struct constructors with init properties
- [**breaking**] Talk to the devices over UDP and let the user run the Driver
- *(holo)* [**breaking**] Greedy takes user intensities and writes phase only
- *(pattern)* [**breaking**] Require a key for every transducer in TransducerGroups and drop group_compute_with

### 🚀 Features

- *(geometry)* Add output_mask_buffer

### 🐛 Bug Fixes

- *(bindings)* Keep a command handle with the caller when encoding or streaming fails

## [0.9.0] - 2026-09-19

### 💥 Breaking Changes

- [**breaking**] Add per-transducer pattern grouping and move TransducerMask to core
- [**breaking**] Make pattern functions write phase only and leave intensity to the user
- *(pattern)* [**breaking**] Add Laguerre-Gaussian and Hermite-Gaussian beams, replacing vortex and twin_trap

### 🚀 Features

- *(link-remote)* Discover the simulator over mDNS alongside the appliance

## [0.8.0] - 2026-09-11

### 💥 Breaking Changes

- [**breaking**] Remove the EtherCrab-backed Link and all of its bindings
- [**breaking**] Make IntoLink::into_link and StateCheck::check synchronous

### 🚀 Features

- *(geometry)* Convert Geometry to and from JSON
- *(pattern)* Add twin_trap and vortex patterns
- Expose the client's geometry through Client::geometry()
- *(csharp)* Make Client and LegacyClient async disposable

## [0.7.0] - 2026-08-31

### 💥 Breaking Changes

- [**breaking**] Remove the SOEM link and its bindings
- [**breaking**] Make echocat SleepStrategy a Rust-only option
- [**breaking**] Unify unit accessors on the DSL symbol names across Rust, C#, and Python
- [**breaking**] Tie the C ABI version to the crate version and require an exact match

### 🚀 Features

- *(echocat)* Make the frame landing phase in the SYNC0 period configurable

### 🐛 Bug Fixes

- Hold every native handle in a SafeHandle

## [0.6.0] - 2026-08-04

### 💥 Breaking Changes

- [**breaking**] Return RemoteLinkOption from discover() in Python/C# bindings
- [**breaking**] Make wire enums non-exhaustive and rename Telemetry::COUNT
- [**breaking**] Rename the holo ControlPoint to AmplitudeTarget
- [**breaking**] Follow the C ABI rework in the C# bindings
- [**breaking**] Return the reason a link opener could not be created

## [0.5.0] - 2026-08-03

### 💥 Breaking Changes

- [**breaking**] Pass the holo LinAlgBackend as an argument, not an option field
- [**breaking**] Add a wgpu LinAlgBackend for holo with batched APIs and backend-side quantization
- [**breaking**] Correct SysTime drift by retiming onto the EtherCAT bus clock
- [**breaking**] Let bindings select the default, an explicit, or no RT priority
- *(appliance)* [**breaking**] Ship the EtherCAT master as a zero-config appliance

### 🚀 Features

- Add TransitionMode::Later to stage a bank without switching to it
- *(legacy)* Add a compatibility client for the legacy firmware v12.1.0
- Make echocat the default link and add its bindings

### 🐛 Bug Fixes

- Retime legacy SysTime onto the EtherCAT bus clock
- *(echocat)* Bound cyclic receive to one cycle and report a silent bus as lost
- Harden the legacy client and reject indivisible STM periods

## [0.4.0] - 2026-07-27

### 💥 Breaking Changes

- [**breaking**] Report firmware emulator via FirmwareVersion::is_emulator and [Emulator] display
- [**breaking**] Pass Device to Operation::encode and validate transducer counts per device
- [**breaking**] Pass `&Device` to `push_each` assign closure instead of device index
- [**breaking**] Remove ClientConfig::send_interval_cycles

### 🐛 Bug Fixes

- *(link)* Default Windows EtherCAT to a 2ms cycle with zero shift

## [0.3.0] - 2026-07-14

### 💥 Breaking Changes

- [**breaking**] Add CPU emergency stop, EtherCAT-loss failsafe and receive telemetry

### 🚀 Features

- *(csharp)* Add StmConfig.IntoSamplingConfig
- Expose pattern/mod stop and transition-pending bits in FpgaState
- *(csharp)* Add link option presets, PatternCompression.PerFrame, Device.IsEmpty and implicit StmConfig conversions

## [0.2.0] - 2026-07-09

### 💥 Breaking Changes

- [**breaking**] Scale GpioOut::SysTimeEq to FPGA time units and take DcSysTime

### 🚀 Features

- Add Unity bindings with per-crate UPM packages and coordinate boundary conversion

## [0.1.0] - 2026-07-06

### 🚀 Features

- *(csharp)* Add C# bindings for autd3-rs
- *(csahrp)* Add full features to FFI and C#
- Add SetSilencer::disable() constructor
- Add Device pose accessors and Geometry::num_transducers
- Add timeout option to RemoteLink
- Add PulseWidth type and default pulse width table
- Add Nop link for examples
- Allocate output buffers via Geometry::pattern_buffer and modulation_buffer helper instead of Client
- *(modulation)* Add constant modulation
- *(bindings)* Bring C# bindings to full parity with the library

### 🐛 Bug Fixes

- Windows build (soem Packet.lib, firmware-emulator clang, ethercrab duration sub)
- Rename GpioOut::IsPatternMode to IsStmMode
- *(cs)* Fix C# binding API drift from autd3-rs
- *(cs)* Put bank first in Pattern/Modulation constructors to match Rust

# Unity

## [0.14.1] - 2026-11-10

### 🐛 Bug Fixes

- *(bindings)* Make Client open asynchronous

## [0.14.0] - 2026-11-09

### 💥 Breaking Changes

- *(bindings)* [**breaking**] Make C#/Python/FFI clients thin sockets without timeouts or background tasks

## [0.13.0] - 2026-10-27

### 💥 Breaking Changes

- *(modulation)* [**breaking**] Take SamplingConfig as a required argument of sine/square/fourier
- [**breaking**] Make silent_stop private and call it only from close
- [**breaking**] Remove server link and rename UdpOption to TransportOption
- [**breaking**] Stop sending Clear/Synchronize on open and remove exec_lead, send_streaming, firmware check, resync rounds and timer_resolution
- [**breaking**] Remove ClientConfig, fix the window at MAX_INFLIGHT and move ack_timeout to TransportOption
- [**breaking**] Remove the command-layer SEQ, Reset and dedup, and make Client::open synchronous
- [**breaking**] Trim public surface (consolidate open timeouts, drop STM generators and runtime re-exports)
- [**breaking**] Remove simulator knowledge from the client and move geometry sending to autd3-rs-simulator-control
- [**breaking**] Make close synchronous and stop sending the stop frame
- [**breaking**] Remove command tuples and sequences, send commands one at a time

## [0.11.0] - 2026-10-15

### 💥 Breaking Changes

- [**breaking**] Add Link with ServerLink and autd3-server, rename TransportOption to UdpOption

## [0.10.0] - 2026-10-11

### 💥 Breaking Changes

- [**breaking**] Replace Emission with separate phase and intensity buffers
- [**breaking**] Talk to the devices over UDP and let the user run the Driver

### 🐛 Bug Fixes

- *(bindings)* Keep a command handle with the caller when encoding or streaming fails

## [0.9.0] - 2026-09-19

### 💥 Breaking Changes

- [**breaking**] Make pattern functions write phase only and leave intensity to the user

## [0.8.0] - 2026-09-11

### 💥 Breaking Changes

- [**breaking**] Remove the EtherCrab-backed Link and all of its bindings

## [0.7.0] - 2026-08-31

### 💥 Breaking Changes

- [**breaking**] Remove the SOEM link and its bindings

## [0.5.0] - 2026-08-03

### 🚀 Features

- Make echocat the default link and add its bindings

## [0.2.0] - 2026-07-09

### 🚀 Features

- Add Unity bindings with per-crate UPM packages and coordinate boundary conversion

## [0.1.0] - 2026-07-06

# Simulator

## [0.16.0] - 2026-12-16

### 💥 Breaking Changes

- [**breaking**] Support no_std in autd3-rs-core and autd3-rs with a pluggable Transport

### 🐛 Bug Fixes

- *(deps)* Bump serde to 1.0.230, serde_json to 1.0.157 and dompurify for audit

### 📦 Dependencies

- *(deps)* Update outdated dependencies

## [0.15.0] - 2026-12-01

### 📦 Dependencies

- *(deps)* Bump url to 2.5.9 and refresh cargo-deny ignores and allowed licenses
- *(deps)* Bump etherparse to 0.21.1 for RUSTSEC-2026-0596

## [0.14.0] - 2026-11-09

### 💥 Breaking Changes

- *(client)* [**breaking**] Build the client on tokio

### 🐛 Bug Fixes

- *(autd3-rs)* Stamp device clock samples with the kernel arrival time

## [0.13.0] - 2026-10-27

### 💥 Breaking Changes

- *(core)* [**breaking**] Accept any IntoIterator in Geometry::new
- [**breaking**] Remove server link and rename UdpOption to TransportOption
- [**breaking**] Remove ClientConfig, fix the window at MAX_INFLIGHT and move ack_timeout to TransportOption
- [**breaking**] Remove the command-layer SEQ, Reset and dedup, and make Client::open synchronous
- [**breaking**] Trim public surface (consolidate open timeouts, drop STM generators and runtime re-exports)
- [**breaking**] Remove simulator knowledge from the client and move geometry sending to autd3-rs-simulator-control
- [**breaking**] Drop the unused lifetime from Command and Expansion
- [**breaking**] Drop sugar and duplicate APIs from core, pattern, holo and modulation and make Freq f32-only
- [**breaking**] Drop the simulator control port, emulator GPU/polars/ClientApi and console self-updater
- [**breaking**] Own the data of SetPulseWidthTable, SetOutputMask and SetPhaseCorrection
- *(firmware-emulator)* [**breaking**] Remove fault injection, main loop pause, counters and test_utils

### 🚀 Features

- *(simulator)* Edit, save and load the geometry in the GUI and stop sending it from the examples

### 📦 Dependencies

- *(deps)* Update dependencies and align default-features

## [0.12.0] - 2026-10-19

### 💥 Breaking Changes

- [**breaking**] Take the port in Interface::Simulator
- [**breaking**] Add exec_lead to start processing a frame on the same 1 ms boundary on every device

## [0.11.0] - 2026-10-15

### 💥 Breaking Changes

- [**breaking**] Add Link with ServerLink and autd3-server, rename TransportOption to UdpOption

### 📦 Dependencies

- *(deps)* Bump glam from 0.33.12 to 0.34.1 in /simulator/frontend
- *(deps)* Bump enum-map from 2.7.3 to 3.1.0

## [0.10.1] - 2026-10-12

### 🐛 Bug Fixes

- *(simulator)* Back off while the control socket keeps failing

### 📦 Dependencies

- *(deps)* Bump rust-embed
- *(deps)* Update Cargo.lock files

## [0.10.0] - 2026-10-11

### 💥 Breaking Changes

- [**breaking**] Replace Emission with separate phase and intensity buffers
- [**breaking**] Talk to the devices over UDP and let the user run the Driver

## [0.9.0] - 2026-09-19

### 💥 Breaking Changes

- *(cpu)* [**breaking**] Update the CPU firmware over EtherCAT with A/B slots and rollback

### 🚀 Features

- *(link-remote)* Discover the simulator over mDNS alongside the appliance

### 🐛 Bug Fixes

- *(fpga)* Make the output mask independent of the bank
- *(simulator)* Color transducer markers by phase hue and amplitude value

## [0.8.0] - 2026-09-11

### 🚀 Features

- *(core)* Add runtime-agnostic waiting primitives and a minimal executor

### 📦 Dependencies

- *(deps)* Bump anyhow, crossbeam-epoch and chacha20 to clear RustSec advisories

## [0.7.0] - 2026-08-31

### 💥 Breaking Changes

- [**breaking**] Return a Result from DcSysTime::now instead of saturating a bad host clock
- [**breaking**] Unify unit accessors on the DSL symbol names across Rust, C#, and Python
- [**breaking**] Type and name the remaining API rough edges (CycleOutcome, samples_per_period, Nyquist error, uniform_transducer)

### 🚀 Features

- *(link-remote)* Enable the discovery feature by default

## [0.6.0] - 2026-08-04

### 💥 Breaking Changes

- [**breaking**] Encapsulate LinkStatus and CycleOutcome behind accessors

## [0.5.0] - 2026-08-03

### 💥 Breaking Changes

- [**breaking**] Rename legacy drive terminology to emission
- *(appliance)* [**breaking**] Ship the EtherCAT master as a zero-config appliance

### 🚀 Features

- *(console)* Distribute via cargo-dist with installers and in-app auto-update

### 🐛 Bug Fixes

- Write logs through a non-blocking writer in every binary

## [0.4.0] - 2026-07-27

### 📦 Dependencies

- *(deps)* Bump the cargo-minor group across 5 directories with 2 updates
- *(deps)* Bump cc in the cargo-minor group across 1 directory

## [0.3.0] - 2026-07-14

### 🚀 Features

- *(simulator)* Make the field canvas follow the window size
- *(simulator)* Add slice size and resolution controls

### 🐛 Bug Fixes

- Use DcSysTime::now() as the EtherCAT system time source
- *(simulator)* Keep the slice and camera when a client reconnects

## [0.2.0] - 2026-07-09

### 🚀 Features

- *(simulator)* Add GPIO output display, MSAA, and slice rotation controls

### 📦 Dependencies

- *(deps)* Bump wgpu from 29.0.3 to 30.0.0 in /simulator/frontend

## [0.1.0] - 2026-07-06

### 🚀 Features

- Send client geometry over RemoteLink and expand the simulator
- Derive simulator device count from client geometry

# Console

## [0.16.0] - 2026-12-16

### 🐛 Bug Fixes

- *(deps)* Bump serde to 1.0.230, serde_json to 1.0.157 and dompurify for audit

### 📦 Dependencies

- *(deps)* Update outdated dependencies

## [0.15.0] - 2026-12-01

### 📦 Dependencies

- *(deps)* Bump url to 2.5.9 and refresh cargo-deny ignores and allowed licenses

## [0.13.0] - 2026-10-27

### 💥 Breaking Changes

- [**breaking**] Remove server link and rename UdpOption to TransportOption
- [**breaking**] Trim public surface (consolidate open timeouts, drop STM generators and runtime re-exports)
- [**breaking**] Remove udp::discover
- [**breaking**] Drop the simulator control port, emulator GPU/polars/ClientApi and console self-updater

### 📦 Dependencies

- *(deps)* Update dependencies and align default-features

## [0.12.0] - 2026-10-19

### 💥 Breaking Changes

- [**breaking**] Take the port in Interface::Simulator

### 🐛 Bug Fixes

- *(console)* Cap the server log and keep status lines out of it
- *(server)* Reject a zero retry interval
- Reject a zero server port and check a zero ServerLink timeout at open

### 📦 Dependencies

- *(deps)* Bump eframe from 0.36.2 to 0.37.0 in /console (#360)

## [0.11.0] - 2026-10-15

### 💥 Breaking Changes

- [**breaking**] Add Link with ServerLink and autd3-server, rename TransportOption to UdpOption

## [0.10.1] - 2026-10-12

### 📦 Dependencies

- *(deps)* Update Cargo.lock files

## [0.10.0] - 2026-10-11

### 💥 Breaking Changes

- [**breaking**] Remove the appliance
- [**breaking**] Talk to the devices over UDP and let the user run the Driver

### 🚀 Features

- *(console)* Confirm the firmware OTA against the versions read back from the bus

## [0.9.0] - 2026-09-19

### 🚀 Features

- *(fpga)* Update the FPGA bitstream over EtherCAT with a golden fallback image

### 🐛 Bug Fixes

- *(core)* Disable ANSI colors in init_tracing when the output is not a terminal

## [0.8.0] - 2026-09-11

### 🐛 Bug Fixes

- *(console)* Enable eframe links feature so Open in browser works

### 📦 Dependencies

- *(deps)* Bump anyhow, crossbeam-epoch and chacha20 to clear RustSec advisories

## [0.7.0] - 2026-08-31

### 🐛 Bug Fixes

- Open the appliance in a browser by its mDNS name

## [0.6.1] - 2026-08-24

### 📦 Dependencies

- *(deps)* Bump eframe from 0.35.0 to 0.36.0 in /console
- *(deps)* Bump the cargo-minor group across 2 directories with 1 update

## [0.6.0] - 2026-08-04

### 🚀 Features

- Rename `autd3-appliance list` to `scan`

### 🐛 Bug Fixes

- *(appliance)* Tolerate bus and uplink states this client does not know

## [0.5.0] - 2026-08-03

### 💥 Breaking Changes

- *(appliance)* [**breaking**] Ship the EtherCAT master as a zero-config appliance

### 🚀 Features

- *(console)* Distribute via cargo-dist with installers and in-app auto-update

### 🐛 Bug Fixes

- *(console)* Bundle twincat-cli again by building it in CI

## [0.4.0] - 2026-07-27

### 📦 Dependencies

- *(deps)* Bump the cargo-minor group across 5 directories with 2 updates
- *(deps)* Bump cc in the cargo-minor group across 1 directory

## [0.1.0] - 2026-07-06

### 🚀 Features

- Derive simulator device count from client geometry

# Firmware

## [0.16.1] - 2026-12-18

### 🐛 Bug Fixes

- *(fpga)* Fire SysTime transitions on the index update so index 0 is not skipped
- *(firmware)* Reconfigure the MMCM over DRP so fine phase shift survives frequency changes

## [0.16.0] - 2026-12-16

### 🚀 Features

- Accept SyncIdx, SysTime and Gpio transitions into infinite-loop banks
- Make the ultrasound frequency selectable via the dynamic-freq feature

### 📦 Dependencies

- *(deps)* Update outdated dependencies

## [0.15.0] - 2026-12-01

### 💥 Breaking Changes

- *(fpga)* [**breaking**] Split transition pending into pattern and modulation bits
- *(wire)* [**breaking**] Drop reserved bytes from payloads and FrameReply
- [**breaking**] Reject odd-length modulation buffer writes
- [**breaking**] Reject transition modes that do not match the loop of the target bank

### 🚀 Features

- *(fpga)* Accumulate phase-lock sync quality statistics readable over the bus
- *(fpga)* Measure the SYNC_IN to clock phase with a carry-chain TDC readable over the bus

### 🐛 Bug Fixes

- *(fpga)* Assert UPDATE once when SYS_TIME stalls at 0
- *(firmware)* Write OTA image status before identity fields on commit
- *(firmware)* Record trial boot attempt before board initialization
- *(fpga)* Gate failsafe after the pulse width table
- *(fpga)* Keep finite loop running while another bank transition is pending

### 📦 Dependencies

- *(deps)* Bump etherparse to 0.21.1 for RUSTSEC-2026-0596

## [0.14.0] - 2026-11-09

### 💥 Breaking Changes

- *(autd3-rs)* [**breaking**] Return telemetry and FPGA state with each reply instead of separate reads

### 🚀 Features

- *(autd3-rs)* Estimate device clock from round-trip bounds
- *(autd3-rs)* Make FPGA sync phase-lock gains configurable in FpgaConfig

## [0.13.0] - 2026-10-27

### 💥 Breaking Changes

- [**breaking**] Make heartbeat user-driven and disable the host failsafe by default
- [**breaking**] Remove the command-layer SEQ, Reset and dedup, and make Client::open synchronous
- [**breaking**] Report PTP lock and PTP failsafe per device in DeviceStatus
- [**breaking**] Wrap the wire error types in PayloadError instead of mirroring their variants
- *(firmware)* [**breaking**] Interleave raw pattern data, move bitstream parsing to fpga_bitstream, unpack phase depths in wire and check payload layouts with a macro
- *(firmware)* [**breaking**] Drop Disposition, consume the config reset request without an RMW and check wire layouts with assert_layout
- [**breaking**] Drop firmware-side transition checks, retries, ICMPv6 echo and internal CpuConfig fields and replace UpdateActivate with Reboot
- *(cpu-config)* [**breaking**] Leave ptp.max_freq_ppb and path_delay_filter_shift range checks to the device
- [**breaking**] Report failsafe_active for any failsafe cause in DeviceStatus

### 🚀 Features

- *(fpga)* Phase-lock the system clock to SYNC_IN with MMCM fine phase shift
- Add DEFAULT const to CpuConfig, PtpConfig and FpgaConfig

### 📦 Dependencies

- *(deps)* Update dependencies and align default-features

## [0.12.0] - 2026-10-19

### 💥 Breaking Changes

- [**breaking**] Add exec_lead to start processing a frame on the same 1 ms boundary on every device
- [**breaking**] Send Pattern as a single WritePatternFused frame

### 🚀 Features

- Stamp EXEC_AT in microseconds and start the frame exactly at it

## [0.11.0] - 2026-10-15

### 💥 Breaking Changes

- [**breaking**] Bound PtpConfig max_freq_ppb and path_delay_filter_shift with MaxFreqPpb/PathDelayFilterShift types
- [**breaking**] Stop the output from the FPGA when the CPU firmware stops (CPU watchdog)

### 🚀 Features

- Add opt-in automatic recovery of lost devices

### 📦 Dependencies

- *(deps)* Bump enum-map from 2.7.3 to 3.1.0

## [0.10.1] - 2026-10-12

### 🐛 Bug Fixes

- *(firmware)* Count an FPGA init failure after reconfiguration as a boot failure
- *(firmware)* Publish the PTP unlocked time as atomics instead of reading the node with interrupts masked
- *(firmware)* Keep frame-derived PTP offsets from overflowing in the servo and the time step
- *(firmware)* Drop UDP datagrams whose source is not a link-local unicast address
- *(firmware)* Keep the update session when UpdateBegin carries an invalid payload
- *(firmware)* Drop the barrier after the CTL_FLAG latch write
- *(firmware)* Count TX buffer and pause advertisement failures at boot and state overflow-checks
- *(fpga)* Clear the latch results when ENABLE drops
- *(fpga)* Make the CAT_SYNC0 to GPIO_OUT passthrough a false path
- *(wire)* Describe SyncNotReady and UpdateActivating without a fixed cause or delay
- *(wire)* Make PhaseDepth::pack truncate an oversized 8-bit input like the 4-bit path

### ⚡ Performance

- *(firmware)* Select the write bank and page once per WritePatternPhase frame

## [0.10.0] - 2026-10-11

### 💥 Breaking Changes

- [**breaking**] Replace Emission with separate phase and intensity buffers
- *(fpga)* [**breaking**] Take sync times in ticks, validate configs at the latch, capture the CPU bus in IOBs, and gate the output on failsafe
- *(firmware)* [**breaking**] Replace EtherCAT with a UDP transport and PTP synchronization
- [**breaking**] Talk to the devices over UDP and let the user run the Driver

## [0.9.0] - 2026-09-19

### 💥 Breaking Changes

- [**breaking**] Narrow the public surface — hide echocat internals, encode-layer types, and dead re-exports
- *(cpu)* [**breaking**] Close the ISR/main-loop drain and tx publish races
- *(cpu)* [**breaking**] Update the CPU firmware over EtherCAT with A/B slots and rollback

### 🚀 Features

- *(fpga)* Update the FPGA bitstream over EtherCAT with a golden fallback image

### 🐛 Bug Fixes

- *(fpga)* Make the output mask independent of the bank
- *(fpga)* Hold same-bank finite loop requests in the swapchain
- *(cpu)* Validate fused pattern and modulation commands before writing to the FPGA
- *(fpga)* Rebuild the resync target from the edge-time sys_time
- *(fpga)* Filter CTL_FLAG reads, reset on lock loss, and latch DEBUG_VALUE

## [0.6.0] - 2026-08-04

### 💥 Breaking Changes

- [**breaking**] Make wire enums non-exhaustive and rename Telemetry::COUNT

## [0.4.0] - 2026-07-27

### 💥 Breaking Changes

- [**breaking**] Remove the XorHash command and fold patternsoak into perftest
- [**breaking**] Reject modulation/STM buffers smaller than two samples
- [**breaking**] Unify in_flight naming to inflight

### 🚀 Features

- Expose SYNC0 resync count via SyncResync telemetry
- Fuse pattern/modulation write+config+bank-change into one frame

### 🐛 Bug Fixes

- *(fpga)* Synchronize async THERMO input with a 2FF synchronizer
- *(fpga)* Hard-resync synchronizer on SYNC0 slip to stop permanent drift
- *(fpga)* Gate controller start-up on clk_wiz locked
- Drive unused XDCR_OUT bits low
- Use ram_style attribute for writable RAM macro
- Correct FOCUS_TR_X_MAX off-by-one by deriving coord/emission constants from FPGA sources
- Make stop() write a null pattern instead of clearing the output mask

### ⚡ Performance

- *(fpga)* Gate ec_time_to_sys_time conversion to resync window
- *(fpga)* Gate BRAM read ports with ENB to cut dynamic power
- *(fpga)* Gate ATAN and small BRAM read ports with EN
- *(fpga)* Gate swapchain_timer dividers to one division per 40kHz period
- *(fpga)* Skip the focus_calc datapath for unused foci
- *(fpga)* Drop the pwm_preconditioner snapshot stage to halve its flip-flops
- Write FPGA_STATE only when it changes

## [0.3.0] - 2026-07-14

### 💥 Breaking Changes

- [**breaking**] Add CPU emergency stop, EtherCAT-loss failsafe and receive telemetry

### 🚀 Features

- Ship prebuilt CPU platform object for standalone firmware builds
- Derive Sync0 cycle from the ESC register instead of estimating it in the FPGA
- Expose pattern/mod stop and transition-pending bits in FpgaState

### 🐛 Bug Fixes

- *(cpu)* Make the Reset FIFO flush race-free with a generation counter
- *(cpu)* Write tx frame data before ack and qualify _sTx volatile
- *(cpu)* Bound bsp/FPGA waits and fix DC reads; add ERR_FPGA_TIMEOUT/ERR_SYNC_NOT_READY
- *(cpu)* Avoid torn 64-bit DC register reads in port.c
- *(gpio)* Respect EmulateGpioIn in TransitionMode::Gpio
- *(fpga)* Spread SYS_TIME correction timing to avoid Sync0-periodic noise
- *(fpga)* Saturate sync_time_diff, guard sync-update race and timer/CDC windows

## [0.2.0] - 2026-07-09

### 💥 Breaking Changes

- [**breaking**] Read FPGA firmware version alongside CPU in read_firmware_version

### 🐛 Bug Fixes

- *(firmware)* Add memory barrier around FPGA BRAM destination-register switches

## [0.1.0] - 2026-07-06

### 🚀 Features

- Initial implementation of autd3-sdk
- *(emulator)* Add autd3-rs-firmware-emulator crate with Audit test link
- Add Silencer command
- Add generic client-side state validation and Clear command
- Add per-device push_each command routing with Nop padding
- Add compressed Gain STM send via WritePatternCompressed
- Add control datagrams (force fan, FPGA state read, output mask, phase correction, PWE table, GPIO)
- Expose LoopBehavior and TransitionMode on playback commands
- Validate transition mode against loop behavior with sys-time margin

### 🐛 Bug Fixes

- Rename GpioOut::IsPatternMode to IsStmMode
