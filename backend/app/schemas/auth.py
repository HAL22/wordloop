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
    device_id: str | None = Field(default=None, max_length=128)


class DeviceUnregisterRequest(BaseModel):
    token: str | None = Field(default=None, max_length=4096)
    device_id: str | None = Field(default=None, max_length=128)


class NotificationPreferencesRequest(BaseModel):
    morning_hour: int | None = Field(default=None, ge=6, le=11)
    morning_notes_enabled: bool | None = None


class NotificationPreferencesResponse(BaseModel):
    morning_hour: int = 8
    morning_notes_enabled: bool = True
    timezone: str = "UTC"
