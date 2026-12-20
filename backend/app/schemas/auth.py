from pydantic import BaseModel, Field


class AuthenticatedUser(BaseModel):
    uid: str
    email: str | None = None
    name: str | None = None


class StartSessionRequest(BaseModel):
    display_name: str | None = None
    timezone: str | None = None


class SessionResponse(BaseModel):
    user_id: str
    email: str | None = None
    name: str | None = None


class DeviceTokenRequest(BaseModel):
    token: str = Field(..., min_length=1, max_length=4096)
    timezone: str | None = None
