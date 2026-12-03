use alloc::boxed::Box;
use core::future::{Future, poll_fn};
use core::net::SocketAddrV6;
use core::pin::pin;
use core::task::Poll;
use core::time::Duration;

pub type TransportError = Box<dyn core::error::Error + Send + Sync>;

pub trait Transport {
    type Instant: Copy;
    type Error: core::error::Error + Send + Sync + 'static;

    fn now(&self) -> Self::Instant;

    fn signed_nanos_between(earlier: Self::Instant, later: Self::Instant) -> i128;

    fn after(instant: Self::Instant, duration: Duration) -> Self::Instant;

    fn sleep_until(&self, deadline: Self::Instant) -> impl Future<Output = ()>;

    fn all_devices_dst(&self) -> SocketAddrV6;

    fn send_to(
        &self,
        dst: SocketAddrV6,
        datagram: &[u8],
    ) -> impl Future<Output = Result<(), Self::Error>>;

    #[expect(clippy::type_complexity)]
    fn try_recv_from(
        &self,
        buf: &mut [u8],
    ) -> Result<Option<(usize, SocketAddrV6, Self::Instant)>, Self::Error>;

    fn readable(&self) -> impl Future<Output = Result<(), Self::Error>>;

    fn readable_until(
        &self,
        deadline: Self::Instant,
    ) -> impl Future<Output = Result<bool, Self::Error>> {
        async move {
            let mut readable = pin!(self.readable());
            let mut expired = pin!(self.sleep_until(deadline));
            poll_fn(|cx| {
                if let Poll::Ready(ready) = readable.as_mut().poll(cx) {
                    return Poll::Ready(ready.map(|()| true));
                }
                expired.as_mut().poll(cx).map(|()| Ok(false))
            })
            .await
        }
    }

    fn sleep(&self, duration: Duration) -> impl Future<Output = ()> {
        async move { self.sleep_until(Self::after(self.now(), duration)).await }
    }
}
