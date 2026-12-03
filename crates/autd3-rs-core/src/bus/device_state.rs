#[derive(Debug, Clone, Copy, PartialEq, Eq)]
#[non_exhaustive]
pub enum DeviceState {
    Ready,
    Syncing,
}

impl core::fmt::Display for DeviceState {
    fn fmt(&self, f: &mut core::fmt::Formatter<'_>) -> core::fmt::Result {
        match self {
            DeviceState::Ready => write!(f, "READY"),
            DeviceState::Syncing => write!(f, "SYNCING"),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn display_names_the_state() {
        assert_eq!(DeviceState::Ready.to_string(), "READY");
        assert_eq!(DeviceState::Syncing.to_string(), "SYNCING");
    }
}
