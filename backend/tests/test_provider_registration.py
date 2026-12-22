import base64
import os
from pathlib import Path
import sys

os.environ["GHarvest_DB"] = str(Path(__file__).parent / "test_provider_registration.db")
os.environ["OPENAI_API_KEY"] = ""
os.environ["LOCAL_LLM_URL"] = ""
os.environ["DEMO_MODE"] = "false"
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import main
from cryptography.fernet import Fernet
from fastapi.testclient import TestClient


def test_provider_registration_encrypts_documents_and_staff_can_approve(tmp_path):
    original_database = main.DATABASE_PATH
    original_admin_token = main.TRANSPORT_ADMIN_TOKEN
    original_document_key = main.TRANSPORT_DOCUMENT_ENCRYPTION_KEY
    main.DATABASE_PATH = str(tmp_path / "provider_registration.db")
    main.TRANSPORT_ADMIN_TOKEN = "test-provider-admin"
    main.TRANSPORT_DOCUMENT_ENCRYPTION_KEY = Fernet.generate_key().decode("ascii")
    main.init_db()
    try:
        document_bytes = b"test identity document"
        with TestClient(main.app) as client:
            registered = client.post(
                "/api/v1/transport/providers/register",
                headers={"X-Client-ID": "provider-registration-test"},
                json={
                    "registration_type": "vehicle_owner",
                    "roles": ["vehicle_owner", "driver"],
                    "name": "Test Provider",
                    "phone": "+233241234567",
                    "identity_type": "Ghana Card",
                    "identity_number": "GHA-123456789",
                    "driving_license": "DL-123456",
                    "address": "Kumasi",
                    "operating_area": "Ashanti",
                    "operating_regions": "Ashanti,Bono",
                    "preferred_routes": "Kumasi-Tamale",
                    "goods_types": "maize,cassava",
                    "multiple_pickup": True,
                    "return_trip": True,
                    "schedule": "both",
                    "vehicles": [
                        {
                            "vehicle_type": "pickup",
                            "make": "Toyota",
                            "model": "Hilux",
                            "color": "White",
                            "plate_number": "GT 3000-26",
                            "year": 2022,
                            "cargo_capacity": 1200,
                            "cargo_volume": 8,
                            "passenger_capacity": 3,
                        }
                    ],
                    "documents": [
                        {
                            "document_type": "identity",
                            "mime_type": "image/jpeg",
                            "data_base64": base64.b64encode(
                                document_bytes
                            ).decode("ascii"),
                        }
                    ],
                },
            )
            assert registered.status_code == 200
            application_id = registered.json()["application_id"]

            admin_headers = {
                "X-Transport-Admin-Token": main.TRANSPORT_ADMIN_TOKEN
            }
            applications = client.get(
                "/api/v1/transport/admin/providers",
                headers=admin_headers,
            )
            assert applications.status_code == 200
            assert application_id in {
                item["id"] for item in applications.json()["applications"]
            }

            documents = client.get(
                f"/api/v1/transport/admin/providers/{application_id}/documents",
                headers=admin_headers,
            )
            assert documents.status_code == 200
            assert base64.b64decode(
                documents.json()["documents"][0]["data_base64"]
            ) == document_bytes

            approved = client.post(
                f"/api/v1/transport/admin/providers/{application_id}/approve",
                headers=admin_headers,
            )
            assert approved.status_code == 200
            assert approved.json()["status"] == "approved"
    finally:
        main.DATABASE_PATH = original_database
        main.TRANSPORT_ADMIN_TOKEN = original_admin_token
        main.TRANSPORT_DOCUMENT_ENCRYPTION_KEY = original_document_key
