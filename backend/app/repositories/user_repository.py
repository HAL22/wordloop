from datetime import datetime
from typing import Any

from app.models.domain import UserProfile
from app.repositories.base import BaseRepository
from app.services.push_policy import clamp_morning_hour
from app.utils.firestore import parse_firestore_datetime, utc_now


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
        morning_hour: int | None = None,
        morning_notes_enabled: bool | None = None,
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
        if morning_hour is not None:
            payload["morningHour"] = clamp_morning_hour(morning_hour)
        if morning_notes_enabled is not None:
            payload["morningNotesEnabled"] = morning_notes_enabled
        if not snap.exists:
            payload["createdAt"] = now
            payload.setdefault("morningHour", 8)
            payload.setdefault("morningNotesEnabled", True)
        await ref.set(payload, merge=True)
        return (await self.get(user_id)) or UserProfile(id=user_id, email=email, timezone=timezone or "UTC")

    async def update_fcm_token(
        self,
        user_id: str,
        token: str,
        *,
        device_id: str | None = None,
    ) -> None:
        profile = await self.get(user_id)
        tokens = dict(profile.fcm_tokens) if profile else {}
        key = (device_id or "").strip() or token
        tokens[key] = token
        await self._user_ref(user_id).set(
            {"fcmToken": token, "fcmTokens": tokens},
            merge=True,
        )

    async def remove_fcm_token(
        self,
        user_id: str,
        *,
        token: str | None = None,
        device_id: str | None = None,
    ) -> None:
        profile = await self.get(user_id)
        if profile is None:
            return
        tokens = dict(profile.fcm_tokens)
        if device_id and device_id in tokens:
            tokens.pop(device_id, None)
        if token:
            tokens = {key: value for key, value in tokens.items() if value != token}
        latest = next(iter(tokens.values()), None)
        if profile.fcm_token and token and profile.fcm_token == token:
            latest = next(iter(tokens.values()), None)
        elif profile.fcm_token and not token and not device_id:
            latest = None
            tokens = {}
        await self._user_ref(user_id).set(
            {"fcmToken": latest, "fcmTokens": tokens},
            merge=True,
        )

    def push_tokens(self, profile: UserProfile) -> list[str]:
        tokens = [token for token in profile.fcm_tokens.values() if token]
        if profile.fcm_token and profile.fcm_token not in tokens:
            tokens.append(profile.fcm_token)
        # Preserve order while dropping duplicates.
        seen: set[str] = set()
        unique: list[str] = []
        for token in tokens:
            if token in seen:
                continue
            seen.add(token)
            unique.append(token)
        return unique

    def _to_model(self, user_id: str, data: dict[str, Any]) -> UserProfile:
        raw_tokens = data.get("fcmTokens") or {}
        tokens = {
            str(key): str(value)
            for key, value in raw_tokens.items()
            if str(key).strip() and str(value).strip()
        } if isinstance(raw_tokens, dict) else {}
        legacy = data.get("fcmToken")
        if legacy and legacy not in tokens.values():
            tokens.setdefault("legacy", str(legacy))
        return UserProfile(
            id=user_id,
            email=data.get("email"),
            display_name=data.get("displayName"),
            created_at=parse_firestore_datetime(data.get("createdAt")),
            reminder_preference=data.get("reminderPreference"),
            timezone=data.get("timezone", "UTC"),
            fcm_token=legacy,
            fcm_tokens=tokens,
            last_push_at=parse_firestore_datetime(data.get("lastPushAt")),
            morning_hour=clamp_morning_hour(data.get("morningHour")),
            morning_notes_enabled=bool(data.get("morningNotesEnabled", True)),
            morning_send_date=data.get("morningSendDate"),
        )

    async def claim_morning_send(self, user_id: str, send_key: str) -> bool:
        """Reserve today's morning note so overlapping jobs cannot send twice."""
        ref = self._user_ref(user_id)
        transaction = self.client.transaction()
        now = utc_now()

        def _already_claimed(data: dict) -> bool:
            if data.get("morningSendDate") == send_key:
                return True
            claimed_at = parse_firestore_datetime(data.get("morningClaimedAt"))
            if claimed_at is None:
                return False
            age = (now - claimed_at).total_seconds()
            return 0 <= age < 600

        async def _claim(txn) -> bool:
            snap = await ref.get(transaction=txn)
            data = snap.to_dict() or {}
            if _already_claimed(data):
                return False
            txn.set(ref, {"morningClaimedAt": now}, merge=True)
            return True

        try:
            from google.cloud.firestore_v1.async_transaction import async_transactional

            claimed = await async_transactional(_claim)(transaction)
            return bool(claimed)
        except Exception:
            snap = await ref.get()
            data = snap.to_dict() or {}
            if _already_claimed(data):
                return False
            await ref.set({"morningClaimedAt": now}, merge=True)
            return True

    async def release_morning_send(self, user_id: str, send_key: str) -> None:
        profile = await self.get(user_id)
        if profile is None or profile.morning_send_date == send_key:
            return
        await self._user_ref(user_id).set({"morningClaimedAt": None}, merge=True)

    async def mark_push_sent(self, user_id: str, send_key: str | None = None) -> None:
        payload: dict[str, Any] = {"lastPushAt": utc_now(), "morningClaimedAt": None}
        if send_key:
            payload["morningSendDate"] = send_key
        await self._user_ref(user_id).set(payload, merge=True)

    async def clear_fcm_token(self, user_id: str, token: str | None = None) -> None:
        if token:
            await self.remove_fcm_token(user_id, token=token)
            return
        await self._user_ref(user_id).set({"fcmToken": None, "fcmTokens": {}}, merge=True)
