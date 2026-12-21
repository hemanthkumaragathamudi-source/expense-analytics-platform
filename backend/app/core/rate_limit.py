from collections import deque
import threading
import time
from typing import Deque, Dict, Optional, Tuple


class SlidingWindowRateLimiter:
    """Thread-safe in-memory per-client sliding-window rate limiter.

    Intended as a baseline protection layer for single-instance deployments
    (development/staging/small single-worker containers). Multi-worker or
    horizontally scaled production deployments should enforce edge/reverse-proxy
    rate limiting in addition to application limits.
    """

    def __init__(self, max_buckets: int = 10000) -> None:
        self._max_buckets = max_buckets
        self._lock = threading.Lock()
        self._buckets: Dict[Tuple[str, str], Deque[float]] = {}

    def check_and_record(
        self,
        bucket_name: str,
        client_key: str,
        limit: int,
        window_seconds: int,
        now: Optional[float] = None,
    ) -> Tuple[bool, int]:
        """Record a request if under quota.

        Returns (allowed, retry_after_seconds).
        """
        current = time.monotonic() if now is None else now
        cutoff = current - window_seconds
        key = (bucket_name, client_key)

        with self._lock:
            self._evict_stale_if_needed(cutoff)
            timestamps = self._buckets.get(key)
            if timestamps is None:
                timestamps = deque()
                self._buckets[key] = timestamps

            while timestamps and timestamps[0] <= cutoff:
                timestamps.popleft()

            if len(timestamps) >= limit:
                retry_after = max(1, int(window_seconds - (current - timestamps[0])) + 1)
                return False, retry_after

            timestamps.append(current)
            return True, 0

    def reset(self) -> None:
        with self._lock:
            self._buckets.clear()

    def _evict_stale_if_needed(self, cutoff: float) -> None:
        if len(self._buckets) < self._max_buckets:
            return
        stale_keys = [
            key
            for key, queue in self._buckets.items()
            if not queue or queue[-1] <= cutoff
        ]
        for key in stale_keys:
            del self._buckets[key]
        while len(self._buckets) >= self._max_buckets:
            oldest_key = next(iter(self._buckets))
            del self._buckets[oldest_key]
