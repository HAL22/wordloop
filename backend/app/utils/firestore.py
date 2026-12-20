from datetime import datetime, timezone
from typing import Any


def utc_now() -> datetime:
    return datetime.now(timezone.utc)


def to_firestore_datetime(value: datetime) -> datetime:
    if value.tzinfo is None:
        return value.replace(tzinfo=timezone.utc)
    return value.astimezone(timezone.utc)


def parse_firestore_datetime(value: Any) -> datetime | None:
    if value is None:
        return None
    if isinstance(value, datetime):
        return to_firestore_datetime(value)
    return None


def doc_to_dict(data: dict[str, Any] | None, doc_id: str) -> dict[str, Any]:
    if not data:
        return {"id": doc_id}
    result = dict(data)
    result["id"] = doc_id
    return result
