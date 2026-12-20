import logging
from functools import lru_cache

import firebase_admin
from firebase_admin import credentials
from google.cloud import firestore

from app.core.config import get_settings

logger = logging.getLogger(__name__)


def _ensure_firebase_app() -> None:
    if firebase_admin._apps:
        return
    settings = get_settings()
    options = {"projectId": settings.gcp_project_id}
    try:
        firebase_admin.initialize_app(options=options)
    except ValueError:
        firebase_admin.initialize_app(credentials.ApplicationDefault(), options)


@lru_cache
def get_firestore_client() -> firestore.AsyncClient:
    _ensure_firebase_app()
    settings = get_settings()
    return firestore.AsyncClient(project=settings.gcp_project_id)

