from uuid import UUID

from fastapi import APIRouter, HTTPException

from app.api.dependencies import DatabaseSession
from app.modules.auth.dependencies import CurrentUser
from app.modules.doctor_workspace.schemas import (
    DoctorWorkspaceView,
    PreAlertAcknowledgeInput,
    PreAlertAcknowledgedView,
)
from app.modules.doctor_workspace.service import DoctorWorkspaceError, DoctorWorkspaceService

router = APIRouter(prefix="/doctor", tags=["doctor-workspace"])


def _translate(exc: DoctorWorkspaceError) -> HTTPException:
    return HTTPException(status_code=exc.status_code, detail=exc.detail)


@router.get("/workspace", response_model=DoctorWorkspaceView)
async def get_doctor_workspace(
    session: DatabaseSession,
    current_user: CurrentUser,
) -> DoctorWorkspaceView:
    service = DoctorWorkspaceService(session)
    try:
        return await service.workspace(current_user)
    except DoctorWorkspaceError as exc:
        raise _translate(exc) from exc


@router.post(
    "/pre-alerts/{alert_id}/acknowledge",
    response_model=PreAlertAcknowledgedView,
)
async def acknowledge_pre_alert(
    alert_id: UUID,
    payload: PreAlertAcknowledgeInput,
    session: DatabaseSession,
    current_user: CurrentUser,
) -> PreAlertAcknowledgedView:
    service = DoctorWorkspaceService(session)
    try:
        alert = await service.acknowledge_pre_alert(
            current_user, alert_id, payload.response_note
        )
    except DoctorWorkspaceError as exc:
        raise _translate(exc) from exc
    return PreAlertAcknowledgedView.model_validate(alert)
