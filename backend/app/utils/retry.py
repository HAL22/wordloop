import asyncio
import logging
from collections.abc import Awaitable, Callable
from typing import TypeVar

logger = logging.getLogger(__name__)

T = TypeVar("T")


async def with_retry(
    fn: Callable[[], Awaitable[T]],
    *,
    max_attempts: int = 3,
    base_delay: float = 0.5,
    label: str = "operation",
) -> T:
    last_error: Exception | None = None
    for attempt in range(1, max_attempts + 1):
        try:
            return await fn()
        except Exception as exc:
            last_error = exc
            if attempt == max_attempts or not _retryable(exc):
                break
            delay = base_delay * (2 ** (attempt - 1))
            logger.warning(
                "%s failed (attempt %s/%s): %s; retrying in %.1fs",
                label,
                attempt,
                max_attempts,
                exc,
                delay,
            )
            await asyncio.sleep(delay)
    assert last_error is not None
    raise last_error


def _retryable(exc: Exception) -> bool:
    name = type(exc).__name__
    if name in {"UnregisteredError", "SenderIdMismatchError"}:
        return False
    code = str(getattr(exc, "code", "") or "")
    return code not in {
        "registration-token-not-registered",
        "invalid-registration-token",
        "mismatched-credential",
    }
