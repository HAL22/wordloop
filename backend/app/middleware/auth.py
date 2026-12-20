import asyncio
import logging

from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from firebase_admin import auth

from app.core.config import get_settings
from app.repositories.firestore_client import _ensure_firebase_app
from app.schemas.auth import AuthenticatedUser

logger = logging.getLogger(__name__)
security = HTTPBearer(auto_error=False)


def _unauthorized(detail: str = "Invalid authentication token") -> HTTPException:
    return HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail=detail,
        headers={"WWW-Authenticate": "Bearer"},
    )


async def get_current_user(
    credentials: HTTPAuthorizationCredentials | None = Depends(security),
) -> AuthenticatedUser:
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise _unauthorized("Missing or invalid authorization header")
    token = credentials.credentials.strip()
    if not token:
        raise _unauthorized("Missing or invalid authorization header")

    settings = get_settings()
    if settings.allow_dev_tokens and token.startswith("dev:"):
        uid = token.split(":", 1)[1].strip() or "local-user"
        return AuthenticatedUser(uid=uid, email=None, name="Local")

    _ensure_firebase_app()
    try:
        decoded = await asyncio.to_thread(auth.verify_id_token, token)
    except Exception as exc:
        logger.warning("Firebase token verification failed: %s", exc)
        raise _unauthorized() from exc

    uid = decoded.get("uid")
    if not uid:
        raise _unauthorized()
    audience = decoded.get("aud")
    if audience and audience != settings.gcp_project_id:
        logger.warning("Rejected token for unexpected audience=%s", audience)
        raise _unauthorized()

    return AuthenticatedUser(
        uid=uid,
        email=decoded.get("email"),
        name=decoded.get("name"),
    )
