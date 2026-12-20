import hmac

from fastapi import Depends, Header, HTTPException, status

from app.core.config import Settings, get_settings

_WEAK_WORKER_SECRETS = {"", "dev-worker-secret", "change-me-in-production"}


async def verify_worker_secret(
    x_worker_secret: str | None = Header(default=None, alias="X-Worker-Secret"),
    settings: Settings = Depends(get_settings),
) -> None:
    secret = settings.worker_secret
    if not settings.allow_dev_tokens and secret in _WEAK_WORKER_SECRETS:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Worker credentials are not configured",
        )
    if not x_worker_secret or not hmac.compare_digest(x_worker_secret, secret):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Invalid worker credentials",
        )
