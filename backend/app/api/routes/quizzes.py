from fastapi import APIRouter, Depends

from app.core.config import get_settings
from app.core.dependencies import get_quiz_service
from app.middleware.auth import get_current_user
from app.schemas.auth import AuthenticatedUser
from app.schemas.quizzes import SubmitQuizRequest, SubmitQuizResponse
from app.services.quiz_service import QuizService

router = APIRouter(prefix="/quizzes", tags=["quizzes"])


@router.post("/{quiz_id}/submit", response_model=SubmitQuizResponse)
async def submit_quiz(
    quiz_id: str,
    payload: SubmitQuizRequest,
    user: AuthenticatedUser = Depends(get_current_user),
    service: QuizService = Depends(get_quiz_service),
) -> SubmitQuizResponse:
    return await service.submit(
        user.uid,
        quiz_id,
        answer=payload.answer,
        response_time=payload.response_time,
        confidence=payload.confidence,
        settings=get_settings(),
        word_id=payload.word_id,
    )
