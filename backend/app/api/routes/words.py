from fastapi import APIRouter, BackgroundTasks, Depends

from app.core.dependencies import get_word_service
from app.middleware.auth import get_current_user
from app.schemas.auth import AuthenticatedUser
from app.schemas.words import (
    CreateWordRequest,
    CreateWordResponse,
    UpdateWordRequest,
    WordListResponse,
    WordPreviewResponse,
    WordResponse,
)
from app.schemas.common import MessageResponse
from app.services.word_service import WordService

router = APIRouter(prefix="/words", tags=["words"])


@router.post("", response_model=CreateWordResponse, status_code=201)
async def create_word(
    payload: CreateWordRequest,
    background_tasks: BackgroundTasks,
    user: AuthenticatedUser = Depends(get_current_user),
    service: WordService = Depends(get_word_service),
) -> CreateWordResponse:
    response = await service.create_word(user.uid, payload)
    background_tasks.add_task(
        service.generate_learning_assets,
        user.uid,
        response.id,
    )
    return response


@router.post("/preview", response_model=WordPreviewResponse)
async def preview_word(
    payload: CreateWordRequest,
    user: AuthenticatedUser = Depends(get_current_user),
    service: WordService = Depends(get_word_service),
) -> WordPreviewResponse:
    """Create the word if needed, wait for its reminder and quizzes, and return them."""
    return await service.preview_word(user.uid, payload)


@router.get("", response_model=WordListResponse)
async def list_words(
    user: AuthenticatedUser = Depends(get_current_user),
    service: WordService = Depends(get_word_service),
) -> WordListResponse:
    return await service.list_words(user.uid)


@router.get("/{word_id}", response_model=WordResponse)
async def get_word(
    word_id: str,
    user: AuthenticatedUser = Depends(get_current_user),
    service: WordService = Depends(get_word_service),
) -> WordResponse:
    return await service.get_word(user.uid, word_id)


@router.patch("/{word_id}", response_model=WordResponse)
async def update_word(
    word_id: str,
    payload: UpdateWordRequest,
    user: AuthenticatedUser = Depends(get_current_user),
    service: WordService = Depends(get_word_service),
) -> WordResponse:
    return await service.update_word(user.uid, word_id, payload)


@router.delete("/{word_id}", response_model=MessageResponse)
async def delete_word(
    word_id: str,
    user: AuthenticatedUser = Depends(get_current_user),
    service: WordService = Depends(get_word_service),
) -> MessageResponse:
    await service.delete_word(user.uid, word_id)
    return MessageResponse(message="Word removed")
