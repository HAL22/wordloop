from google.cloud.firestore import AsyncClient

from app.repositories.firestore_client import get_firestore_client


class BaseRepository:
    def __init__(self, client: AsyncClient | None = None) -> None:
        self._client = client or get_firestore_client()

    @property
    def client(self) -> AsyncClient:
        return self._client
