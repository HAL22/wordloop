from pydantic import BaseModel, Field


class MessageResponse(BaseModel):
    message: str
    detail: str | None = None


class WorkerResult(BaseModel):
    processed: int = 0
    skipped: int = 0
    errors: int = 0
