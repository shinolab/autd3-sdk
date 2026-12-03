use alloc::collections::VecDeque;
#[cfg(feature = "std")]
use autd3_rs_core::MAX_DEVICES;

use crate::error::Error;
use crate::response::Response;
use crate::transport::Transport;

use super::Controller;

#[cfg(feature = "std")]
#[derive(Debug, Default)]
pub struct InflightFrames<const N: usize = MAX_DEVICES> {
    frames: VecDeque<(u16, Option<Response<N>>)>,
}

#[cfg(not(feature = "std"))]
#[derive(Debug, Default)]
pub struct InflightFrames<const N: usize> {
    frames: VecDeque<(u16, Option<Response<N>>)>,
}

impl<const N: usize> InflightFrames<N> {
    pub fn push(&mut self, msg_id: u16) {
        self.frames.push_back((msg_id, None));
    }

    #[must_use]
    pub fn len(&self) -> usize {
        self.frames.len()
    }

    #[must_use]
    pub fn is_empty(&self) -> bool {
        self.frames.is_empty()
    }

    pub async fn collect_oldest<T: Transport>(
        &mut self,
        controller: &Controller<T, N>,
    ) -> Result<Option<Response<N>>, Error> {
        while let Some((_, oldest)) = self.frames.front()
            && !oldest.as_ref().is_some_and(Response::<N>::has_all_replies)
        {
            let reply = controller.recv().await?;
            if let Some((_, response)) = self
                .frames
                .iter_mut()
                .find(|(msg_id, _)| *msg_id == reply.msg_id)
            {
                response
                    .get_or_insert_with(|| Response::for_devices(controller.num_devices()))
                    .record_reply(reply);
            }
        }
        Ok(self.frames.pop_front().and_then(|(_, response)| response))
    }
}
