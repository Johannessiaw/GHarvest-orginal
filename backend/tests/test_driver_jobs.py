import os
from pathlib import Path
import sys

os.environ["GHarvest_DB"] = str(Path(__file__).parent / "test_driver_jobs.db")
os.environ["OPENAI_API_KEY"] = ""
os.environ["LOCAL_LLM_URL"] = ""
os.environ["DEMO_MODE"] = "false"
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import main
from fastapi.testclient import TestClient


def test_driver_job_accept_decline_and_status_lifecycle(tmp_path):
    original_database = main.DATABASE_PATH
    original_admin_token = main.TRANSPORT_ADMIN_TOKEN
    main.DATABASE_PATH = str(tmp_path / "driver_jobs.db")
    main.TRANSPORT_ADMIN_TOKEN = "test-driver-job-admin"
    main.init_db()
    try:
        with TestClient(main.app) as client:
            registered = client.post(
                "/api/v1/transport/drivers/register",
                headers={"X-Client-ID": "driver-job-test"},
                json={
                    "name": "Test Driver",
                    "phone": "+233241234567",
                    "vehicle_type": "pickup",
                    "vehicle_name": "Test Pickup",
                    "plate_number": "GT 2000-26",
                },
            )
            assert registered.status_code == 200
            driver_id = registered.json()["driver_id"]
            headers = {
                "Authorization": f"Bearer {registered.json()['access_token']}"
            }

            approved = client.post(
                f"/api/v1/transport/admin/drivers/{driver_id}/approve",
                headers={
                    "X-Transport-Admin-Token": main.TRANSPORT_ADMIN_TOKEN
                },
            )
            assert approved.status_code == 200

            now = main.utc_now()
            with main.db() as conn:
                conn.executemany(
                    "INSERT INTO transport_jobs("
                    "id,driver_id,status,pickup_location,destination,cargo,"
                    "quantity,unit,created_at,updated_at"
                    ") VALUES(?,?,?,?,?,?,?,?,?,?)",
                    [
                        (
                            "job-accept",
                            driver_id,
                            "request_received",
                            "Ejura",
                            "Kumasi",
                            "Maize",
                            100,
                            "bags",
                            now,
                            now,
                        ),
                        (
                            "job-decline",
                            driver_id,
                            "request_received",
                            "Techiman",
                            "Tamale",
                            "Cassava",
                            40,
                            "bags",
                            now,
                            now,
                        ),
                    ],
                )
                conn.commit()

            jobs = client.get(
                "/api/v1/transport/drivers/me/jobs",
                headers=headers,
            )
            assert jobs.status_code == 200
            assert {job["id"] for job in jobs.json()["jobs"]} == {
                "job-accept",
                "job-decline",
            }

            accepted = client.post(
                "/api/v1/transport/drivers/me/jobs/job-accept/accept",
                headers=headers,
            )
            assert accepted.status_code == 200
            assert accepted.json()["status"] == "accepted"

            advanced = client.post(
                "/api/v1/transport/drivers/me/jobs/job-accept/status",
                headers=headers,
                json={"status": "heading_to_pickup"},
            )
            assert advanced.status_code == 200
            assert advanced.json()["status"] == "heading_to_pickup"

            declined = client.post(
                "/api/v1/transport/drivers/me/jobs/job-decline/decline",
                headers=headers,
            )
            assert declined.status_code == 200
            assert declined.json()["status"] == "declined"
    finally:
        main.DATABASE_PATH = original_database
        main.TRANSPORT_ADMIN_TOKEN = original_admin_token
