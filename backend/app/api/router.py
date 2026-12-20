from fastapi import APIRouter

from app.api.routes import auth, events, insights, onboarding, quizzes, reviews, words, workers

api_router = APIRouter()
api_router.include_router(auth.router)
api_router.include_router(words.router)
api_router.include_router(events.router)
api_router.include_router(onboarding.router)
api_router.include_router(reviews.router)
api_router.include_router(quizzes.router)
api_router.include_router(insights.router)
api_router.include_router(workers.router)
