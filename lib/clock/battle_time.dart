/// The time left until the battle time [until] at [now]; none once it is past
/// or before the host's first message.
Duration remainingOf(Duration until, Duration? now) =>
    now == null || until < now ? Duration.zero : until - now;
