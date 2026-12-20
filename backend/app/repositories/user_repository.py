from datetime import datetime
from typing import Any

from app.models.domain import UserProfile
from app.repositories.base import BaseRepository
from app.utils.firestore import doc_to_dict, parse_firestore_datetime, utc_now


class UserRepository(BaseRepository):
    def _user_ref(self, user_id: str):
        return self.client.collection("users").document(user_id)

    async def get(self, user_id: str) -> UserProfile | None:
        snap = await self._user_ref(user_id).get()
        if not snap.exists:
            return None
        return self._to_model(user_id, snap.to_dict() or {})

    async def upsert(
        self,
        user_id: str,
        *,
        display_name: str | None = None,
        email: str | None = None,
        timezone: str | None = None,
        reminder_preference: str | None = None,
        fcm_token: str | None = None,
    ) -> UserProfile:
        ref = self._user_ref(user_id)
        snap = await ref.get()
        now = utc_now()
        payload: dict[str, Any] = {
            "firebaseUid": user_id,
            "updatedAt": now,
        }
        if timezone is not None:
            payload["timezone"] = timezone
        elif not snap.exists:
            payload["timezone"] = "UTC"
        if display_name:
            payload["displayName"] = display_name
        if email:
            payload["email"] = email
        if reminder_preference is not None:
            payload["reminderPreference"] = reminder_preference
        if fcm_token is not None:
            payload["fcmToken"] = fcm_token
        if not snap.exists:
            payload["createdAt"] = now
        await ref.set(payload, merge=True)
        return (await self.get(user_id)) or UserProfile(id=user_id, email=email, timezone=timezone or "UTC")

    async def update_fcm_token(self, user_id: str, token: str) -> None:
        await self._user_ref(user_id).set({"fcmToken": token}, merge=True)

    def _to_model(self, user_id: str, data: dict[str, Any]) -> UserProfile:
        return UserProfile(
            id=user_id,
            email=data.get("email"),
            display_name=data.get("displayName"),
            created_at=parse_firestore_datetime(data.get("createdAt")),
            reminder_preference=data.get("reminderPreference"),
            timezone=data.get("timezone", "UTC"),
            fcm_token=data.get("fcmToken"),
            last_push_at=parse_firestore_datetime(data.get("lastPushAt")),
        )

    async def mark_push_sent(self, user_id: str) -> None:
        await self._user_ref(user_id).set({"lastPushAt": utc_now()}, merge=True)

    async def clear_fcm_token(self, user_id: str) -> None:
        await self._user_ref(user_id).set({"fcmToken": None}, merge=True)
