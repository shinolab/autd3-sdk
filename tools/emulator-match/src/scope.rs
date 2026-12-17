use std::ffi::c_void;
use std::time::{Duration, Instant};

use anyhow::{Context, Result, bail};
use libloading::{Library, Symbol};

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

fn pico(status: u32, name: &str) -> Result<()> {
    if status != 0 {
        bail!("{name} failed with PICO_STATUS {status:#x}");
    }
    Ok(())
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

    pub(crate) fn arm(&self, window: Duration, trigger_channel: i32) -> Result<()> {
        let samples = self.samples(window)?;
        pico(
            unsafe { self.sym::<unsafe extern "C" fn(i16) -> u32>("ps5000aStop")?(self.handle) },
            "ps5000aStop",
        )?;
        pico(
            unsafe {
                self.sym::<unsafe extern "C" fn(i16, i16, i32, i16, i32, u32, i16) -> u32>(
                    "ps5000aSetSimpleTrigger",
                )?(self.handle, 1, trigger_channel, self.max / 10 * 3, 2, 0, 0)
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
        let (low, high) = (self.max / 5, self.max / 5 * 2);
        let dt = f64::from(self.dt_ns);
        Ok(buffers.map(|buffer| {
            let samples = &buffer[..count];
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
        }))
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
    pub(crate) fn is_high_at(&self, t: f64) -> bool {
        let starts_high = match (self.rises.first(), self.falls.first()) {
            (Some(rise), Some(fall)) => fall < rise,
            (None, Some(_)) => true,
            (_, None) => self.rises.is_empty() && self.ends_high,
        };
        self.rises.partition_point(|&r| r <= t) + usize::from(starts_high)
            > self.falls.partition_point(|&f| f <= t)
    }
}
