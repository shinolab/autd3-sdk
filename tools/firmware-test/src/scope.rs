use std::ffi::c_void;
use std::time::{Duration, Instant};

use anyhow::{Context, Result, bail};
use autd3_rs::common::ULTRASOUND_PERIOD;
use libloading::{Library, Symbol};

use crate::Ctx;

pub(crate) struct Scope {
    lib: Library,
    handle: i16,
    timebase: u32,
    dt_ns: u32,
    max: i16,
}

pub(crate) struct Wave {
    pub(crate) rises: Vec<f64>,
    falls: Vec<f64>,
    ends_high: bool,
}

struct Square {
    period: f64,
    duty: f64,
    center: f64,
}

#[derive(Clone, Copy)]
pub(crate) enum Expect {
    Low,
    Square(f64),
    Clock(Duration),
}

fn pico(status: u32, name: &str) -> Result<()> {
    if status != 0 {
        bail!("{name} failed with PICO_STATUS {status:#x}");
    }
    Ok(())
}

pub(crate) fn verdict(ok: bool) -> &'static str {
    if ok { "[OK]" } else { "[FAIL]" }
}

pub(crate) fn channel_name(channel: usize) -> String {
    format!("device {} GPIO[{}]", channel / 2, channel % 2)
}

impl Scope {
    pub(crate) fn open() -> Result<Self> {
        let lib = unsafe { Library::new(libloading::library_filename("ps5000a")) }
            .context("loading the PicoSDK ps5000a library")?;
        let mut scope = Self {
            lib,
            handle: 0,
            timebase: 0,
            dt_ns: 0,
            max: 0,
        };
        let mut handle = 0;
        let mut status =
            unsafe {
                scope.sym::<unsafe extern "C" fn(*mut i16, *const i8, i32) -> u32>(
                    "ps5000aOpenUnit",
                )?(&raw mut handle, std::ptr::null(), 0)
            };
        scope.handle = handle;
        if matches!(status, 0x119 | 0x11E) {
            status = unsafe {
                scope.sym::<unsafe extern "C" fn(i16, u32) -> u32>("ps5000aChangePowerSource")?(
                    scope.handle,
                    status,
                )
            };
        }
        pico(status, "ps5000aOpenUnit")?;
        for channel in 0..4 {
            pico(
                unsafe {
                    scope.sym::<unsafe extern "C" fn(i16, i32, i16, i32, i32, f32) -> u32>(
                        "ps5000aSetChannel",
                    )?(scope.handle, channel, 1, 1, 5, 0.0)
                },
                "ps5000aSetChannel",
            )?;
        }
        let mut max = 0;
        pico(
            unsafe {
                scope.sym::<unsafe extern "C" fn(i16, *mut i16) -> u32>("ps5000aMaximumValue")?(
                    scope.handle,
                    &raw mut max,
                )
            },
            "ps5000aMaximumValue",
        )?;
        let mut dt_ns = 0;
        let timebase = {
            let get_timebase =
                scope.sym::<unsafe extern "C" fn(i16, u32, i32, *mut i32, *mut i32, u32) -> u32>(
                    "ps5000aGetTimebase",
                )?;
            let mut max_samples = 0;
            (0..64)
                .find(|&timebase| {
                    (unsafe {
                        get_timebase(
                            scope.handle,
                            timebase,
                            1,
                            &raw mut dt_ns,
                            &raw mut max_samples,
                            0,
                        )
                    }) == 0
                })
                .context("the PicoScope offers no timebase with four channels enabled")?
        };
        scope.max = max;
        scope.timebase = timebase;
        scope.dt_ns = u32::try_from(dt_ns)?;
        Ok(scope)
    }

    fn sym<T>(&self, name: &str) -> Result<Symbol<'_, T>> {
        unsafe { self.lib.get(name) }
            .with_context(|| format!("{name} is not in the PicoSDK ps5000a library"))
    }

    fn samples(&self, window: Duration) -> Result<i32> {
        Ok(i32::try_from(window.as_nanos() / u128::from(self.dt_ns))?)
    }

    pub(crate) fn arm(&self, window: Duration, trigger: Option<i32>) -> Result<()> {
        let samples = self.samples(window)?;
        let (enable, source) = trigger.map_or((0, 0), |channel| (1, channel));
        pico(
            unsafe { self.sym::<unsafe extern "C" fn(i16) -> u32>("ps5000aStop")?(self.handle) },
            "ps5000aStop",
        )?;
        pico(
            unsafe {
                self.sym::<unsafe extern "C" fn(i16, i16, i32, i16, i32, u32, i16) -> u32>(
                    "ps5000aSetSimpleTrigger",
                )?(self.handle, enable, source, self.max / 10 * 3, 2, 0, 0)
            },
            "ps5000aSetSimpleTrigger",
        )?;
        pico(
            unsafe {
                self.sym::<unsafe extern "C" fn(
                    i16,
                    i32,
                    i32,
                    u32,
                    *mut i32,
                    u32,
                    *const c_void,
                    *const c_void,
                ) -> u32>("ps5000aRunBlock")?(
                    self.handle,
                    samples / 10,
                    samples - samples / 10,
                    self.timebase,
                    std::ptr::null_mut(),
                    0,
                    std::ptr::null(),
                    std::ptr::null(),
                )
            },
            "ps5000aRunBlock",
        )
    }

    pub(crate) async fn collect(&self, window: Duration, timeout: Duration) -> Result<[Wave; 4]> {
        let started = Instant::now();
        loop {
            let mut ready = 0;
            pico(
                unsafe {
                    self.sym::<unsafe extern "C" fn(i16, *mut i16) -> u32>("ps5000aIsReady")?(
                        self.handle,
                        &raw mut ready,
                    )
                },
                "ps5000aIsReady",
            )?;
            if ready != 0 {
                break;
            }
            if started.elapsed() > timeout {
                bail!("the PicoScope did not trigger within {timeout:?}");
            }
            tokio::time::sleep(Duration::from_millis(1)).await;
        }
        let samples = self.samples(window)?;
        let len = usize::try_from(samples)?;
        let mut buffers: [Vec<i16>; 4] = std::array::from_fn(|_| vec![0; len]);
        for (channel, buffer) in (0..).zip(&mut buffers) {
            pico(
                unsafe {
                    self.sym::<unsafe extern "C" fn(i16, i32, *mut i16, i32, u32, i32) -> u32>(
                        "ps5000aSetDataBuffer",
                    )?(self.handle, channel, buffer.as_mut_ptr(), samples, 0, 0)
                },
                "ps5000aSetDataBuffer",
            )?;
        }
        let mut count = u32::try_from(samples)?;
        let mut overflow = 0i16;
        pico(
            unsafe {
                self.sym::<unsafe extern "C" fn(i16, u32, *mut u32, u32, i32, u32, *mut i16) -> u32>(
                    "ps5000aGetValues",
                )?(self.handle, 0, &raw mut count, 1, 0, 0, &raw mut overflow)
            },
            "ps5000aGetValues",
        )?;
        if overflow != 0 {
            bail!(
                "channels {overflow:#06b} left the ±500 mV range: the probes must be x10 on 3.3 V logic"
            );
        }
        let count = usize::try_from(count)?;
        Ok(buffers.map(|buffer| self.wave(&buffer[..count])))
    }

    fn wave(&self, samples: &[i16]) -> Wave {
        let (low, high) = (self.max / 5, self.max / 5 * 2);
        let dt = f64::from(self.dt_ns);
        let mut is_high = samples.first().is_some_and(|&s| s > high);
        let mut wave = Wave {
            rises: Vec::new(),
            falls: Vec::new(),
            ends_high: false,
        };
        for (i, &s) in samples.iter().enumerate() {
            if !is_high && s > high {
                is_high = true;
                wave.rises.push(i as f64 * dt);
            } else if is_high && s < low {
                is_high = false;
                wave.falls.push(i as f64 * dt);
            }
        }
        wave.ends_high = is_high;
        wave
    }
}

impl Drop for Scope {
    fn drop(&mut self) {
        if self.handle > 0
            && let Ok(close) = self.sym::<unsafe extern "C" fn(i16) -> u32>("ps5000aCloseUnit")
        {
            unsafe { close(self.handle) };
        }
    }
}

impl Wave {
    fn square(&self) -> Option<Square> {
        let (&first, &last) = (self.rises.first()?, self.rises.last()?);
        let periods = self.rises.len() - 1;
        let falls = &self.falls[self.falls.partition_point(|&f| f < first)..];
        let first_fall = *falls.first()?;
        if periods == 0 {
            return None;
        }
        let high: f64 = self
            .rises
            .iter()
            .zip(falls)
            .take(periods)
            .map(|(r, f)| f - r)
            .sum();
        Some(Square {
            period: (last - first) / periods as f64,
            duty: high / (last - first),
            center: f64::midpoint(first, first_fall),
        })
    }

    fn describe(&self) -> String {
        match self.square() {
            Some(s) => format!("duty {:.2}%, period {:.0} ns", s.duty * 100.0, s.period),
            None if self.rises.is_empty() && self.falls.is_empty() => if self.ends_high {
                "stuck high"
            } else {
                "no output"
            }
            .to_string(),
            None => format!(
                "{} rising and {} falling edge(s)",
                self.rises.len(),
                self.falls.len()
            ),
        }
    }
}

impl Ctx<'_> {
    pub(crate) fn scope(&self) -> Result<&Scope> {
        self.scope.as_ref().context(
            "the GPIO waveform checks need the PicoScope, which is not opened with --simulator",
        )
    }
}

pub(crate) async fn expect(
    ctx: &Ctx<'_>,
    label: &str,
    channels: [Option<Expect>; 4],
    offsets: &[(usize, usize, Duration)],
) -> Result<()> {
    let scope = ctx.scope()?;
    tokio::time::sleep(Duration::from_millis(100)).await;
    let window = Duration::from_millis(1);
    scope.arm(window, None)?;
    let waves = scope.collect(window, Duration::from_secs(1)).await?;
    let period = ULTRASOUND_PERIOD.as_nanos() as f64;
    println!("-- {label}");
    for (channel, (expected, wave)) in channels.iter().zip(&waves).enumerate() {
        let (ok, expected) = match expected {
            None => continue,
            Some(Expect::Low) => (
                wave.rises.is_empty() && wave.falls.is_empty() && !wave.ends_high,
                "no output".to_string(),
            ),
            Some(Expect::Square(duty)) => (
                wave.square().is_some_and(|s| {
                    (s.duty - duty).abs() < 0.005 && (s.period - period).abs() < period / 1000.0
                }),
                format!("duty {:.2}%", duty * 100.0),
            ),
            Some(Expect::Clock(clock)) => {
                let clock = clock.as_nanos() as f64;
                (
                    wave.square().is_some_and(|s| {
                        (s.duty - 0.5).abs() < 0.005 && (s.period - clock).abs() < clock / 1000.0
                    }),
                    format!("duty 50.00%, period {clock:.0} ns"),
                )
            }
        };
        println!(
            "  {} {}: {} (expected {expected})",
            verdict(ok),
            channel_name(channel),
            wave.describe()
        );
    }
    let wrap = |t: f64| (t + period / 2.0).rem_euclid(period) - period / 2.0;
    for &(from, to, expected) in offsets {
        let expected = expected.as_nanos() as f64;
        let measured = waves[from]
            .square()
            .zip(waves[to].square())
            .map(|(a, b)| wrap(b.center - a.center));
        let ok = measured.is_some_and(|m| wrap(m - expected).abs() < 100.0);
        println!(
            "  {} {} -> {}: {} (expected {expected:.0} ns)",
            verdict(ok),
            channel_name(from),
            channel_name(to),
            measured.map_or_else(|| "no square wave".to_string(), |m| format!("{m:.0} ns"))
        );
    }
    Ok(())
}
