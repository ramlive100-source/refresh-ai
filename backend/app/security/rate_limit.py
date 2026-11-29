import asyncio
import time
from collections import defaultdict, deque
from typing import Protocol

from app.core.errors import RateLimitedError


class RateLimiter(Protocol):
    async def check(self, key: str, limit: int, window_seconds: int = 60) -> None:
        """Raise RateLimitedError if key exceeds limit within window."""


class InMemorySlidingWindowRateLimiter:
    """Thread/async-safe per-process sliding window rate limiter fallback."""

    def __init__(self) -> None:
        self._buckets: dict[str, deque[float]] = defaultdict(deque)
        self._lock = asyncio.Lock()

    async def check(self, key: str, limit: int, window_seconds: int = 60) -> None:
        now = time.monotonic()
        cutoff = now - window_seconds
        async with self._lock:
            bucket = self._buckets[key]
            while bucket and bucket[0] < cutoff:
                bucket.popleft()
            if len(bucket) >= limit:
                raise RateLimitedError()
            bucket.append(now)


class RedisSlidingWindowRateLimiter:
    """Optional Redis-backed sliding window rate limiter with graceful in-memory fallback."""

    def __init__(self, redis_url: str) -> None:
        self._redis_url = redis_url
        self._fallback = InMemorySlidingWindowRateLimiter()
        self._client = None

    async def _get_client(self):
        if self._client is None:
            import redis.asyncio as aioredis

            self._client = aioredis.from_url(self._redis_url, decode_responses=True)
        return self._client

    async def check(self, key: str, limit: int, window_seconds: int = 60) -> None:
        try:
            client = await self._get_client()
            now_ms = int(time.time() * 1000)
            window_start = now_ms - (window_seconds * 1000)
            redis_key = f"refresh_ai:rl:{key}"
            pipe = client.pipeline()
            pipe.zremrangebyscore(redis_key, 0, window_start)
            pipe.zadd(redis_key, {f"{now_ms}-{id(pipe)}": now_ms})
            pipe.zcard(redis_key)
            pipe.expire(redis_key, window_seconds + 5)
            _, _, count, _ = await pipe.execute()
            if int(count) > limit:
                raise RateLimitedError()
        except RateLimitedError:
            raise
        except Exception:
            await self._fallback.check(key, limit, window_seconds)

