from fastapi import APIRouter, Depends, Query

from app.api.deps import verify_worker_secret
from app.core.dependencies import get_digest_worker, get_recovery_worker
from app.schemas.common import WorkerResult
from app.workers.digest_worker import DigestWorker
from app.workers.recovery_worker import RecoveryWorker

router = APIRouter(prefix="/workers", tags=["workers"])


@router.post("/process-daily", response_model=WorkerResult)
async def process_daily(
    _: None = Depends(verify_worker_secret),
    force: bool = Query(default=False),
    worker: DigestWorker = Depends(get_digest_worker),
) -> WorkerResult:
    """One morning note at 08:00 local. Seen reminders and finished quizzes stay quiet."""
    result = await worker.process(force=force)
    return WorkerResult(**result)


@router.post("/process-reminders", response_model=WorkerResult)
async def process_reminders(
    _: None = Depends(verify_worker_secret),
    force: bool = Query(default=False),
    worker: DigestWorker = Depends(get_digest_worker),
) -> WorkerResult:
    result = await worker.process(force=force)
    return WorkerResult(**result)


@router.post("/process-quizzes", response_model=WorkerResult)
async def process_quizzes(
    _: None = Depends(verify_worker_secret),
    force: bool = Query(default=False),
    worker: DigestWorker = Depends(get_digest_worker),
) -> WorkerResult:
    result = await worker.process(force=force)
    return WorkerResult(**result)


@router.post("/process-recovery", response_model=WorkerResult)
async def process_recovery(
    _: None = Depends(verify_worker_secret),
    worker: RecoveryWorker = Depends(get_recovery_worker),
) -> WorkerResult:
    result = await worker.process()
    return WorkerResult(**result)
